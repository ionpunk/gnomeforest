$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$migrationScript = Join-Path $repoRoot 'scripts/migrate-vikunja-to-github.ps1'
$exportPath = Join-Path $repoRoot '.development/gnome-130/export-smoke.json'
& $migrationScript -Action Export -ExportPath $exportPath

$export = Get-Content -LiteralPath $exportPath -Raw | ConvertFrom-Json
if ($export.schemaVersion -ne 1) { throw 'Unexpected export schema version.' }
if ($export.ticketCount -le 0 -or $export.ticketCount -ne $export.tickets.Count) {
    throw 'The export ticket count does not match its records.'
}

$requiredStatuses = @('Backlog', 'Ready', 'In Progress', 'Blocked', 'Review', 'Done')
foreach ($status in $requiredStatuses) {
    if ($status -notin $export.source.buckets.title) { throw "Export omitted the '$status' status bucket." }
}

$identifiers = @{}
$commentCount = 0
foreach ($ticket in $export.tickets) {
    if ($ticket.identifier -notmatch '^GNOME-[0-9]+$' -or $ticket.identifier -ne $ticket.task.identifier) {
        throw "Ticket $($ticket.id) lost its GNOME identifier."
    }
    if ($identifiers.ContainsKey($ticket.identifier)) { throw "Duplicate identifier: $($ticket.identifier)." }
    $identifiers[$ticket.identifier] = $true
    if ($ticket.status -notin $requiredStatuses) { throw "Unknown status for $($ticket.identifier)." }
    if ($null -eq $ticket.task.priority -or $null -eq $ticket.task.description) {
        throw "Ticket fields missing for $($ticket.identifier)."
    }
    if ($null -eq $ticket.labels -or $null -eq $ticket.assignees -or $null -eq $ticket.comments) {
        throw "Labels, assignees, or comments missing for $($ticket.identifier)."
    }
    foreach ($comment in $ticket.comments) {
        if (-not $comment.id -or $null -eq $comment.body -or -not $comment.created) {
            throw "Comment history is incomplete for $($ticket.identifier)."
        }
        $commentCount++
    }
}
if ($export.source.labels.Count -eq 0) { throw 'Label catalogue is empty.' }
Write-Output ("Passed: {0} tickets, {1} comments, {2} labels." -f $export.ticketCount, $commentCount, $export.source.labels.Count)

