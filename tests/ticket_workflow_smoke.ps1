#requires -Version 7.0
# Exercise real Git worktree recovery with a disposable local origin.
$ErrorActionPreference = 'Stop'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ("gnome-dispatch-" + [guid]::NewGuid().ToString('N'))
$remote = Join-Path $fixture 'remote'
$repo = Join-Path $fixture 'project'
New-Item -ItemType Directory -Path $fixture | Out-Null
function git_ok {
    & git @args
    if ($LASTEXITCODE) { throw "git failed ($LASTEXITCODE): $args" }
}
git_ok init -q -b main $remote
git_ok -C $remote -c user.name=Smoke -c user.email=smoke@localhost commit -q --allow-empty -m initial
git_ok clone -q $remote $repo
New-Item -ItemType Directory -Path "$repo/scripts", "$repo/.development/gnome-123" | Out-Null
$script = Join-Path $repo 'scripts/ticket-workflow.ps1'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../scripts/ticket-workflow.ps1') -Destination $script
$first = @{ Action='Prepare'; TicketId='GNOME-123'; Difficulty=2; RunId='20000101T000001Z' }
& $script @first
$closeout = "$repo/.development/gnome-123/closeout.json"
$data = Get-Content $closeout -Raw | ConvertFrom-Json -AsHashtable
$data.result = 'sentinel'
$data | ConvertTo-Json -Depth 8 | Set-Content $closeout
& $script @first
$second = $first.Clone()
$second.RunId = '20000101T000002Z'
$refused = $false
try { & $script @second } catch { $refused = $_.Exception.Message -like 'Prior dispatch found*' }
if (-not $refused) { throw 'Second invocation could take an existing ticket without recovery.' }
& $script @second -Resume
$data = Get-Content $closeout -Raw | ConvertFrom-Json -AsHashtable
if ($data.result -ne 'sentinel') { throw 'Preparation lost evidence.' }
$data.pullRequest = 'fixture PR'
$data.mergedCommit = 'fixture merge'
$data.checks = @('fixture check passed')
$data | ConvertTo-Json -Depth 8 | Set-Content $closeout
& $script -Action Finalize -TicketId GNOME-123
& $script -Action Finalize -TicketId GNOME-123
foreach ($file in Get-ChildItem "$repo/.development/development-runs/*.json") {
    $ledger = Get-Content $file -Raw | ConvertFrom-Json
    if ($ledger.dispatched.Count -ne 1 -or $ledger.dispatched[0].status -ne 'closed') { throw 'Incorrect dispatch count or closeout.' }
}
& $script -Action Prepare -TicketId GH-123 -Difficulty 1 -RunId '20000101T000003Z'
if (-not (Test-Path "$repo/.development/gh-123/closeout.json")) { throw 'Native issue collided with a legacy ticket.' }
Write-Output "Ticket workflow smoke passed. Fixture: $fixture"
