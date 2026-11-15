[CmdletBinding(SupportsShouldProcess)]
param(
    [object[]]$Paths = @(),     # @{ path; age_days (0 = everything); files_only }
    [string[]]$Keep = @(),
    [bool]$ComponentCleanup = $false
)

# Deletes top-level entries of each path older than age_days (by LastWriteTime)
$changes = @()
$freed = 0.0
foreach ($p in $Paths) {
    if (-not (Test-Path -LiteralPath $p.path)) { continue }
    $age = [int]$p.age_days
    $items = Get-ChildItem -LiteralPath $p.path -Force -ErrorAction SilentlyContinue | Where-Object {
        $Keep -notcontains $_.Name -and
        ($age -eq 0 -or $_.LastWriteTime -lt (Get-Date).AddDays(-$age)) -and
        (-not $p.files_only -or -not $_.PSIsContainer)
    }
    if (-not $items) { continue }
    $sz = [double](($items | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum)
    $sz += [double](($items | Where-Object PSIsContainer | Get-ChildItem -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum)
    $freed += $sz
    $changes += ('{0}: {1} item(s), {2:N2} GB' -f $p.path, @($items).Count, ($sz / 1GB))
    if (-not $Ansible.CheckMode) { $items | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($ComponentCleanup -and -not $Ansible.CheckMode) {
    $d = Start-Process dism.exe -ArgumentList '/Online', '/Cleanup-Image', '/StartComponentCleanup' -Wait -WindowStyle Hidden -PassThru
    if ($d.ExitCode -eq 0) { $changes += 'DISM component cleanup done' }
    else { Write-Warning ("DISM exit {0} (0x{0:X8}) - 0x800F0806 means a reboot is pending; re-run afterwards" -f $d.ExitCode) }
}

$Ansible.Changed = $changes.Count -gt 0
$Ansible.Result = @{ changes = $changes; freed_gb = [math]::Round($freed / 1GB, 2) }
