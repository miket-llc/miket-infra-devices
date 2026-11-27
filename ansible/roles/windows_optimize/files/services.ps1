[CmdletBinding(SupportsShouldProcess)]
param([string[]]$Disabled = @(), [string[]]$Manual = @())

# Absent services are skipped: vendor software differs per machine
$changes = @()
foreach ($s in $Disabled) {
    $svc = Get-Service -Name $s -ErrorAction SilentlyContinue
    if ($svc -and $svc.StartType -ne 'Disabled') {
        $changes += "disabled: $s"
        if (-not $Ansible.CheckMode) {
            Stop-Service -Name $s -Force -ErrorAction SilentlyContinue
            Set-Service -Name $s -StartupType Disabled
        }
    }
}
foreach ($s in $Manual) {
    $svc = Get-Service -Name $s -ErrorAction SilentlyContinue
    if ($svc -and $svc.StartType -eq 'Automatic') {
        $changes += "-> Manual: $s"
        if (-not $Ansible.CheckMode) { Set-Service -Name $s -StartupType Manual }
    }
}
$Ansible.Changed = $changes.Count -gt 0
$Ansible.Result = @{ changes = $changes }
