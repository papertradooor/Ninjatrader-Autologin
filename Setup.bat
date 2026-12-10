@echo off
rem Installs NinjaTrader Auto Login, or updates the saved credentials if already installed.
rem Add -Remove to delete the saved credentials and shortcuts.
rem Runs from the temp folder so the download folder is not in use and can be cleaned up afterwards.
rem "& exit /b" is on the same line on purpose: Setup moves this file, and cmd must not read it again afterwards.
setlocal
pushd "%TEMP%"
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0Setup.ps1" %* & exit /b
