#requires -Version 7.0
param(
    [Parameter(Mandatory)][ValidateSet('Prepare', 'Finalize')][string]$Action,
    [Parameter(Mandatory)][ValidatePattern('^(?:GNOME|GH)-[1-9]\d*$')][string]$TicketId,
    [ValidateRange(1, 100)][int]$Requested = 1,
    [ValidateRange(1, 5)][int]$Priority = 3,
    [ValidateRange(1, 5)][int]$Difficulty,
    [string]$WorkerModel,
    [string[]]$Tag = @(),
    [ValidatePattern('^\d{8}T\d{6}Z$')][string]$RunId,
    [switch]$Resume,
    [switch]$RecordUsage
)

$ErrorActionPreference = 'Stop'
$TicketId = $TicketId.ToUpperInvariant()
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$ticketDir = Join-Path $root ".development/$($TicketId.ToLowerInvariant())"
$closeoutPath = Join-Path $ticketDir 'closeout.json'
$runDir = Join-Path $root '.development/development-runs'
$branch = "ticket/$TicketId"
$worktree = Join-Path $root ".development/worktrees/$TicketId"

function Write-JsonFile($Path, $Value) {
    $temporary = "$Path.$([guid]::NewGuid()).tmp"
    $Value | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $temporary -Encoding utf8
    [IO.File]::Move($temporary, $Path, $true)
}

# A run can finish two workers at once. Serialize the local read/modify/write.
New-Item -ItemType Directory -Path $runDir -Force | Out-Null
$lock = [Threading.Mutex]::new($false, 'GnomeWorldTicketWorkflow')
try {
    try { $locked = $lock.WaitOne([TimeSpan]::FromMinutes(2)) }
    catch [Threading.AbandonedMutexException] { $locked = $true }
    if (-not $locked) { throw 'Another ticket operation is still running. Retry this command.' }

    $previous = @(
        foreach ($file in Get-ChildItem -LiteralPath $runDir -Filter '*.json' -File) {
            if ($file.BaseName -notmatch '^\d{8}T\d{6}Z$') { continue }
            $data = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
            foreach ($entry in $data.dispatched) {
                if ($entry.ticketId -eq $TicketId) {
                    [pscustomobject]@{ path = $file.FullName; ledger = $data; item = $entry }
                }
            }
        }
    )
    if ($Action -eq 'Finalize') {
        $handoff = Get-Content -LiteralPath $closeoutPath -Raw | ConvertFrom-Json -AsHashtable
        if ($handoff.ticketId -ne $TicketId -or -not $handoff.result -or -not $handoff.pullRequest -or -not $handoff.mergedCommit -or -not $handoff.checks.Count) {
            throw 'Closeout needs a matching ticket, result, PR, merged commit, and acceptance checks.'
        }
        if (-not $previous.Count) { throw "No dispatch ledger for $TicketId." }
        foreach ($record in $previous) {
            if ($record.item.status -eq 'closed') { continue }
            $record.item.status = 'closed'
            Write-JsonFile $record.path $record.ledger
        }
    } else {
        if (-not $Difficulty) { throw 'Prepare requires -Difficulty.' }
        $route = @('', 'GPT-6 Luna Medium', 'GPT-6 Luna Medium', 'GPT-6 Luna High', 'GPT-6 Luna Extra High', 'GPT-6.2 Sol')[$Difficulty]
        if ($WorkerModel -and $WorkerModel -cne $route) { throw "Difficulty $Difficulty routes to $route." }
        if ($Difficulty -eq 5 -and 'sol' -notin $Tag) { throw 'Difficulty 5 requires the sol tag.' }
        if (-not $RunId) { $RunId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') }
        $ledgerPath = Join-Path $runDir "$RunId.json"
        $existing = $previous | Where-Object path -eq $ledgerPath
        if ($previous.item.status -contains 'closed') { throw "$TicketId already finalized. Check the board and PR." }
        if ($previous.Count -and -not $existing -and -not $Resume) { throw "Prior dispatch found. Confirm worker and PR state before using -Resume." }
        if (Test-Path -LiteralPath $ledgerPath) {
            $ledger = Get-Content -LiteralPath $ledgerPath -Raw | ConvertFrom-Json -AsHashtable
            if ($ledger.requested -ne $Requested) { throw 'RunId has a different requested ticket count.' }
        } else {
            $ledger = [ordered]@{ runId = $RunId; requested = $Requested; createdAt = [DateTime]::UtcNow.ToString('o'); dispatched = @() }
        }
        if (-not $existing -and $ledger.dispatched.Count -ge $Requested) { throw "Run $RunId reached its ticket limit." }

        if (Test-Path -LiteralPath $worktree) {
            if (-not $Resume -and -not $existing) { throw 'Existing worktree. Verify ownership and use -Resume.' }
            $top = & git -C $worktree rev-parse --show-toplevel
            $actualBranch = & git -C $worktree branch --show-current
            $common = & git -C $worktree rev-parse --path-format=absolute --git-common-dir
            $expectedCommon = & git -C $root rev-parse --path-format=absolute --git-common-dir
            if (-not $top -or (Resolve-Path $top).Path -ne (Resolve-Path $worktree).Path -or $common -ne $expectedCommon -or $actualBranch -cne $branch) {
                throw "Existing directory is not the expected ticket worktree: $worktree"
            }
        } else {
            if ($existing -and -not $Resume) { throw 'Recorded worktree is missing. Inspect the PR and branch before using -Resume.' }
            & git -C $root fetch origin
            if ($LASTEXITCODE -ne 0) { throw 'Could not fetch origin.' }
            & git -C $root show-ref --verify --quiet "refs/heads/$branch"
            if ($LASTEXITCODE -eq 0) {
                if (-not $Resume) { throw 'Local ticket branch exists. Inspect the PR and use -Resume.' }
                & git -C $root worktree add $worktree $branch
            } else {
                & git -C $root show-ref --verify --quiet "refs/remotes/origin/$branch"
                if ($LASTEXITCODE -eq 0) {
                    if (-not $Resume) { throw 'Remote ticket branch exists. Inspect the PR and use -Resume.' }
                    & git -C $root worktree add -b $branch $worktree "origin/$branch"
                } elseif ($existing -or $previous.Count) {
                    throw 'Recorded ticket has no remaining branch. Check the merge or recover the existing work.'
                } else {
                    & git -C $root worktree add -b $branch $worktree origin/main
                }
            }
            if ($LASTEXITCODE -ne 0) { throw 'Could not prepare ticket worktree.' }
        }
        New-Item -ItemType Directory -Path $ticketDir -Force | Out-Null
        if (-not (Test-Path -LiteralPath $closeoutPath)) {
            Write-JsonFile $closeoutPath ([ordered]@{
                ticketId = $TicketId; result = ''; pullRequest = ''; mergedCommit = ''; checks = @(); evidenceGaps = @()
                godotSkill = [ordered]@{ invokedOrRead = 'not-applicable'; workflow = ''; references = @() }
                usage = [ordered]@{ segments = @() }
            })
        }
        if (-not $existing) {
            $ledger.dispatched += [ordered]@{ ticketId = $TicketId; priority = $Priority; difficulty = $Difficulty; workerModel = $route; branch = $branch; worktree = $worktree; status = 'dispatched'; blocker = $null }
            Write-JsonFile $ledgerPath $ledger
        }
        Write-Output "Prepared $TicketId | $route | $worktree | run $RunId"
    }
} finally {
    if ($locked) { $lock.ReleaseMutex() }
    $lock.Dispose()
}
if ($Action -eq 'Finalize') {
    if ($RecordUsage) { & (Join-Path $PSScriptRoot 'record-ticket-usage.ps1') -TicketId $TicketId }
    Write-Output "Finalized $TicketId."
}
