@echo off
rem ham-radio-tools installer for people who'd rather double-click than open PowerShell.
rem Downloads install.ps1 from the latest release and runs it. Arguments are
rem passed through, for example:  install.cmd -Only ofm,hamzip   or   install.cmd -DryRun
setlocal
set "URL=https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create((Invoke-RestMethod -UseBasicParsing '%URL%'))) %*"
set "RC=%ERRORLEVEL%"
rem keep the window open when it was double-clicked (no arguments)
if "%~1"=="" pause
endlocal & exit /b %RC%
