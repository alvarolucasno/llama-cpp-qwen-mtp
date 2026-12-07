@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-strata-qwen4.ps1" %*
exit /b %errorlevel%
