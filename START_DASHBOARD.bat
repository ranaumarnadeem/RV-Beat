@echo off
setlocal
cd /d "%~dp0"
where py >nul 2>nul
if %errorlevel% equ 0 (
  py -3 pc\dashboard.py %*
) else (
  python pc\dashboard.py %*
)
if errorlevel 1 (
  echo.
  echo Install Python 3.10 or later and run:
  echo   python -m pip install -r pc\requirements-dashboard.txt
  echo See docs\S19_DASHBOARD.md for setup and troubleshooting.
  pause
)
