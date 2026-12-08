RV-BEAT - GROUP 3 / S19
Shahzaib Ahmed - PC live dashboard

1. Install Python 3.10 or newer.
2. Open a terminal in this folder and run:
     python -m pip install -r pc/requirements-dashboard.txt
3. Run:
     python pc/dashboard.py --port fake --source sweep
   Windows: after setup, START_DASHBOARD.bat also starts the dashboard.

Start / Restart, Pause / Resume, Stop, Save PNG and Export data are in the GUI.
Use fake for a board-free demo, iss for RISC-V simulation, or the actual board's
COM/USB port for the FPGA. Stop before changing settings and restarting.

Full guide and demo explanation: docs/S19_DASHBOARD.md
Test results: docs/S19_VALIDATION.txt
Student report: docs/reports/S19_Shahzaib_Ahmed.md
Preview: docs/figures/s19_dashboard.png

Before submitting, enter your actual hours and personal reflection in the
student report and review the code so you can explain it in the viva.

Tests:
  python -m unittest discover -s pc -p test_dashboard.py -v
  python pc/verify_dashboard.py

The complete team project is included for running the dashboard. The S19 code
uses the team's source files and supplied data. Other students' source files
are unchanged. S18's link on the base main branch is unfinished; an adapter is
contained inside dashboard.py and is documented. In ISS auto mode the supplied
reference firmware is used when team firmware images are missing, and the
dashboard labels this explicitly. Fake cycle counts are nominal and simulator
cycle counts are approximate. A physical FPGA demo is still required for board
validation. No background image or internet is required to run after setup.
