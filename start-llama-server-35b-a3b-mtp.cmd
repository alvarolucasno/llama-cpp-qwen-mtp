@echo off
call "%~dp0stop-llama-server.cmd"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-llama-server.ps1" -Model 35b-a3b
