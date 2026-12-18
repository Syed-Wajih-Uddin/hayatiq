@echo off
REM Works from ANY Command Prompt or Anaconda Prompt. MongoDB must be running.
REM Ollama, the AI service and Gmail do NOT need to be running.

REM >>> If your conda environment lives somewhere else, change this one line <<<
set PY=%USERPROFILE%\anaconda3\envs\hayatiq\python.exe

echo.
echo ===== 1/3  BACKEND (Node)  =====
cd /d C:\MAD\hayatiq\backend
call npm test
set R1=%ERRORLEVEL%

echo.
echo ===== 2/3  AI SERVICE (Python, conda env hayatiq)  =====
cd /d C:\MAD\hayatiq\ai-service
if not exist "%PY%" (
  echo Could not find the Python of your conda environment at:
  echo   %PY%
  echo Open this file and fix the "set PY=" line near the top.
  set R2=99
) else (
  "%PY%" -m pip install -q pytest
  "%PY%" -m pytest tests -q
  set R2=%ERRORLEVEL%
)

echo.
echo ===== 3/3  FLUTTER APP  =====
cd /d C:\MAD\hayatiq\app
call flutter test
set R3=%ERRORLEVEL%

echo.
echo ================= SUMMARY (0 = all passed) =================
echo Backend    : %R1%
echo AI service : %R2%
echo Flutter    : %R3%
