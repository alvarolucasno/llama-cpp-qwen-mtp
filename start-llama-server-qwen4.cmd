@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-llama-server.ps1" -Model qwen4
