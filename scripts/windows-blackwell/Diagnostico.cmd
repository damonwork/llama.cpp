@echo off
setlocal
powershell.exe -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Qwen.ps1" -Mode Diagnostico
set "result=%ERRORLEVEL%"
if not "%LLAMA_ZIP_TEST%"=="1" pause
exit /b %result%
