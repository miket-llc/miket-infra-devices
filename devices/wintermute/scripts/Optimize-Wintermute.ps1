<#
.SYNOPSIS
    Idempotent performance/debloat baseline for wintermute (Windows 11 Pro desktop).
.DESCRIPTION
    Codifies the 2026-11-11 cleanup (see docs/troubleshooting/2026-11-11-wintermute-performance-cleanup.md).
    Safe to re-run after Windows feature updates, which tend to re-enable services, re-add
    startup entries and re-provision Store apps. Does NOT uninstall Win32 programs - that was
    a one-off, listed in the troubleshooting doc.

    What it enforces:
      - No container runtime / local LLM leftovers (Docker, Podman, Ollama, vLLM mode switcher)
      - Hyper-V + Containers features off (WSL2 keeps VirtualMachinePlatform)
      - Hibernation off (no hiberfil.sys; sleep runbook already sets hibernate timeout = never)
      - Nahimic + DiagTrack disabled; vendor helper services demoted to Manual
      - Dead startup entries removed (Edge autolaunch, Epic, Opera, OneNote, Adobe CC autostart)
      - Consumer/bloat Store apps removed and deprovisioned
      - Consumer-features / ads / tips / tailored-experience registry off
      - ~/.wslconfig memory cap so WSL2 cannot balloon to 50% of RAM
      - Cache trim: temp, crash dumps, npm, NVIDIA driver download cache, shader cache > 90 days
.PARAMETER SkipCleanup
    Skip the cache/temp deletions (config-only run).
.NOTES
    Run as Administrator. Reboot afterwards if it reports a feature change.
#>
[CmdletBinding()]
param([switch]$SkipCleanup)

$ErrorActionPreference = 'Continue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Error "Run as Administrator"; exit 1 }
function Step($m) { Write-Host "`n[$m]" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "  + $m" -ForegroundColor Green }
function Skip($m) { Write-Host "  - $m" -ForegroundColor DarkGray }

# ---------------------------------------------------------------- startup entries
Step 'Startup entries'
$hkcuRun = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$hklmRun32 = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
$deadHkcu = @('Docker Desktop', 'io.podman_desktop.PodmanDesktop', 'EpicGamesLauncher', 'Opera Browser Assistant', 'Ollama')
$deadHkcu += (Get-ItemProperty $hkcuRun).PSObject.Properties.Name | Where-Object { $_ -like 'MicrosoftEdgeAutoLaunch_*' }
foreach ($n in $deadHkcu) {
    if ((Get-ItemProperty $hkcuRun).PSObject.Properties.Name -contains $n) { Remove-ItemProperty $hkcuRun -Name $n -Force; Ok "removed HKCU Run: $n" } else { Skip "absent: $n" }
}
foreach ($n in 'Adobe CCXProcess', 'Adobe Creative Cloud') {
    if ((Get-ItemProperty $hklmRun32 -ErrorAction SilentlyContinue).PSObject.Properties.Name -contains $n) { Remove-ItemProperty $hklmRun32 -Name $n -Force; Ok "removed HKLM Run: $n" } else { Skip "absent: $n" }
}
$lnk = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup\Send to OneNote.lnk"
if (Test-Path $lnk) { Remove-Item -LiteralPath $lnk -Force; Ok 'removed Send to OneNote.lnk' }

# ---------------------------------------------------------------- scheduled tasks
Step 'Scheduled tasks'
foreach ($t in 'Wintermute Auto Mode Switcher') {   # vLLM-era auto switcher, retired 2026-10-13
    if (Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue) { Unregister-ScheduledTask -TaskName $t -Confirm:$false; Ok "removed task: $t" } else { Skip "absent: $t" }
}
Get-ScheduledTask | Where-Object TaskName -match '^Opera' | ForEach-Object { Unregister-ScheduledTask -TaskName $_.TaskName -Confirm:$false; Ok "removed task: $($_.TaskName)" }
foreach ($t in 'NahimicSvc32Run', 'NahimicSvc64Run') {
    $x = Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
    if ($x -and $x.State -ne 'Disabled') { Disable-ScheduledTask -TaskName $t | Out-Null; Ok "disabled task: $t" } else { Skip "already off/absent: $t" }
}

# ---------------------------------------------------------------- services
Step 'Services'
foreach ($s in 'NahimicService', 'DiagTrack') {
    $svc = Get-Service $s -ErrorAction SilentlyContinue
    if ($svc -and $svc.StartType -ne 'Disabled') { Stop-Service $s -Force -ErrorAction SilentlyContinue; Set-Service $s -StartupType Disabled; Ok "disabled: $s" } else { Skip "already disabled/absent: $s" }
}
# Vendor helpers that their parent app (Synapse, AWCC, Maxon) starts on demand anyway
foreach ($s in 'Razer Chroma SDK Server', 'Razer Chroma SDK Service', 'Razer Chroma Stream Server', 'Razer Game Manager Service 3',
               'Red Giant Service', 'HapticService', 'DellTechHub', 'DellClientManagementService') {
    $svc = Get-Service $s -ErrorAction SilentlyContinue
    if ($svc -and $svc.StartType -eq 'Automatic') { Set-Service $s -StartupType Manual; Ok "-> Manual: $s" } else { Skip "already manual/absent: $s" }
}
# Keep: Tailscale, nxservice (NoMachine), sshd, Netdata, windows_exporter, GamingServices, NVIDIA, WSLService

# ---------------------------------------------------------------- power
Step 'Power'
if (Test-Path C:\hiberfil.sys) { powercfg /h off | Out-Null; Ok 'hibernation off (hiberfil.sys removed)' } else { Skip 'hibernation already off' }
$hb = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power').HiberbootEnabled
if ($hb -ne 0) { Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -Value 0 -Type DWord; Ok 'Fast Startup off' } else { Skip 'Fast Startup already off' }

# ---------------------------------------------------------------- windows features
Step 'Windows features (Hyper-V/Containers off; VirtualMachinePlatform + WSL stay)'
$restart = $false
foreach ($f in 'Microsoft-Hyper-V-All', 'Containers') {
    $st = (Get-WindowsOptionalFeature -Online -FeatureName $f -ErrorAction SilentlyContinue).State
    if ($st -eq 'Enabled') { $r = Disable-WindowsOptionalFeature -Online -FeatureName $f -NoRestart; if ($r.RestartNeeded) { $restart = $true }; Ok "disabled: $f" } else { Skip "already off: $f ($st)" }
}
foreach ($f in 'VirtualMachinePlatform', 'Microsoft-Windows-Subsystem-Linux') {
    $st = (Get-WindowsOptionalFeature -Online -FeatureName $f -ErrorAction SilentlyContinue).State
    if ($st -ne 'Enabled') { Write-Warning "$f is $st - WSL2 needs it enabled" } else { Skip "kept: $f" }
}

# ---------------------------------------------------------------- store apps
Step 'Store apps (remove + deprovision)'
$bloat = 'Microsoft.BingNews', 'Microsoft.BingSearch', 'Microsoft.BingWeather', 'Microsoft.GetHelp', 'Microsoft.WindowsFeedbackHub',
         'Microsoft.Windows.DevHome', 'Microsoft.PowerAutomateDesktop', 'Microsoft.WindowsMaps', 'Microsoft.People',
         'Microsoft.MicrosoftOfficeHub', 'Microsoft.M365Companions', 'Microsoft.Edge.GameAssist', 'Clipchamp.Clipchamp',
         'AmazonVideo.PrimeVideo', 'AppleInc.AppleTVWin', 'Microsoft.WindowsSoundRecorder', 'Microsoft.WindowsAlarms',
         'Microsoft.MicrosoftStickyNotes', 'Microsoft.Todos', 'MicrosoftTeams', 'Microsoft.YourPhone', 'Microsoft.SkypeApp',
         'Microsoft.MixedReality.Portal'
$prov = @()
try { $prov = Get-AppxProvisionedPackage -Online -ErrorAction Stop }
catch { Write-Warning "Get-AppxProvisionedPackage failed ($($_.Exception.Message.Trim())) - DISM refuses while a reboot is pending; deprovisioning skipped, re-run after reboot" }
foreach ($n in $bloat) {
    $pk = Get-AppxPackage -AllUsers -Name $n -ErrorAction SilentlyContinue
    if ($pk) { $pk | ForEach-Object { Remove-AppxPackage -Package $_.PackageFullName -AllUsers -ErrorAction SilentlyContinue }; Ok "removed: $n" }
    $pp = $prov | Where-Object DisplayName -eq $n
    if ($pp) { $pp | ForEach-Object { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction SilentlyContinue | Out-Null }; Ok "deprovisioned: $n" }
    if (-not $pk -and -not $pp) { Skip "absent: $n" }
}

# ---------------------------------------------------------------- consumer features / ads / tips (HKCU of the invoking user)
Step 'Privacy / suggestions'
$cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
foreach ($n in 'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled', 'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled',
               'SubscribedContent-310093Enabled', 'SilentInstalledAppsEnabled', 'SystemPaneSuggestionsEnabled', 'SoftLandingEnabled',
               'RotatingLockScreenOverlayEnabled', 'PreInstalledAppsEnabled', 'OemPreInstalledAppsEnabled') { Set-ItemProperty $cdm -Name $n -Value 0 -Type DWord -Force }
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -Name Enabled -Value 0 -Type DWord -Force
New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -Force | Out-Null
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -Name TailoredExperiencesWithDiagnosticDataEnabled -Value 0 -Type DWord -Force
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name Start_IrisRecommendations -Value 0 -Type DWord -Force
New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' -Force | Out-Null
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' -Name ScoobeSystemSettingEnabled -Value 0 -Type DWord -Force
Ok 'tips / suggestions / ads / silent app installs / tailored experiences off'

# ---------------------------------------------------------------- WSL memory cap
Step '.wslconfig'
$wslcfg = "$env:USERPROFILE\.wslconfig"
$want = @"
[wsl2]
memory=16GB
processors=8
swap=4GB

[experimental]
autoMemoryReclaim=gradual
sparseVhd=true
"@
$norm = { param($s) ($s -replace "`r`n", "`n").Trim() }
if (-not (Test-Path $wslcfg) -or ((& $norm (Get-Content $wslcfg -Raw)) -ne (& $norm $want))) { $want | Out-File $wslcfg -Encoding ascii; Ok 'written (16GB cap, gradual reclaim, sparse vhd)' } else { Skip 'already in place' }

# ---------------------------------------------------------------- cache trim
if (-not $SkipCleanup) {
    Step 'Cache trim'
    $freed = 0
    function Trim($path, $filter) {
        $items = Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue | Where-Object $filter
        $sz = ($items | Get-ChildItem -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        $sz += ($items | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum
        $items | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        return [double]$sz
    }
    $freed += Trim "$env:LOCALAPPDATA\Temp" { $_.LastWriteTime -lt (Get-Date).AddDays(-1) -and $_.Name -ne 'claude' }
    $freed += Trim 'C:\Windows\Temp' { $_.LastWriteTime -lt (Get-Date).AddDays(-1) }
    $freed += Trim "$env:LOCALAPPDATA\CrashDumps" { $true }
    $freed += Trim "$env:LOCALAPPDATA\npm-cache\_cacache" { $true }
    $freed += Trim "$env:LOCALAPPDATA\NVIDIA\DXCache" { -not $_.PSIsContainer -and $_.LastWriteTime -lt (Get-Date).AddDays(-90) }
    $freed += Trim 'C:\ProgramData\NVIDIA Corporation\NVIDIA app\UpdateFramework' { $true }
    $freed += Trim "$env:LOCALAPPDATA\Packages\OpenAI.Codex_2p2nqsd0c76g0\LocalCache\Local\pip\cache" { $true }
    Ok ("freed {0:N2} GB" -f ($freed / 1GB))
    Step 'DISM component cleanup (WinSxS)'
    $d = Start-Process dism.exe -ArgumentList '/Online', '/Cleanup-Image', '/StartComponentCleanup' -Wait -WindowStyle Hidden -PassThru
    if ($d.ExitCode -eq 0) { Ok 'done' } else { Write-Warning ("DISM exit {0} (0x{0:X8}) - 0x800F0806 means a reboot is pending; re-run afterwards" -f $d.ExitCode) }
}

Write-Host ''
if ($restart) { Write-Warning 'Windows feature change pending - reboot to finish removing Hyper-V/Containers.' }
Write-Host 'Optimize-Wintermute complete.' -ForegroundColor Cyan
