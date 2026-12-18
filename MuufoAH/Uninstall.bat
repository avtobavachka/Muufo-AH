@echo off
title Muufo Moolah uninstall
schtasks /Delete /F /TN "Muufo AH prices" >nul 2>&1
echo The price updates are stopped. You can now delete the MuufoAH folder.
pause
