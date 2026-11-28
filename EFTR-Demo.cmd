@echo off
chcp 65001 >nul
"%~dp0services\api\.venv\Scripts\python.exe" "%~dp0tools\start_local_demo.py" --scenarios
if errorlevel 1 pause
