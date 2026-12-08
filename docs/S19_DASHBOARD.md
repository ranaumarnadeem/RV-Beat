# RV-Beat dashboard — Group 3, S19

**Student:** Shahzaib Ahmed · **Assignment:** PC live dashboard (`pc/dashboard.py`)

The dashboard sends a 250 Hz ECG recording one sample at a time, displays the
board's filtered ECG and integrator response, marks detected beats in red, and
shows the firmware's BPM and hardware/software mismatch flags. It retains the
original command-line interface and four-second plotting window.

![Dashboard with the supplied sweep recording](figures/s19_dashboard.png)

## Start here

Use Python 3.10 or later. From the folder containing `README.md`:

```sh
python -m pip install -r pc/requirements-dashboard.txt
python pc/dashboard.py --port fake --source sweep
```

On Windows, after installing the dependencies, double-click `START_DASHBOARD.bat`.
On Linux use `python3` where appropriate. A normal Python installation with
Tk support provides the GUI backend. On Ubuntu, install `python3-tk` if needed.
If Python lacks Tcl/Tk, install `PySide6-Essentials` and select Qt:

```sh
python -m pip install PySide6-Essentials==6.8.3
# PowerShell only:
$env:MPLBACKEND = 'QtAgg'
python pc/dashboard.py --port fake
```

The dashboard draws its own controls and charts. The optional heart illustration
is included at `docs/figures/s19_heart_atlas.png`. If it is missing, the dashboard
still runs with a solid interface. No `dashboard_assets` folder, web server,
internet connection, or FPGA is needed for fake-board mode.

## Controls and readings

| Control | What it does |
|---|---|
| Board / port | `fake`, `iss`, `COM5` on Windows, or `/dev/ttyUSB1` on Linux |
| Recording | `synthetic`, `sweep`, `real`, or a CSV path; Browse selects a file |
| Steady / Sweep / Real ECG | One-click presets for the next session's recording. A checkmark identifies the selected preset. |
| Duration | Seconds of input; stops at the end of the supplied recording |
| Speed | `1` = real time; `4` = four times faster; `0` = fastest possible |
| Start / Restart | Starts a fresh session using the current settings |
| Pause / Resume | Suspends sample transmission without resetting the detector |
| Stop | Ends the session, obtains the board summary, and closes the port |
| Save PNG | Captures the current dashboard in `dashboard_exports/` |
| Export data | Writes sample-level CSV and session JSON in `dashboard_exports/` |
| Heart art | Shows or hides the decorative heart background and accents |

The default invocation starts automatically. Stop a running session before
restarting with different settings. Space pauses/resumes and Escape stops when
you are outside a text field. Closing the window also requests a clean stop.

Raw and filtered ECG use mV (1,000 counts = 1 mV). The integrator uses the
unsigned value received over UART, limited to 65,535 by the firmware. The
integrator ceiling counter helps identify this transport limit; it is not a
clinical signal-quality measure. BPM comes directly from the board packet.
Last RR is calculated from the sample-index gap between the last two reported
beats. Red lines mark **detector output events**, which occur after the ECG
R peak because of pipeline delay; no artificial time shift is applied.

The plot legend matches the traces. Raw ECG is blue, FIR-filtered ECG is mint,
integrator output is violet, and dashed coral lines mark detected beats. The
header identifies the active data source. In fake-board and ISS modes, the
success badge indicates that no mismatch flags were reported. Any packet mismatch,
summary mismatch, inconsistent summary, or link error prevents an OK result.
The fake board is a golden-model demonstration, not independent hardware
verification. The last four seconds are shown in the signal plots; exports
contain the entire received session. The trend retains BPM readings throughout
the recording. Cycle counts appear only after the board sends its summary.

## Examples

```sh
# No board needed: steady synthetic ECG, variable-rate ECG, recorded real ECG
python pc/dashboard.py --port fake --source synthetic
python pc/dashboard.py --port fake --source sweep --seconds 60
python pc/dashboard.py --port fake --source real --seconds 30

# Execute firmware on the supplied RISC-V simulator
python pc/dashboard.py --port iss --source real --speed 0

# Actual FPGA (replace the port with your board's serial port)
python pc/dashboard.py --port COM5 --source sweep --speed 1

# Headless capture and reproducible data export
python pc/dashboard.py --port fake --source sweep --seconds 60 --speed 0 --save dashboard.png --export session

# Use a completed team link and team-built firmware explicitly
python pc/dashboard.py --port iss --transport team --firmware team

# Dashboard-specific verification
python -m unittest discover -s pc -p test_dashboard.py -v
python pc/verify_dashboard.py
```

`--save` selects Matplotlib's Agg backend and never opens a window. `--export
PREFIX` writes `PREFIX.csv` and `PREFIX.json` after termination, including a
partial session when Stop is used or the window is closed. The headless command
returns a nonzero status for link errors, mismatches, or inconsistent summaries.

Custom CSV input must contain integer counts in -32768..32767, one sample per
line, sampled at 250 Hz. The given loader skips header/non-integer lines. It
does not resample timestamps or support a second ECG column.

## Integration with the team's existing code

Based on repository `main` at `17c208c8d6034950793ba58f6e3d4b6130bd63b8`.
Other students' source files are unchanged.

At that revision `pc/link.py` still contains the S18 TODOs. The dashboard
therefore contains a clearly named `ProtocolAdapter` which uses the supplied
`link.open_port()` and the exact `BoardLink` packet interface. It sends one
`0xA6, lo, hi` sample, waits for the complete seven-byte `0xA5` reply, then sends
the next sample. It validates short replies, bad headers and malformed summaries.
It does not run its own beat detector or alter the board's results.

`--transport auto` probes the team's summary parser without opening a port.
It selects the adapter when the supplied placeholder parser is detected.
A completed parser is a capability hint, not a test of every S18 function;
use `--transport team` to test the completed team implementation explicitly,
or `--transport adapter` to select the S19 adapter explicitly. Transport choice
is recorded in JSON and printed on the console.

ISS mode needs firmware images. With `--firmware auto`, if `fw/imem.hex` and
`fw/dmem.hex` exist, those team images are used. Otherwise the dashboard copies
the **unchanged supplied reference images** from `fw/prebuilt/` to a temporary
directory and runs the supplied simulator there. The GUI and JSON explicitly
identify this reference-firmware mode. Temporary files are removed on exit.
Use `--firmware team` to require team-built firmware without automatic fallback.
`--firmware reference` explicitly chooses the supplied reference images.

Reference firmware is test infrastructure, not S19's firmware contribution.
Fake-board cycles are nominal; ISS cycles are approximate. Only results from
the physical board should be described as board measurements. The dashboard
computes speed-up from the returned `sw / hw`; it never hard-codes a speed-up
or invents cycle measurements. A missing or zero cycle count displays N/A.

## What changed from the supplied enhanced dashboard

- Navy and mint interface, a generated glass-heart illustration, subtle backdrop,
  readable status cards, a fine plotting grid and highlighted beat markers.
- One-click recording presets, an artwork toggle, and proportional SW/HW cycle bars.
- Session configuration and file browsing in the window, plus restart/pause/stop.
- A worker thread owns the lock-step connection; a bounded queue carries results
  to the GUI thread. Serial waits do not block button handling.
- Monotonic pacing preserves recorded timing and accounts for pauses.
- Fixed-length signal buffers and reusable line artists keep plot memory stable.
- Full-session CSV/JSON export, final-summary consistency checks and visible errors.
- Optional bundled artwork with a safe fallback and no unsupported paper-speed calibration claims.
- CLI-compatible captures and automated golden-vector and lifecycle tests.

## Demo and viva guide

1. Run the sweep source on the fake board and explain the four-second view.
2. Point out raw versus FIR traces and why red event lines lag the ECG peak.
3. Pause, resume and stop. Show counts, the summary and the provenance label.
4. Explain `436 / 48 = 9.1x` as **nominal fake-board values** in that demonstration.
5. Export data and show the CSV columns and JSON mode/firmware fields.
6. Run ISS with the real recording; explain the reference-firmware label.
7. For a hardware demo, use the board's real COM/USB port with the team's firmware.

Code map: `Config/load_samples` validate input; `ProtocolAdapter/connect` handle
integration; `Session` stores sample-time measurements; `stream` handles serial
ownership and pacing; `Dashboard` handles UI and the queue; `main` selects live
or headless mode. `Session.append` never computes the detector algorithm: that
belongs to the board. Review these functions before presenting the submission.

## Validation and limits

See `S19_VALIDATION.txt` and `reports/S19_acceptance_matrix.json` for recorded
checks. Golden-vector tests cover 3,000 samples each in fake and ISS modes.
All three complete provided recordings were also run in each mode, and every
CSV row was compared to the golden model (75,000 samples across six runs).
No FPGA was connected during these checks; physical UART/board performance
still needs the team's live-board demo. The existing S17 `pc/selftest.py` is
unfinished in the base repository and is not used as evidence of a PASS here.

The one-page report in `reports/S19_Shahzaib_Ahmed.md` records the technical
work. Fill in your actual hours and personal reflection before handing it in.
