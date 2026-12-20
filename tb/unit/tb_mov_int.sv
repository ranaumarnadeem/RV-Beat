`timescale 1ns/1ps
// Unit test for the 32-sample moving integrator. Run: sh tools/run_unit.sh mov_int
module tb_mov_int;
  localparam int N = 3000;
  localparam int WINDOW_SIZE = 32;
  localparam int MAX_ERROR_MESSAGES = 10;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic        in_valid = 0;
  logic [23:0] in_data = 0;
  wire         out_valid;
  wire  [23:0] out_data;

  mov_int dut (
    .clk(clk), .rst_n(rst_n),
    .in_valid(in_valid), .in_data(in_data),
    .out_valid(out_valid), .out_data(out_data)
  );

  logic [23:0] sqv [0:N-1];
  logic [23:0] mwv [0:N-1];
  int errors = 0, checks = 0;

  task automatic report_error(input string test_name, input int step, input string detail);
    errors++;
    if (errors <= MAX_ERROR_MESSAGES)
      $display("FAIL %s step %0d: %s", test_name, step, detail);
  endtask

  // Drive at a falling edge and check after the next rising edge has updated the outputs.
  task automatic check_cycle(
    input string test_name,
    input int step,
    input logic valid,
    input logic [23:0] sample_value,
    input logic [23:0] expected_data
  );
    logic previous_valid;
    logic [23:0] previous_data;

    previous_valid = out_valid;
    previous_data = out_data;
    in_valid = valid;
    in_data = sample_value;
    // Input changes must take effect only after the rising edge.
    #1;
    if (rst_n && (out_valid !== previous_valid ||
                  (previous_valid === 1'b1 && out_data !== previous_data))) begin
      report_error(test_name, step, "output changed before the rising edge");
    end

    @(negedge clk);
    checks++;
    if (out_valid !== valid) begin
      report_error(test_name, step, $sformatf("out_valid=%b, expected %b", out_valid, valid));
    end else if (valid && (out_data !== expected_data)) begin
      report_error(test_name, step, $sformatf("in_data=%06h, out_data=%06h, expected %06h",
                                             sample_value, out_data, expected_data));
    end
  endtask

  task automatic do_reset(input string test_name);
    rst_n = 0;
    for (int cycle = 1; cycle <= 2; cycle++)
      check_cycle(test_name, cycle, 1'b0, 24'd0, 24'd0);
    rst_n = 1;
  endtask

  // Average of a window containing 'count' copies of value and zeros elsewhere.
  function automatic logic [23:0] filled_average(input logic [23:0] value, input int count);
    int unsigned sum;
    sum = {8'b0, value} * count;
    return 24'(sum / WINDOW_SIZE);
  endfunction

  task automatic check_constant(
    input string test_name, input logic [23:0] value, input int sample_count
  );
    for (int n = 1; n <= sample_count; n++)
      check_cycle(test_name, n, 1'b1, value,
                  filled_average(value, (n < WINDOW_SIZE) ? n : WINDOW_SIZE));
  endtask

  initial begin
    $readmemh("tb/vectors/sq.hex", sqv);
    $readmemh("tb/vectors/mw.hex", mwv);
    for (int i = 0; i < N; i++) begin
      if ($isunknown(sqv[i]) || $isunknown(mwv[i])) begin
        $display("mov_int: FAIL (missing or unknown golden vector at index %0d)", i);
        $finish;
      end
    end

    @(negedge clk);
    do_reset("golden reset");
    for (int i = 0; i < N; i++) begin
      check_cycle("golden sample", i, 1'b1, sqv[i], mwv[i]);
      repeat (3) check_cycle("golden idle after sample", i, 1'b0, 24'd0, 24'd0);
    end

    // Consecutive samples cover the zero-padded ramp and the steady average.
    do_reset("constant reset");
    check_constant("constant 1000", 24'd1000, 40);

    // The full window sum needs 29 bits to reach 24'hFFFFFF after averaging.
    do_reset("maximum reset");
    check_constant("maximum input", 24'hFFFFFF, 40);

    // Each valid zero evicts one old value. The first output is 968, the last is 0.
    do_reset("eviction reset");
    check_constant("eviction fill", 24'd1000, WINDOW_SIZE);
    for (int n = 1; n <= WINDOW_SIZE; n++)
      check_cycle("eviction", n, 1'b1, 24'd0, filled_average(24'd1000, WINDOW_SIZE - n));

    // An invalid gap longer than the window must neither add data nor age the impulse.
    do_reset("idle gap reset");
    check_cycle("idle gap impulse", 1, 1'b1, 24'd3200, 24'd100);
    for (int n = 1; n <= 40; n++)
      check_cycle("idle gap", n, 1'b0, 24'hFFFFFF, 24'd0);
    for (int n = 1; n < WINDOW_SIZE; n++)
      check_cycle("impulse retained", n, 1'b1, 24'd0, 24'd100);
    check_cycle("impulse evicted", WINDOW_SIZE, 1'b1, 24'd0, 24'd0);

    // Reset a populated window and send enough samples to replace every old slot.
    do_reset("initial reset");
    check_constant("before midstream reset", 24'd2048, 35);
    do_reset("midstream reset");
    check_constant("after midstream reset", 24'd1024, 33);

    if (errors == 0)
      $display("mov_int: PASS (%0d checks)", checks);
    else
      $display("mov_int: FAIL (%0d errors in %0d checks)", errors, checks);
    $finish;
  end
endmodule
