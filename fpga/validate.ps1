# S20: build the team firmware and run XSim checks on Windows.
[CmdletBinding()]
param(
    [string]$VivadoBin = 'C:\Xilinx\Vivado\2018.2\bin',
    [string]$RiscvBin = (Join-Path $env:USERPROFILE '.platformio\packages\toolchain-riscv\bin'),
    [switch]$SkipFirmwareBuild,
    [switch]$IncludeS12,
    [switch]$BuildBitstream
)
$ErrorActionPreference = 'Stop'
function Invoke-Native([string]$Tool, [string[]]$Arguments) {
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Tool failed with exit code $LASTEXITCODE" }
}
$projectRoot = Split-Path $PSScriptRoot -Parent
Push-Location $projectRoot
try {
    New-Item -ItemType Directory -Force -Path fpga/build | Out-Null
    if (!$SkipFirmwareBuild) {
        Push-Location fw
        try {
            # GCC 8 does not know the newer rv32i_zmmul spelling. rv32im enables
            # MUL; check_isa.py rejects DIV/REM/MULH and all other unsupported ops.
            $cflags = @('-march=rv32im', '-mabi=ilp32', '-O2', '-ffreestanding',
                '-nostdlib', '-nostartfiles', '-fno-builtin', '-fno-pic', '-mno-relax',
                '-msmall-data-limit=0', '-fno-asynchronous-unwind-tables',
                '-fno-stack-protector', '-Wall', '-Wextra', '-T', 'link.ld',
                'start.S', 'main.c', 'sw_pipeline.c', '-o', 'firmware.elf')
            Invoke-Native (Join-Path $RiscvBin 'riscv64-unknown-elf-gcc.exe') $cflags
            foreach ($section in @('text', 'data')) {
                $image = if ($section -eq 'text') { 'imem' } else { 'dmem' }
                Invoke-Native (Join-Path $RiscvBin 'riscv64-unknown-elf-objcopy.exe') @(
                    '-O', 'binary', '-j', ".$section", 'firmware.elf', "$image.bin")
                Invoke-Native 'python' @('../tools/bin2hex.py', "$image.bin", "$image.hex")
            }
        } finally { Pop-Location }
    }
    foreach ($image in @('fw/imem.hex', 'fw/dmem.hex')) {
        if (!(Test-Path -LiteralPath $image)) { throw "Missing firmware image: $image" }
    }
    Invoke-Native 'python' @('tools/check_isa.py', 'fw/imem.hex')
    $sources = @('tb/soc/tb_fpga_top.sv', 'tb/unit/tb_mov_int.sv',
        'fpga/sim_models/tb_s20_board.sv')
    if ($IncludeS12) { $sources += 'tb/unit/tb_beat_periph.sv' }
    $sources += @(Get-ChildItem rtl/given/*.sv,rtl/yours/*.sv | ForEach-Object { $_.FullName })
    $sources += @('fpga/clk_gen.sv', 'fpga/seg7_bpm.sv', 'fpga/fpga_top.sv',
        'fpga/sim_models/xilinx_stubs.sv')
    Invoke-Native (Join-Path $VivadoBin 'xvlog.bat') (@('--sv', '-i', 'rtl/include') + $sources)
    $tests = @(
        @('tb_fpga_top', 'fpga_top: PASS'),
        @('tb_s20_board', 's20_board: PASS'),
        @('tb_mov_int', 'mov_int: PASS')
    )
    if ($IncludeS12) { $tests += ,@('tb_beat_periph', 'beat_periph: PASS') }
    foreach ($test in $tests) {
        $snapshot = "s20_$($test[0])"
        $logPath = "fpga/build/$($test[0]).log"
        Invoke-Native (Join-Path $VivadoBin 'xelab.bat') @("work.$($test[0])", '-s', $snapshot, '--debug', 'typical')
        Invoke-Native (Join-Path $VivadoBin 'xsim.bat') @($snapshot, '-runall', '-log', $logPath)
        $result = Get-Content -LiteralPath $logPath -Raw
        if (!$result.Contains($test[1]) -or $result -match ': FAIL|INCOMPLETE|Fatal:|FATAL') {
            throw "Simulation did not pass: $($test[0]); inspect $logPath"
        }
    }
    if ($BuildBitstream) {
        Invoke-Native (Join-Path $VivadoBin 'vivado.bat') @('-mode', 'batch', '-source',
            'fpga/build.tcl', '-log', 'fpga/build/vivado_build.log', '-journal', 'fpga/build/vivado_build.jou')
    }
    Write-Host 'S20 validation: PASS'
} finally { Pop-Location }
