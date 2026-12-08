# RV-Beat · White-and-green PC dashboard

**Group 3 · S19 · Shahzaib Ahmed**

Stream one of the supplied ECG recordings through the board simulator, the RISC-V instruction-set simulator (ISS), or the FPGA's serial port. The dark-green panel aligns the raw ECG, filtered ECG, integrator response, and beat markers on one time axis. The heart-rate panel shows the latest board reading and recording progress.

![Running dashboard after the 60-second synthetic sweep](figures/s19_dashboard.png)

## Run the demo

Extract the entire ZIP. Open a terminal in the folder containing `START_DASHBOARD.bat`. Use Python 3.10 or newer with Tk support, then run these commands.

```sh
python -m pip install -r pc/requirements-dashboard.txt
python pc/dashboard.py --port fake --source sweep --seconds 60 --speed 1
```

On Windows, double-click `START_DASHBOARD.bat` after setup to start the same demo. The launcher also recognizes a project-local `.venv`. On Linux, use `python3` if that is the Python executable. Install `python3-tk` if your Python distribution omits Tk. An alternative desktop backend is PySide6-Essentials with `MPLBACKEND=QtAgg`.

## Use the controls

| Control | What it does |
|---|---|
| Board / port | Open the arrow menu for Board simulator or RISC-V simulator. For a physical board, type its port directly, for example `COM5` or `/dev/ttyUSB1`. |
| Recording / CSV path | Pick Steady, Sweep, or Real ECG. Browse CSV accepts a custom 250 Hz recording with one signed 16-bit integer sample per line. |
| Duration and playback speed | Enter seconds and select Live, Fast, or Fastest. You can also enter a numerical speed. The recording ends when it runs out of samples. |
| Start / Restart | Begin a fresh run with the settings shown. Stop the current run before restarting. |
| Pause / Resume and Stop | Space pauses or resumes transmission. Esc ends the session and requests the board summary. Shortcuts apply outside text fields. Esc also dismisses an open selector. |
| Save PNG | Capture the current dashboard in `dashboard_exports/` under the project root. |
| Export data | Write a sample-level CSV and a session-summary JSON to the same directory. Each export has a timestamp. |
| Heart art | Show or hide the heart illustration. |

## Read the display

- **Signal traces** show the last four seconds on the recording clock. Blue-grey is the raw ECG, mint is the FIR output, and violet is the moving-window integrator. ECG is in mV at 1,000 counts per mV. Dashed coral lines mark detector events at the reported sample. Pipeline delay accounts for their offset from the raw ECG peaks.
- **Heart rate** comes from the incoming packet. The latest RR interval uses the sample distance between the last two reported beats. These readings can differ because the firmware derives BPM from its RR history.
- **Mismatch flags** report disagreement from the board protocol. The integrator ceiling counter counts received values at 65,535. The full recording and its final summary are available in the exports.
- **Cycle comparison** appears after the final summary. The board simulator's counts are nominal model values. ISS counts are approximate. A hardware run shows the figures returned by that board.

For the bundled sweep in Board simulator mode, a complete 60-second run gives **15,000 samples, 78 beats, 89 final BPM and 0 mismatch flags**. The last RR is 624 ms. The nominal 436 software cycles and 48 hardware cycles give a 9.1× ratio.

## Other run modes

Run commands from the project root.

```sh
# RISC-V simulator with the recorded ECG
python pc/dashboard.py --port iss --source real --seconds 30 --speed 0

# Physical FPGA using its serial port
python pc/dashboard.py --port COM5 --source sweep --seconds 60 --speed 1

# Reproduce the screenshot and export the complete session without opening a window
python pc/dashboard.py --port fake --source sweep --seconds 60 --speed 0 --save dashboard_exports/sweep.png --export dashboard_exports/sweep
```

The dashboard uses the S18 board interface. At the team's base revision `17c208c`, its summary parser is incomplete. Automatic mode selects the S19 adapter when needed. Each sample is sent in lock-step with its seven-byte reply. Use `--transport team` to exercise a completed S18 link. ISS uses team-built firmware when available. Otherwise it runs the supplied reference images from a temporary directory and labels their origin on screen and in JSON. Use `--firmware team` to require the team build.

## Reproduce the checks

```sh
python -m unittest discover -s pc -p test_dashboard.py -v
python pc/verify_dashboard.py
```

The first command covers protocol, session state, controls and error paths. The second compares all exported samples across three recordings in two simulator modes and writes six screenshots, data files and a results matrix under `dashboard_exports/acceptance/`. For the optional native mouse-and-keyboard test, install `PySide6-Essentials==6.8.3` and run `python pc/verify_dashboard_controls.py`. It uses an offscreen Qt window.

The verification record is in `docs/S19_VALIDATION.txt`. The student handoff is in `docs/reports/S19_Shahzaib_Ahmed.md`. Hardware validation still requires a physical FPGA.

## Source map

| File | Purpose |
|---|---|
| `pc/dashboard.py` | CLI, session lifecycle, serial adapter, worker, buttons and exports |
| `pc/dashboard_view.py` | Desktop layout, signal plots, status readings, and selectors |
| `pc/data/` | Supplied recordings and data license |
| `docs/figures/s19_heart_atlas.png` | Optional illustration used in the heart-rate panel |
| `START_DASHBOARD.bat` | Windows demo launcher |
