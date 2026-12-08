@echo off
setlocal
cd /d "%~dp0"
set "dashboard_python=python"
if exist ".venv\Scripts\python.exe" (
  set "dashboard_python=.venv\Scripts\python.exe"
) else if not defined VIRTUAL_ENV (
  where py >nul 2>nul
  if not errorlevel 1 set "dashboard_python=py -3"
)
if "%~1"=="" (
  %dashboard_python% pc\dashboard.py --port fake --source sweep --seconds 60 --speed 1
) else (
  %dashboard_python% pc\dashboard.py %*
)
if errorlevel 1 (
  echo.
  echo Install Python 3.10 or later and run:
  echo   python -m pip install -r pc\requirements-dashboard.txt
  echo See docs\S19_DASHBOARD.md for setup and troubleshooting.
  pause
)
