@echo off
start "" powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "%~dp0desktop\guard.ps1" -Balanced
