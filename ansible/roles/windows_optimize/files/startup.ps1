[CmdletBinding(SupportsShouldProcess)]
param(
    [string[]]$RunRemove = @(),
    [string[]]$RunRemoveMachine = @(),
    [string[]]$RunDisable = @(),
    [string[]]$StartupFolderRemove = @(),
    [string[]]$PackagedStartupDisable = @(),
    [string]$UserHome = $env:USERPROFILE
)

$changes = @()
function Get-Names($key) {
    if (Test-Path $key) { (Get-ItemProperty $key).PSObject.Properties.Name | Where-Object { $_ -notlike 'PS*' } } else { @() }
}
function Match($names, $patterns) { $names | Where-Object { $n = $_; $patterns | Where-Object { $n -like $_ } } }

# Run entries to delete outright
$hkcuRun = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
foreach ($n in @(Match (Get-Names $hkcuRun) $RunRemove)) {
    $changes += "removed HKCU Run: $n"
    if (-not $Ansible.CheckMode) { Remove-ItemProperty $hkcuRun -Name $n -Force }
}
foreach ($key in 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
    foreach ($n in @(Match (Get-Names $key) $RunRemoveMachine)) {
        $changes += "removed HKLM Run: $n"
        if (-not $Ansible.CheckMode) { Remove-ItemProperty $key -Name $n -Force }
    }
}

# Run entries kept installed but switched off (same as Task Manager > Startup > Disable)
$approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
$disabled = [byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
foreach ($n in @(Match (Get-Names $hkcuRun) $RunDisable)) {
    $cur = (Get-ItemProperty $approved -Name $n -ErrorAction SilentlyContinue).$n
    if ($null -eq $cur -or $cur[0] -ne 3) {
        $changes += "disabled startup: $n"
        if (-not $Ansible.CheckMode) {
            if (-not (Test-Path $approved)) { New-Item $approved -Force | Out-Null }
            Set-ItemProperty $approved -Name $n -Value $disabled -Type Binary
        }
    }
}

# Startup folder shortcuts
foreach ($n in $StartupFolderRemove) {
    $lnk = Join-Path $UserHome "AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\$n"
    if (Test-Path -LiteralPath $lnk) {
        $changes += "removed startup shortcut: $n"
        if (-not $Ansible.CheckMode) { Remove-Item -LiteralPath $lnk -Force }
    }
}

# Store-app startup tasks: State 1 = disabled by user; only touch packages that are installed
$sad = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
foreach ($t in $PackagedStartupDisable) {
    $k = "$sad\$t"
    if ((Test-Path $k) -and (Get-ItemProperty $k -ErrorAction SilentlyContinue).State -ne 1) {
        $changes += "disabled startup task: $t"
        if (-not $Ansible.CheckMode) { Set-ItemProperty $k -Name State -Value 1 -Type DWord }
    }
}

$Ansible.Changed = $changes.Count -gt 0
$Ansible.Result = @{ changes = $changes }
