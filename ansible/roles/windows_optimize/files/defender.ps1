[CmdletBinding(SupportsShouldProcess)]
param([string[]]$ExclusionPaths = @())

$changes = @()
$have = @((Get-MpPreference).ExclusionPath)
foreach ($p in $ExclusionPaths) {
    if ((Test-Path -LiteralPath $p) -and ($have -notcontains $p)) {
        $changes += "Defender exclusion: $p"
        if (-not $Ansible.CheckMode) { Add-MpPreference -ExclusionPath $p }
    }
}
$Ansible.Changed = $changes.Count -gt 0
$Ansible.Result = @{ changes = $changes }
