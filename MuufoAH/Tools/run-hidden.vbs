' Runs Update-Prices.ps1 without opening a window (Task Scheduler starts this file).
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File """ & dir & "\Update-Prices.ps1""", 0, False
