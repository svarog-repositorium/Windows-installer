@echo off
rem Runs automatically at the end of Windows Setup (as SYSTEM), before the first logon.
rem Copies the post-install files to C:\ProgramData\COMP-Setup and registers the
rem "COMP-PostInstall" scheduled task (runs elevated at every admin logon until finished).
setlocal
set "SRC=%WINDIR%\Setup\Scripts"
set "DEST=%ProgramData%\COMP-Setup"
if not exist "%DEST%" mkdir "%DEST%"

copy /Y "%SRC%\PostInstall.ps1"   "%DEST%\PostInstall.ps1"   >nul 2>&1
copy /Y "%SRC%\CustomCommand.ps1" "%DEST%\CustomCommand.ps1" >nul 2>&1

echo [%date% %time%] SetupComplete.cmd started. Computer name: %COMPUTERNAME%>> "%DEST%\Setup.log"

if exist "%DEST%\PostInstall.ps1" (
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%DEST%\PostInstall.ps1" -Register >> "%DEST%\Setup.log" 2>&1
) else (
  echo [%date% %time%] ERROR: PostInstall.ps1 not found in %SRC%>> "%DEST%\Setup.log"
)
exit /b 0
