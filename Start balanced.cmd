@echo off
set "PS=%SystemRoot%\SysWOW64\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" set "PS=powershell"
start "" "%PS%" -NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "%~dp0desktop\guard.ps1" -Balanced
