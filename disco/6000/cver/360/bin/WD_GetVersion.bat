@echo off

set wdPath="C:\Program Files\Windows Defender\MpCmdRun.exe"

if exist %wdPath% (
	call :GetWindowsDefenderVersion
)

goto :EOF

:GetWindowsDefenderVersion
	echo Getting Windows Defender information.

	call PowerShell -Command "Get-MpComputerStatus">C:\Temp\WD_Version.log
exit /b 1
