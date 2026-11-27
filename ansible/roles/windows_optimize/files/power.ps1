[CmdletBinding(SupportsShouldProcess)]
param([bool]$HibernationOff = $false, [bool]$PcieAspmAcOff = $false)

$changes = @()
if ($HibernationOff -and (Test-Path C:\hiberfil.sys -ErrorAction SilentlyContinue)) {
    $changes += 'hibernation off (hiberfil.sys removed)'
    if (-not $Ansible.CheckMode) { powercfg /h off | Out-Null }
}
if ($PcieAspmAcOff) {
    # The AC then DC "Current ... Power Setting Index: 0x0000000N" lines (labels are localized); 0 = Off
    $vals = @(powercfg /query SCHEME_CURRENT SUB_PCIEXPRESS ASPM | Select-String '0x([0-9a-f]{8})\s*$' | ForEach-Object { $_.Matches[0].Groups[1].Value })
    $ac = "0x$($vals[0])"
    if ($vals.Count -lt 2) { Write-Warning 'could not read the PCIe ASPM setting from powercfg' }
    elseif ([Convert]::ToInt32($vals[0], 16) -ne 0) {
        $changes += "PCIe ASPM on AC: $ac -> off"
        if (-not $Ansible.CheckMode) {
            powercfg /setacvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 0
            powercfg /setactive SCHEME_CURRENT
        }
    }
}
$Ansible.Changed = $changes.Count -gt 0
$Ansible.Result = @{ changes = $changes }
