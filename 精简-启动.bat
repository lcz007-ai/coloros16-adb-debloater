@echo off
rem English-only to avoid codepage issues
cd /d "%~dp0"
where pwsh >nul 2>nul
if %errorlevel%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "clean-coloros16.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "clean-coloros16.ps1"
)
