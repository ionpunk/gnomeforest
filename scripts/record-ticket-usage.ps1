param(
    [Parameter(Mandatory)][ValidatePattern('^(?:GNOME|GH)-[1-9]\d*$')][string]$TicketId
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$ticketDir = Join-Path $root ".development/$($TicketId.ToLowerInvariant())"
$closeoutPath = Join-Path $ticketDir 'closeout.json'
$usagePath = Join-Path $ticketDir 'token-usage.json'
$configPath = Join-Path $root '.development/gnome-130/github-project.json'
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
if ($config.verified -ne $true -or -not $config.repository -or -not $config.projectId) { throw 'Verified GitHub Project config is missing or invalid.' }
$repository = $config.repository
$projectId = $config.projectId
$tagStart = '<!-- GNOME-WORLD:TOKEN-USAGE:v1'

if (-not (Test-Path -LiteralPath $closeoutPath)) { throw "Missing closeout file: $closeoutPath" }
$closeout = Get-Content -LiteralPath $closeoutPath -Raw | ConvertFrom-Json -AsHashtable
if ($closeout.ticketId -ne $TicketId) { throw 'Closeout ticketId does not match the requested ticket.' }
$segments = @($closeout.usage.segments)
if (-not $segments.Count -and $closeout.usage.transcript) {
    $segments = @([ordered]@{
        provider = $closeout.usage.provider
        agent = $closeout.usage.agent
        model = $closeout.usage.model
        transcript = $closeout.usage.transcript
        turnIds = $closeout.usage.turnIds
        unavailableReason = $closeout.usage.unavailableReason
    })
}

$requests = @{}
$modelsByTurn = @{}
$totals = @{}
$gaps = @()
$sources = @()
if (-not $segments.Count) { $gaps += 'No transcript segments were recorded in closeout.json.' }
foreach ($segment in $segments) {
    $agent = if ($segment.agent) { [string]$segment.agent } else { [string]$segment.provider }
    $model = [string]$segment.model
    $provider = [string]$segment.provider
    $turnIds = @($segment.turnIds | Where-Object { $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
    $sources += [ordered]@{ agent = $agent; model = $model; provider = $provider; transcript = $segment.transcript; turnIds = $turnIds }
    if (-not $agent) { $agent = 'Unknown agent' }
    if ($provider -notin @('codex', 'opencode')) {
        $reason = if ($segment.unavailableReason) { [string]$segment.unavailableReason } else { 'Transcript format is not supported by the token reader.' }
        $gaps += "$agent ($model): $reason"
        continue
    }
    if (-not $segment.transcript -or -not $turnIds.Count) {
        $reason = if ($segment.unavailableReason) { [string]$segment.unavailableReason } else { 'Transcript path or exact usage turn IDs are missing.' }
        $gaps += "$agent ($model): $reason"
        continue
    }
    $transcript = [string]$segment.transcript
    if (-not [IO.Path]::IsPathRooted($transcript)) { $transcript = Join-Path $root $transcript }
    if (-not (Test-Path -LiteralPath $transcript)) {
        $gaps += "$agent ($model): transcript file is unavailable."
        continue
    }

    $segmentRequests = 0
    if ($provider -eq 'opencode') {
        $transcriptFiles = if (Test-Path -LiteralPath $transcript -PathType Container) {
            @(Get-ChildItem -LiteralPath $transcript -File -Filter '*.json' -Recurse | ForEach-Object FullName)
        } else { @($transcript) }
        foreach ($file in $transcriptFiles) {
            try { $decoded = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable -ErrorAction Stop }
            catch { $gaps += "$agent ($model): could not parse OpenCode message file $([IO.Path]::GetFileName($file))."; continue }
            $messages = if ($decoded -is [array]) { $decoded } elseif ($decoded.messages) { @($decoded.messages) } elseif ($decoded.data -is [array]) { $decoded.data } else { @($decoded) }
            foreach ($message in $messages) {
                $info = if ($message.info) { $message.info } else { $message }
                if ($info.role -ne 'assistant' -or [string]$info.id -notin $turnIds) { continue }
                if (-not $info.id -or -not $info.tokens -or $null -eq $info.tokens.input -or $null -eq $info.tokens.output) {
                    $gaps += "$agent ($model): an OpenCode assistant message lacks an ID or token totals."
                    continue
                }
                $responseId = [string]$info.id
                if ($requests.ContainsKey($responseId)) { continue }
                $recordAgent = if ($info.agent) { [string]$info.agent } else { $agent }
                $recordModel = if ($info.modelID) { [string]$info.modelID } else { $model }
                if (-not $recordModel) { $recordModel = 'Unknown model' }
                $key = "$recordAgent|$recordModel"
                if (-not $totals.ContainsKey($key)) {
                    $totals[$key] = [ordered]@{ agent = $recordAgent; model = $recordModel; inputTokens = [long]0; outputTokens = [long]0; requests = 0 }
                }
                $cacheRead = if ($info.tokens.cache.read) { [long]$info.tokens.cache.read } else { [long]0 }
                $cacheWrite = if ($info.tokens.cache.write) { [long]$info.tokens.cache.write } else { [long]0 }
                $totals[$key].inputTokens += [long]$info.tokens.input + $cacheRead + $cacheWrite
                $totals[$key].outputTokens += [long]$info.tokens.output
                $totals[$key].requests++
                $requests[$responseId] = $true
                $segmentRequests++
            }
        }
        if (-not $segmentRequests) { $gaps += "$agent ($model): no OpenCode assistant messages matched the selected IDs." }
        continue
    }
    if (-not (Test-Path -LiteralPath $transcript -PathType Leaf)) {
        $gaps += "$agent ($model): Codex transcript must be a JSONL file."
        continue
    }
    foreach ($line in Get-Content -LiteralPath $transcript) {
        try { $record = ConvertFrom-Json -InputObject $line -AsHashtable -ErrorAction Stop }
        catch { continue }
        $event = $record.payload
        if ($record.type -eq 'turn_context' -and $event.turn_id) { $modelsByTurn[[string]$event.turn_id] = [string]$event.model; continue }
        if ($record.type -eq 'event_msg' -and $event.type -eq 'thread_settings_applied') { continue }
        if ($record.type -ne 'token_usage_record' -or [string]$event.turn_id -notin $turnIds) { continue }
        if (-not $event.response_id) { $gaps += "$agent ($model): a token record has no request ID."; continue }
        $responseId = [string]$event.response_id
        if ($requests.ContainsKey($responseId)) { continue }
        $usage = $event.usage
        if ($null -eq $usage.input_tokens -or $null -eq $usage.output_tokens -or $usage.input_tokens -lt 0 -or $usage.output_tokens -lt 0) {
            $gaps += "$agent ($model): a request is missing input or output token totals."
            continue
        }
        $recordModel = if ($modelsByTurn[[string]$event.turn_id]) { [string]$modelsByTurn[[string]$event.turn_id] } else { $model }
        if (-not $recordModel) { $recordModel = 'Unknown model' }
        $key = "$agent|$recordModel"
        if (-not $totals.ContainsKey($key)) {
            $totals[$key] = [ordered]@{ agent = $agent; model = $recordModel; inputTokens = [long]0; outputTokens = [long]0; requests = 0 }
        }
        $totals[$key].inputTokens += [long]$usage.input_tokens
        $totals[$key].outputTokens += [long]$usage.output_tokens
        $totals[$key].requests++
        $requests[$responseId] = $true
        $segmentRequests++
    }
    if (-not $segmentRequests) { $gaps += "$agent ($model): no token records matched the selected turns." }
}

$rows = @($totals.Values | Sort-Object agent, model)
$record = [ordered]@{
    schemaVersion = 1
    ticketId = $TicketId
    updatedAt = [DateTime]::UtcNow.ToString('o')
    complete = ($gaps.Count -eq 0)
    totals = $rows
    evidenceGaps = @($gaps | Select-Object -Unique)
    requestIds = @($requests.Keys | Sort-Object)
    sources = $sources
}
New-Item -ItemType Directory -Force -Path $ticketDir | Out-Null
$record | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $usagePath -Encoding utf8

if (-not $env:GH_TOKEN -and -not $env:GITHUB_TOKEN) { throw 'Set GH_TOKEN or GITHUB_TOKEN for this process to publish token usage.' }
$headers = @{ Accept = 'application/vnd.github+json'; 'X-GitHub-Api-Version' = '2022-11-28' }
$token = if ($env:GH_TOKEN) { $env:GH_TOKEN } else { $env:GITHUB_TOKEN }
$headers.Authorization = "Bearer $token"
function Invoke-GitHub {
    param([string]$Method, [string]$Path, $Body)
    $params = @{ Method = $Method; Uri = "https://api.github.com/$($Path.TrimStart('/'))"; Headers = $headers }
    if ($null -ne $Body) { $params.ContentType = 'application/json'; $params.Body = $Body | ConvertTo-Json -Depth 12 -Compress }
    Invoke-RestMethod @params
}
function Invoke-GraphQL {
    param([string]$Query, [hashtable]$Variables)
    $response = Invoke-GitHub -Method Post -Path 'graphql' -Body @{ query = $Query; variables = $Variables }
    if ($response.errors) { throw ('GitHub GraphQL failed: ' + (($response.errors | ForEach-Object { $_.message }) -join '; ')) }
    $response.data
}

$query = @'
query($id:ID!, $cursor:String) {
  node(id:$id) { ... on ProjectV2 { items(first:100,after:$cursor) {
    nodes { content { ... on Issue { number } } fieldValues(first:100) { nodes {
      ... on ProjectV2ItemFieldTextValue { text field { ... on ProjectV2FieldCommon { name } } }
    } } }
    pageInfo { hasNextPage endCursor }
  } } }
}
'@
$cursor = $null
$issueNumber = $null
do {
    $data = Invoke-GraphQL -Query $query -Variables @{ id = $projectId; cursor = $cursor }
    if (-not $data.node) { throw 'Configured GitHub Project was not found.' }
    foreach ($item in $data.node.items.nodes) {
        $mappedId = $item.fieldValues.nodes | Where-Object { $_.field.name -eq 'Vikunja ID' } | Select-Object -First 1
        if ($TicketId -eq "GH-$($item.content.number)" -or ($mappedId.text -and $TicketId -eq "GNOME-$($mappedId.text)")) {
            $issueNumber = $item.content.number
            break
        }
    }
    $page = $data.node.items.pageInfo
    $cursor = $page.endCursor
} while (-not $issueNumber -and $page.hasNextPage)
if (-not $issueNumber) { throw "Could not map $TicketId to a GitHub issue through the verified Project." }

$commentLines = @('**Agent token usage**', '', '| Agent | Model | Input tokens | Output tokens | Requests |', '| --- | --- | ---: | ---: | ---: |')
foreach ($row in $rows) { $commentLines += "| $($row.agent) | $($row.model) | $($row.inputTokens) | $($row.outputTokens) | $($row.requests) |" }
if (-not $rows.Count) { $commentLines += '| unavailable | unavailable | unavailable | unavailable | 0 |' }
$commentLines += ''
$commentLines += if ($record.complete) { 'Usage capture: complete.' } else { 'Usage capture: partial.' }
foreach ($gap in $record.evidenceGaps) { $commentLines += "- Evidence gap: $gap" }
$machine = $record | Select-Object ticketId, schemaVersion, complete, totals, evidenceGaps
$machineJson = ConvertTo-Json -InputObject $machine -Depth 12 -Compress
$comment = "$tagStart`n$machineJson`n-->`n" + ($commentLines -join "`n")
$existingComment = $null
$pageNumber = 1
do {
    $comments = @(Invoke-GitHub -Method Get -Path "repos/$repository/issues/$issueNumber/comments?per_page=100&page=$pageNumber" -Body $null)
    $existingComment = $comments | Where-Object { $_.body.Contains($tagStart) } | Select-Object -First 1
    $pageNumber++
} while (-not $existingComment -and $comments.Count -eq 100)
if ($existingComment) {
    Invoke-GitHub -Method Patch -Path "repos/$repository/issues/comments/$($existingComment.id)" -Body @{ body = $comment } | Out-Null
} else {
    Invoke-GitHub -Method Post -Path "repos/$repository/issues/$issueNumber/comments" -Body @{ body = $comment } | Out-Null
}
Write-Output "Recorded $($rows.Count) agent/model token total(s) for $TicketId in $usagePath; capture $(if ($record.complete) { 'complete' } else { 'partial' })."
