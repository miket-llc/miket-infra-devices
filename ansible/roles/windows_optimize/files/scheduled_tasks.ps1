[CmdletBinding(SupportsShouldProcess)]
param(
    [string[]]$Disable = @(),       # full task paths ('\Microsoft\Windows\...\Consolidator') or bare names
    [string[]]$DisableFolders = @(),
    [string[]]$Remove = @()         # task-name regexes
)

$changes = @()
$tasks = @()
foreach ($t in $Disable) {
    $i = $t.LastIndexOf('\')
    if ($i -lt 0) { $tasks += @(Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue); continue }
    $tasks += @(Get-ScheduledTask -TaskPath $t.Substring(0, $i + 1) -TaskName $t.Substring($i + 1) -ErrorAction SilentlyContinue)
}
foreach ($f in $DisableFolders) { $tasks += @(Get-ScheduledTask -TaskPath "$f*" -ErrorAction SilentlyContinue) }
foreach ($x in $tasks | Where-Object State -ne 'Disabled') {
    $changes += "disabled task: $($x.TaskPath)$($x.TaskName)"
    if (-not $Ansible.CheckMode) { $x | Disable-ScheduledTask | Out-Null }
}

foreach ($re in $Remove) {
    foreach ($x in @(Get-ScheduledTask | Where-Object TaskName -match $re)) {
        $changes += "removed task: $($x.TaskPath)$($x.TaskName)"
        if (-not $Ansible.CheckMode) { $x | Unregister-ScheduledTask -Confirm:$false }
    }
}

$Ansible.Changed = $changes.Count -gt 0
$Ansible.Result = @{ changes = $changes }
