@echo off
setlocal
title Muufo Moolah
set "TOOLS=%~dp0Tools"
echo Muufo Moolah: setting up the price updates...
echo.
schtasks /Create /F /SC MINUTE /MO 2 /TN "Muufo AH prices" /TR "wscript.exe \"%TOOLS%\run-hidden.vbs\"" >nul
if errorlevel 1 (
  echo Could not create the update task.
  echo Right-click StartMe.bat and choose "Run as administrator", then try again.
  pause
  exit /b 1
)
echo Downloading the first prices...
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOLS%\Update-Prices.ps1"
if errorlevel 1 (
  echo.
  echo Could not download the prices. Check your internet and run StartMe.bat again.
  pause
  exit /b 1
)
echo.
echo Done. Prices now update by themselves every 2 minutes.
echo In the game, type /reload to load the newest prices.
echo.
pause
