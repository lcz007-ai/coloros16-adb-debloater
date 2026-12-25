@echo off
rem English-only to avoid Windows codepage issues
cd /d "%~dp0"
where pwsh >nul 2>nul
if %errorlevel%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "freeze-keep.ps1" -Interactive
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "freeze-keep.ps1" -Interactive
)
if not %errorlevel%==0 pause
