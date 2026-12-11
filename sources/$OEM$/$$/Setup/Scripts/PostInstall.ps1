# =====================================================================================
#  COMP Windows 11 post-install
#  Order: 1) drivers from Windows Update (with reboots if needed)
#         2) Microsoft Office (official Microsoft installer, NO license / NO activation)
#         3) apps (WhatsApp, Slack, AnyDesk)
#         4) custom command (CustomCommand.ps1, PowerShell)
#  Starts automatically at every administrator logon (scheduled task "COMP-PostInstall")
#  and continues where it stopped after a reboot. When everything is done, the task removes itself.
#
#  Manual start (PowerShell as administrator):
#    powershell -ExecutionPolicy Bypass -File C:\ProgramData\COMP-Setup\PostInstall.ps1 -Manual       continue / run again
#    powershell -ExecutionPolicy Bypass -File C:\ProgramData\COMP-Setup\PostInstall.ps1 -CustomOnly   custom command only
#  Log: C:\ProgramData\COMP-Setup\PostInstall.log
# =====================================================================================
param(
  [switch]$Register,    # used by SetupComplete.cmd (SYSTEM): prepare account and task
  [switch]$Manual,      # started manually
  [switch]$CustomOnly   # run only the custom command
)

# ============================== SETTINGS ==============================
# Office Deployment Tool product ID. Only the installer runs; the license is configured later by you.
#   O365ProPlusRetail       Microsoft 365 Apps for enterprise  (Channel 'Current')   <- default
#   O365BusinessRetail      Microsoft 365 Apps for business    (Channel 'Current')
#   HomeBusiness2024Retail  Office Home & Business 2024        (Channel 'Current')
#   ProPlus2024Volume       Office LTSC Professional Plus 2024  (Channel 'PerpetualVL2024')
$OfficeProductId = 'O365ProPlusRetail'
$OfficeChannel   = 'Current'
$OfficeLanguage  = 'MatchOS'          # same language as Windows; e.g. 'uk-ua' or 'en-us' to force

# Apps: StoreId = Microsoft Store (tried first), WingetId = WinGet repository (used if no StoreId or Store failed).
$Apps = @(
  @{ Name = 'WhatsApp'; StoreId = '9NKSQGP7F2NH'; WingetId = $null },
  @{ Name = 'Slack';    StoreId = '9WZDNCRDK3WP'; WingetId = 'SlackTechnologies.Slack' },
  @{ Name = 'AnyDesk';  StoreId = $null;          WingetId = 'AnyDesk.AnyDesk' }
)

$MaxDriverPasses      = 1   # Windows Update driver rounds: 0 = skip drivers, 1 = usually enough
$DriverTimeoutMinutes = 20  # one driver that takes longer is skipped (logged) and setup goes on
$KeepAutoLogon   = $true    # $true = PC always signs in to LocalAdmin automatically
$AccountName     = 'LocalAdmin'
# =======================================================================

$TaskName    = 'COMP-PostInstall'
$Base        = Join-Path $env:ProgramData 'COMP-Setup'
$ScriptPath  = Join-Path $Base 'PostInstall.ps1'
$LogFile     = Join-Path $Base 'PostInstall.log'
$StateFile   = Join-Path $Base 'state.json'
$CustomFile  = Join-Path $Base 'CustomCommand.ps1'
$Winlogon    = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
New-Item -ItemType Directory -Path $Base -Force | Out-Null

function Log([string]$Message) {
  Write-Host ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
}

# ---------- Account: blank password that never expires + automatic logon ----------
function Repair-Account {
  & net.exe accounts /maxpwage:unlimited 2>&1 | Out-Null
  try {
    $u = [ADSI]("WinNT://{0}/{1},user" -f $env:COMPUTERNAME, $AccountName)
    $u.SetPassword('')                                   # blank password (also undoes a password set at the "expired" prompt)
    $u.Put('PasswordExpired', 0)                         # no "password expired / change password" prompt
    $u.Put('UserFlags', ([int]$u.Get('UserFlags') -bor 0x10000))   # password never expires
    $u.SetInfo()
    Log ("Account {0}: blank password, never expires, no change prompt." -f $AccountName)
  } catch {
    Log ("Account fix via ADSI failed ({0}); trying net user." -f $_.Exception.Message)
    Start-Process -FilePath 'cmd.exe' -ArgumentList "/c net user $AccountName `"`" & net user $AccountName /logonpasswordchg:no" -Wait -WindowStyle Hidden
    try { Set-LocalUser -Name $AccountName -PasswordNeverExpires $true -ErrorAction Stop } catch { Log ("Set-LocalUser: {0}" -f $_.Exception.Message) }
  }
}

function Set-AutoLogon([bool]$enabled) {
  try {
    if ($enabled) {
      Set-ItemProperty -Path $Winlogon -Name 'AutoAdminLogon'    -Value '1'
      Set-ItemProperty -Path $Winlogon -Name 'DefaultUserName'   -Value $AccountName
      Set-ItemProperty -Path $Winlogon -Name 'DefaultPassword'   -Value ''
      Set-ItemProperty -Path $Winlogon -Name 'DefaultDomainName' -Value $env:COMPUTERNAME
      Remove-ItemProperty -Path $Winlogon -Name 'AutoLogonCount' -ErrorAction SilentlyContinue
      Log 'Automatic logon enabled.'
    } else {
      Set-ItemProperty -Path $Winlogon -Name 'AutoAdminLogon' -Value '0'
      Log 'Automatic logon disabled.'
    }
  } catch { Log ("Auto-logon setting failed: {0}" -f $_.Exception.Message) }
}

# ---------- Scheduled task + desktop files ----------
function Register-PostInstallTask {
  $psArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Normal -File `"$ScriptPath`""
  try {
    $action   = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $psArgs
    $trigger  = New-ScheduledTaskTrigger -AtLogOn
    $trigger.Delay = 'PT20S'
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
                  -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 8) -MultipleInstances IgnoreNew
    try {
      $principal = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-544' -RunLevel Highest
      Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
    } catch {
      $grp = (New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')).Translate([System.Security.Principal.NTAccount]).Value
      $principal = New-ScheduledTaskPrincipal -GroupId $grp -RunLevel Highest
      Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
    }
    Log "Scheduled task '$TaskName' registered (starts at every administrator logon)."
  } catch {
    Log ("Task registration failed ({0}); using RunOnce fallback." -f $_.Exception.Message)
    & reg.exe add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' /v COMPPostInstall /t REG_SZ /d "powershell.exe $psArgs" /f | Out-Null
  }
}

function Invoke-CustomCommand {
  if (Test-Path $CustomFile) {
    Log ("Running custom command (PowerShell): {0}" -f $CustomFile)
    $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $CustomFile 2>&1
    $code = $LASTEXITCODE
    foreach ($line in $out) { Log ("  | {0}" -f $line) }
    Log ("Custom command exit code: {0}" -f $code)
  } else {
    Log ("Custom command file not found: {0}" -f $CustomFile)
  }
}

# ------------------------------------------------------------------
# Mode: called by SetupComplete.cmd (SYSTEM), before the first logon
# ------------------------------------------------------------------
if ($Register) {
  Repair-Account
  Set-AutoLogon $true      # needed during setup in any case
  Register-PostInstallTask
  exit 0
}

# ------------------------------------------------------------------
# Normal run
# ------------------------------------------------------------------
$mutex = New-Object System.Threading.Mutex($false, 'Global\COMP-PostInstall')
if (-not $mutex.WaitOne(0)) {
  Write-Host 'COMP setup is already running in another window.'
  Start-Sleep -Seconds 10
  exit 0
}

$Host.UI.RawUI.WindowTitle = 'COMP setup - do not close this window'
Start-Transcript -Path $LogFile -Append | Out-Null

function Get-State {
  if (Test-Path $StateFile) {
    try { return (Get-Content $StateFile -Raw | ConvertFrom-Json) } catch {}
  }
  return (New-State)
}
function New-State { [pscustomobject]@{ Stage = 'Drivers'; DriverPass = 0; Failures = ''; SkippedDriverIds = ''; SkippedDrivers = '' } }
function Save-State($s) { $s | ConvertTo-Json | Set-Content -Path $StateFile -Encoding ASCII }
function Add-Failure($s, [string]$what) {
  if ($s.Failures) { $s.Failures = $s.Failures + '; ' + $what } else { $s.Failures = $what }
  Save-State $s
}

function Wait-Internet([int]$Minutes = 30) {
  $deadline = (Get-Date).AddMinutes($Minutes)
  $n = 0
  while ((Get-Date) -lt $deadline) {
    $n++
    try {
      $r = Invoke-WebRequest -Uri 'http://www.msftconnecttest.com/connecttest.txt' -UseBasicParsing -TimeoutSec 10
      if ($r.Content -match 'Microsoft Connect Test') { Log 'Internet connectivity confirmed.'; return $true }
    } catch {}
    Log ("Internet not ready; waiting 20 seconds (check {0})." -f $n)
    Start-Sleep -Seconds 20
  }
  return $false
}

function Restart-AndResume([string]$why) {
  Repair-Account          # make sure automatic logon works after the reboot
  Set-AutoLogon $true
  Log ("Rebooting in 15 seconds: {0}. Setup continues automatically after logon." -f $why)
  try { Stop-Transcript | Out-Null } catch {}
  & shutdown.exe /r /t 15 /c "COMP setup: reboot, setup will continue automatically" | Out-Null
  exit 0
}

# ---------- Drivers ----------
function Wait-WindowsUpdateIdle([int]$MaxMinutes = 15) {
  try {
    $wuInstaller = New-Object -ComObject Microsoft.Update.Installer
    $deadline = (Get-Date).AddMinutes($MaxMinutes)
    while ($wuInstaller.IsBusy -and (Get-Date) -lt $deadline) {
      Log 'Windows is installing its own updates right now; waiting 30 seconds.'
      Start-Sleep -Seconds 30
    }
  } catch {}
}

# Downloads + installs ONE driver in a separate process, so a stuck download can be stopped by timeout.
$DriverJob = {
  param([string]$UpdateId)
  try {
    $session = New-Object -ComObject Microsoft.Update.Session
    $found = $session.CreateUpdateSearcher().Search("IsInstalled=0 and UpdateID='$UpdateId'")
    if ($found.Updates.Count -eq 0) { return @{ Ok = $true; Reboot = $false; Msg = 'already installed' } }
    $u = $found.Updates.Item(0)
    if (-not $u.EulaAccepted) { $u.AcceptEula() }
    $coll = New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$coll.Add($u)
    $dl = $session.CreateUpdateDownloader(); $dl.Updates = $coll
    $dr = $dl.Download()
    if ($dr.ResultCode -ne 2 -and $dr.ResultCode -ne 3) { return @{ Ok = $false; Reboot = $false; Msg = ('download result code {0}' -f $dr.ResultCode) } }
    $inst = $session.CreateUpdateInstaller(); $inst.Updates = $coll
    $ir = $inst.Install()
    return @{ Ok = ($ir.ResultCode -eq 2 -or $ir.ResultCode -eq 3); Reboot = [bool]$ir.RebootRequired; Msg = ('install result code {0}' -f $ir.ResultCode) }
  } catch {
    return @{ Ok = $false; Reboot = $false; Msg = $_.Exception.Message }
  }
}

function Install-DriverUpdates($state) {
  Wait-WindowsUpdateIdle 15
  Log 'Searching Windows Update for drivers (can take a few minutes)...'
  $searcher = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
  $result = $null
  for ($t = 1; $t -le 3 -and -not $result; $t++) {
    try { $result = $searcher.Search("IsInstalled=0 and Type='Driver' and IsHidden=0") }
    catch { Log ("Windows Update search failed (try {0}/3): {1}" -f $t, $_.Exception.Message); Start-Sleep -Seconds 60 }
  }
  if (-not $result) { throw 'Windows Update search failed 3 times.' }

  $skipped = @($state.SkippedDriverIds -split ';' | Where-Object { $_ })
  $list = @()
  for ($i = 0; $i -lt $result.Updates.Count; $i++) {
    $u = $result.Updates.Item($i)
    if ($skipped -contains $u.Identity.UpdateID) { continue }
    $list += [pscustomobject]@{ Id = $u.Identity.UpdateID; Title = $u.Title; SizeMB = [math]::Round([double]$u.MaxDownloadSize / 1MB, 1) }
  }
  if ($list.Count -eq 0) { return @{ Count = 0; RebootRequired = $false } }

  Log ("Found {0} driver(s):" -f $list.Count)
  foreach ($d in $list) { Log ("  - {0} ({1} MB)" -f $d.Title, $d.SizeMB) }

  $reboot = $false
  $n = 0
  foreach ($d in $list) {
    $n++
    Wait-WindowsUpdateIdle 10
    Log ("Driver {0}/{1}: {2} ({3} MB) - downloading and installing (limit {4} min)." -f $n, $list.Count, $d.Title, $d.SizeMB, $DriverTimeoutMinutes)
    $job = Start-Job -ScriptBlock $DriverJob -ArgumentList $d.Id
    $started = Get-Date
    while (-not (Wait-Job -Job $job -Timeout 60)) {
      $mins = [int][math]::Floor(((Get-Date) - $started).TotalMinutes)
      if ($mins -ge $DriverTimeoutMinutes) { break }
      Log ("  still working... {0} min" -f $mins)
    }

    $res = $null
    if ($job.State -eq 'Running') {
      Stop-Job -Job $job
      Log ("  SKIPPED: no result after {0} minutes." -f $DriverTimeoutMinutes)
    } else {
      $res = Receive-Job -Job $job -ErrorAction SilentlyContinue | Select-Object -Last 1
    }
    Remove-Job -Job $job -Force -ErrorAction SilentlyContinue

    if ($res -and $res.Ok) {
      Log ("  OK ({0})" -f $res.Msg)
    } else {
      if ($res) { Log ("  FAILED ({0})" -f $res.Msg) }
      $state.SkippedDriverIds = (@($skipped) + $d.Id) -join ';'
      $skipped = @($state.SkippedDriverIds -split ';' | Where-Object { $_ })
      if ($state.SkippedDrivers) { $state.SkippedDrivers = $state.SkippedDrivers + ' | ' + $d.Title } else { $state.SkippedDrivers = $d.Title }
      Save-State $state
    }
    if ($res -and $res.Reboot) { $reboot = $true }
  }
  return @{ Count = $list.Count; RebootRequired = $reboot }
}

# ---------- Office ----------
function Test-OfficeInstalled {
  try {
    $ids = (Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction Stop).ProductReleaseIds
    return (($ids -split ',') -contains $OfficeProductId)
  } catch { return $false }
}

function Install-OfficeOdt {
  $odtDir = Join-Path $Base 'ODT'
  New-Item -ItemType Directory -Path $odtDir -Force | Out-Null
  $setup = Join-Path $odtDir 'setup.exe'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Log 'Downloading Office Deployment Tool setup.exe from Microsoft CDN.'
  Invoke-WebRequest -Uri 'https://officecdn.microsoft.com/pr/wsus/setup.exe' -OutFile $setup -UseBasicParsing

  $sig = Get-AuthenticodeSignature -FilePath $setup
  if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
    throw ("setup.exe signature check failed: {0} / {1}" -f $sig.Status, $sig.SignerCertificate.Subject)
  }
  Log 'setup.exe digital signature: valid, Microsoft Corporation.'

  $cfg = Join-Path $odtDir 'configuration.xml'
@"
<Configuration>
  <Add OfficeClientEdition="64" Channel="$OfficeChannel">
    <Product ID="$OfficeProductId">
      <Language ID="$OfficeLanguage" Fallback="en-us" />
    </Product>
  </Add>
  <Display Level="None" AcceptEULA="TRUE" />
  <Property Name="AUTOACTIVATE" Value="0" />
  <Property Name="FORCEAPPSHUTDOWN" Value="TRUE" />
  <Updates Enabled="TRUE" />
</Configuration>
"@ | Set-Content -Path $cfg -Encoding UTF8

  Log ("Installing Microsoft Office: {0}, channel {1}, 64-bit, no activation. This can take 10-30 minutes." -f $OfficeProductId, $OfficeChannel)
  $p = Start-Process -FilePath $setup -ArgumentList @('/configure', "`"$cfg`"") -Wait -PassThru
  Log ("Office setup exit code: {0}" -f $p.ExitCode)
  return $p.ExitCode
}

# ---------- WinGet / apps ----------
function Get-WingetPath {
  try {
    Add-AppxPackage -RegisterByFamilyName -MainPackage 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe' -ErrorAction Stop
  } catch { Log ("App Installer re-registration: {0}" -f $_.Exception.Message) }
  for ($i = 1; $i -le 20; $i++) {
    $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidate = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path $candidate) { return $candidate }
    Log ("WinGet not available yet; waiting 30 seconds ({0}/20)." -f $i)
    Start-Sleep -Seconds 30
  }
  return $null
}

$WingetOkCodes = @(0, -1978335189, -1978335135)   # OK, no applicable update, already installed

function Install-WithWinget([string]$winget, [string]$id, [string]$source, [string]$name) {
  for ($attempt = 1; $attempt -le 2; $attempt++) {
    Log ("Installing {0}: {1} from {2} (attempt {3}/2)." -f $name, $id, $source, $attempt)
    $wgArgs = @('install', '--id', $id, '--exact', '--source', $source,
                '--accept-source-agreements', '--accept-package-agreements',
                '--silent', '--disable-interactivity')
    try {
      $p = Start-Process -FilePath $winget -ArgumentList $wgArgs -Wait -PassThru -NoNewWindow
      Log ("WinGet exit code: {0}" -f $p.ExitCode)
      if ($WingetOkCodes -contains $p.ExitCode) { return $true }
    } catch { Log ("WinGet error: {0}" -f $_.Exception.Message) }
    Start-Sleep -Seconds 30
  }
  return $false
}

# ===================================== MAIN =====================================
try {
  if ($CustomOnly) {
    Log 'Started manually: custom command only.'
    Invoke-CustomCommand
    Log 'Done. This window closes in 20 seconds.'
    Start-Sleep -Seconds 20
    return
  }

  $state = Get-State
  foreach ($prop in 'Failures', 'SkippedDriverIds', 'SkippedDrivers') {
    if (-not ($state.PSObject.Properties.Name -contains $prop)) { $state | Add-Member -NotePropertyName $prop -NotePropertyValue '' }
  }

  if ($Manual -and $state.Stage -eq 'Done') {
    Log 'Started manually after setup was finished: running everything again (installed items are skipped).'
    $state = New-State
    Save-State $state
  }
  if ($Manual) { Register-PostInstallTask }   # so it can continue after a reboot

  Log ("Post-install run. User: {0}; computer: {1}; stage: {2}" -f $env:USERNAME, $env:COMPUTERNAME, $state.Stage)

  # Keep the account passwordless and auto-logon working until setup is finished.
  if (-not $Manual -and $state.Stage -ne 'Done') {
    Repair-Account
    Set-AutoLogon $true
  }

  if ($state.Stage -ne 'Custom' -and $state.Stage -ne 'Done') {
    if (-not (Wait-Internet 30)) {
      Log 'ERROR: no internet after 30 minutes. Connect the network and reboot (or start PostInstall.ps1 -Manual).'
      return
    }
  }

  # ---- 1. Drivers ----
  if ($state.Stage -eq 'Drivers') {
    while ($state.DriverPass -lt $MaxDriverPasses) {
      $state.DriverPass = $state.DriverPass + 1
      Save-State $state
      Log ("Driver round {0}/{1}." -f $state.DriverPass, $MaxDriverPasses)
      try {
        $r = Install-DriverUpdates $state
        if ($r.Count -eq 0) { Log 'No more driver updates offered by Windows Update.'; break }
        if ($r.RebootRequired) { Restart-AndResume 'driver installation requires a reboot' }
      } catch {
        Log ("Driver step failed: {0}" -f $_.Exception.Message)
        Add-Failure $state 'Drivers'
        break
      }
    }
    $state.Stage = 'Office'; Save-State $state
  }

  # ---- 2. Microsoft Office (no license) ----
  if ($state.Stage -eq 'Office') {
    if (Test-OfficeInstalled) {
      Log 'Microsoft Office is already installed; skipping.'
    } else {
      try { [void](Install-OfficeOdt) } catch { Log ("Office (ODT) failed: {0}" -f $_.Exception.Message) }

      if (-not (Test-OfficeInstalled) -and $OfficeProductId -eq 'O365ProPlusRetail') {
        Log 'Trying fallback: WinGet package Microsoft.Office (official Microsoft 365 Apps installer).'
        $wg = Get-WingetPath
        if ($wg) { [void](Install-WithWinget $wg 'Microsoft.Office' 'winget' 'Microsoft Office') }
      }

      if (Test-OfficeInstalled) { Log 'SUCCESS: Microsoft Office installed (not activated - license to be configured manually).' }
      else { Log 'FAILED: Microsoft Office was not installed.'; Add-Failure $state 'Office' }
    }
    $state.Stage = 'Apps'; Save-State $state
  }

  # ---- 3. Apps ----
  if ($state.Stage -eq 'Apps') {
    $winget = Get-WingetPath
    if (-not $winget) {
      Log 'FAILED: WinGet/App Installer not available; apps not installed.'
      Add-Failure $state 'WinGet'
    } else {
      Log ("Using WinGet: {0}" -f $winget)
      foreach ($app in $Apps) {
        $ok = $false
        if ($app.StoreId) { $ok = Install-WithWinget $winget $app.StoreId 'msstore' $app.Name }
        if (-not $ok -and $app.WingetId) { $ok = Install-WithWinget $winget $app.WingetId 'winget' $app.Name }
        if ($ok) { Log ("SUCCESS: {0}" -f $app.Name) } else { Log ("FAILED: {0}" -f $app.Name); Add-Failure $state $app.Name }
      }
    }
    $state.Stage = 'Custom'; Save-State $state
  }

  # ---- 4. Custom command ----
  if ($state.Stage -eq 'Custom') {
    # Mark first, so the custom command never runs twice even if it reboots the PC.
    $state.Stage = 'Done'; Save-State $state
    Invoke-CustomCommand
  }

  # ---- Finish ----
  if ($state.Stage -eq 'Done') {
    if (-not $KeepAutoLogon) { Set-AutoLogon $false }

    # Fallback: if the specialize-pass rename did not work, rename now (applies after next reboot).
    if ($env:COMPUTERNAME -notlike 'COMP-*') {
      $n = 'COMP-' + (Get-Random -Minimum 10000 -Maximum 100000)
      try {
        Rename-Computer -NewName $n -Force -ErrorAction Stop
        Set-ItemProperty -Path $Winlogon -Name 'DefaultDomainName' -Value $n
        Log ("Computer renamed to {0} (takes effect after reboot)." -f $n)
      } catch { Log ("Rename failed: {0}" -f $_.Exception.Message) }
    }

    try { Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop; Log 'Scheduled task removed.' } catch {}
    if ($state.SkippedDrivers) {
      Log ("Drivers not installed (install later: Settings > Windows Update > Advanced options > Optional updates): {0}" -f $state.SkippedDrivers)
    }
    if ($state.Failures) { Log ("FINISHED WITH ERRORS: {0}. See details above; run PostInstall.ps1 -Manual to retry." -f $state.Failures) }
    else { Log 'FINISHED: all steps completed successfully.' }
    Log 'This window closes in 60 seconds.'
    Start-Sleep -Seconds 60
  }
} catch {
  Log ("Unexpected error: {0}" -f $_.Exception.Message)
  Start-Sleep -Seconds 60
} finally {
  try { Stop-Transcript | Out-Null } catch {}
  try { $mutex.ReleaseMutex() } catch {}
}
