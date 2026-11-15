[CmdletBinding(SupportsShouldProcess)]
param([string[]]$Packages = @())

# Remove for all users and deprovision; DISM refuses while a feature change awaits reboot
$changes = @()
$prov = @()
try { $prov = Get-AppxProvisionedPackage -Online -ErrorAction Stop }
catch { Write-Warning "Get-AppxProvisionedPackage failed ($($_.Exception.Message.Trim())) - reboot pending? deprovisioning skipped, re-run after reboot" }

foreach ($n in $Packages) {
    foreach ($pk in @(Get-AppxPackage -AllUsers -Name $n -ErrorAction SilentlyContinue)) {
        $changes += "removed: $($pk.PackageFullName)"
        if (-not $Ansible.CheckMode) {
            try { Remove-AppxPackage -Package $pk.PackageFullName -AllUsers -ErrorAction Stop }
            catch { Write-Warning "remove $n : $($_.Exception.Message.Trim())" }
        }
    }
    foreach ($pp in @($prov | Where-Object DisplayName -eq $n)) {
        $changes += "deprovisioned: $($pp.PackageName)"
        if (-not $Ansible.CheckMode) {
            try { Remove-AppxProvisionedPackage -Online -PackageName $pp.PackageName -ErrorAction Stop | Out-Null }
            catch { Write-Warning "deprovision $n : $($_.Exception.Message.Trim())" }
        }
    }
}
$Ansible.Changed = $changes.Count -gt 0
$Ansible.Result = @{ changes = $changes }
