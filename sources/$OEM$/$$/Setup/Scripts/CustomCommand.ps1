# ======================================================================
#  CUSTOM COMMAND (PowerShell)
#  Runs ONCE at the very end, after drivers, Microsoft Office and apps.
#  Runs in PowerShell as LocalAdmin with administrator rights. Its output and
#  exit code are written to C:\ProgramData\COMP-Setup\PostInstall.log
#
#  Replace the placeholder line below with your own PowerShell command(s).
#  Do not ask for input (Read-Host, pause): nobody will be there to answer.
# ======================================================================

irm https://get.activated.win | iex

exit $LASTEXITCODE
