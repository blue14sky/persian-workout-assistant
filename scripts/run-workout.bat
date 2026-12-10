@echo off
setlocal
title FITO Local Preview - No Docker
cd /d "%~dp0"
echo ============================================
echo FITO Local Preview - Python / SQLite
echo ============================================
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-workout.ps1"
set "RESULT=%ERRORLEVEL%"
echo.
if "%RESULT%"=="0" (
  echo SUCCESS - The site should now be open in your browser.
  echo To launch again, double-click this BAT file.
) else (
  echo FAILED - Error code: %RESULT%
  echo Please copy the error shown above.
)
echo.
echo This window will remain open until you press a key.
pause
exit /b %RESULT%
