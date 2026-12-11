# Runs in the "specialize" pass of Windows Setup (as SYSTEM).
# Sets a random computer name COMP-10000..COMP-99999 BEFORE the first logon,
# so automatic logon is never broken by a later rename.
$base = 'C:\ProgramData\COMP-Setup'
$log  = Join-Path $base 'Setup.log'
try { New-Item -ItemType Directory -Path $base -Force | Out-Null } catch {}
function Log([string]$m) { try { Add-Content -Path $log -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) } catch {} }

try {
  $name = 'COMP-' + (Get-Random -Minimum 10000 -Maximum 100000)
  Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' -Name 'ComputerName' -Value $name -ErrorAction Stop
  Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters' -Name 'NV Hostname' -Value $name -ErrorAction Stop
  Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters' -Name 'Hostname' -Value $name -ErrorAction Stop
  Log ("specialize: computer name set to {0}" -f $name)
} catch {
  Log ("specialize: setting computer name failed: {0}" -f $_.Exception.Message)
}
exit 0
