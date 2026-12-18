@echo off
setlocal
powershell.exe -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Qwen.ps1" -Mode Diagnostico
set "result=%ERRORLEVEL%"
pause
exit /b %result%
