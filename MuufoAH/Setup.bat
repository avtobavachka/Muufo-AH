@echo off
setlocal
title Muufo AH setup
set "TOOLS=%~dp0Tools"
echo Muufo AH: setting up the price updates...
echo.
schtasks /Create /F /SC MINUTE /MO 15 /TN "Muufo AH prices" /TR "wscript.exe \"%TOOLS%\run-hidden.vbs\"" >nul
if errorlevel 1 (
  echo Could not create the update task.
  echo Right-click Setup.bat and choose "Run as administrator", then try again.
  pause
  exit /b 1
)
echo Downloading the first prices...
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOLS%\Update-Prices.ps1"
if errorlevel 1 (
  echo.
  echo Could not download the prices. Check your internet and run Setup.bat again.
  pause
  exit /b 1
)
echo.
echo Done. Prices now update by themselves every 15 minutes.
echo In the game, type /reload to load the newest prices.
echo.
pause
