@echo off
setlocal
where pwsh.exe >nul 2>nul
if errorlevel 1 (
  powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0tools\Open-LocalClinicTest.ps1"
) else (
  pwsh.exe -NoProfile -File "%~dp0tools\Open-LocalClinicTest.ps1"
)
if errorlevel 1 pause
