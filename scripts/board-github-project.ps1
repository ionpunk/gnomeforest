param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('List', 'Read', 'SetStatus', 'ReviewNote')]
    [string]$Action,
    [int]$TicketId,
    [int[]]$TicketIds,
    [int]$IssueNumber,
    [ValidateSet('Backlog', 'Ready', 'In Progress', 'Blocked', 'Review', 'Done')]
    [string]$Status,
    [string]$Comment,
    [switch]$All,
    [switch]$AssignOwner,
    [int]$SourceCommentId
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $repoRoot '.development/gnome-130/github-project.json'
if (-not (Test-Path -LiteralPath $configPath)) { throw "Verified GitHub Project config is missing: $configPath" }
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
if ($config.verified -ne $true -or -not $config.projectId -or -not $config.repository -or -not $config.fieldIds.status) {
    throw 'GitHub Project config is not verified. Refusing to use another board backend.'
}
$token = if ($env:GH_TOKEN) { $env:GH_TOKEN } else { $env:GITHUB_TOKEN }
if (-not $token) { throw 'Set GH_TOKEN or GITHUB_TOKEN for this process. No board fallback is allowed.' }
$headers = @{
    Authorization = "Bearer $token"
    Accept = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
}

function Invoke-GitHubRest {
    param([string]$Method, [string]$Path, $Body)
    $request = @{ Method = $Method; Uri = "https://api.github.com/$($Path.TrimStart('/'))"; Headers = $headers }
    if ($null -ne $Body) {
        $request.ContentType = 'application/json'
        $request.Body = $Body | ConvertTo-Json -Depth 20 -Compress
    }
    Invoke-RestMethod @request
}

function Invoke-GitHubGraphQL {
    param([string]$Query, [hashtable]$Variables)
    $response = Invoke-GitHubRest -Method Post -Path 'graphql' -Body @{ query = $Query; variables = $Variables }
    if ($response.errors) { throw ('GitHub GraphQL failed: ' + (($response.errors | ForEach-Object { $_.message }) -join '; ')) }
    return $response.data
}

function Get-ProjectSnapshot {
    $query = @'
query($id:ID!, $cursor:String) {
  node(id:$id) {
    ... on ProjectV2 {
      fields(first:100) {
        nodes {
          ... on ProjectV2FieldCommon { id name }
          ... on ProjectV2SingleSelectField { options { id name description } }
        }
      }
      items(first:100, after:$cursor) {
        nodes {
          id isArchived
          fieldValues(first:100) {
            nodes {
              ... on ProjectV2ItemFieldSingleSelectValue { name optionId field { ... on ProjectV2FieldCommon { id name } } }
              ... on ProjectV2ItemFieldNumberValue { number field { ... on ProjectV2FieldCommon { id name } } }
              ... on ProjectV2ItemFieldTextValue { text field { ... on ProjectV2FieldCommon { id name } } }
            }
          }
          content {
            ... on Issue {
              id number title url state repository { nameWithOwner }
              labels(first:100) { nodes { name } }
              assignees(first:100) { nodes { login } }
            }
          }
        }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
'@
    $items = @()
    $cursor = $null
    $fields = @()
    do {
        $data = Invoke-GitHubGraphQL -Query $query -Variables @{ id = $config.projectId; cursor = $cursor }
        if (-not $data.node) { throw 'Configured GitHub Project could not be read.' }
        $fields = @($data.node.fields.nodes | ForEach-Object { $_ })
        $connection = $data.node.items
        $items += @($connection.nodes | Where-Object { -not $_.isArchived -and $_.content.repository.nameWithOwner -eq $config.repository })
        $cursor = $connection.pageInfo.endCursor
    } while ($connection.pageInfo.hasNextPage)
    return [pscustomobject]@{ Fields = $fields; Items = $items }
}

function Get-FieldValue {
    param($Item, [string]$Name)
    return $Item.fieldValues.nodes | Where-Object { $_.field.name -eq $Name } | Select-Object -First 1
}

function Get-BoardItem {
    param($Snapshot, [int]$Id, [int]$Number)
    if ($Number) {
        $matches = @($Snapshot.Items | Where-Object { $_.content.number -eq $Number })
    } else {
        $matches = @($Snapshot.Items | Where-Object { (Get-FieldValue -Item $_ -Name 'Vikunja ID').text -eq [string]$Id })
    }
    if ($matches.Count -ne 1) { throw "Expected one Project item (ticket=$Id, issue=$Number); found $($matches.Count)." }
    return $matches[0]
}

function Get-BoardComments {
    param([int]$IssueNumber)
    $comments = @()
    $page = 1
    do {
        $batch = Invoke-GitHubRest -Method Get -Path "repos/$($config.repository)/issues/$IssueNumber/comments?per_page=100&page=$page"
        $comments += @($batch | ForEach-Object { $_ })
        $page++
    } while (@($batch).Count -ge 100)
    return $comments
}

function Set-ProjectStatus {
    param($Snapshot, $Item, [string]$Value)
    $field = $Snapshot.Fields | Where-Object { $_.id -eq $config.fieldIds.status -and $_.name -eq 'GNOME Status' } | Select-Object -First 1
    if (-not $field) { throw 'Configured GNOME Status field is missing from the Project.' }
    $option = $field.options | Where-Object { $_.name -eq $Value } | Select-Object -First 1
    if (-not $option) { throw "GNOME Status option '$Value' is missing." }
    $mutation = @'
mutation($projectId:ID!, $itemId:ID!, $fieldId:ID!, $optionId:String!) {
  updateProjectV2ItemFieldValue(input:{projectId:$projectId,itemId:$itemId,fieldId:$fieldId,value:{singleSelectOptionId:$optionId}}) {
    projectV2Item { id }
  }
}
'@
    Invoke-GitHubGraphQL -Query $mutation -Variables @{
        projectId = $config.projectId
        itemId = $Item.id
        fieldId = $config.fieldIds.status
        optionId = $option.id
    } | Out-Null
    $targetState = if ($Value -eq 'Done') { 'closed' } else { 'open' }
    if ($Item.content.state -ne $targetState) {
        $patch = @{ state = $targetState }
        if ($targetState -eq 'closed') { $patch.state_reason = 'completed' }
        Invoke-GitHubRest -Method Patch -Path "repos/$($config.repository)/issues/$($Item.content.number)" -Body $patch | Out-Null
    }
    $fresh = Get-ProjectSnapshot
    $freshItem = Get-BoardItem -Snapshot $fresh -Number $Item.content.number
    if ((Get-FieldValue -Item $freshItem -Name 'GNOME Status').name -ne $Value) { throw "Project status readback failed for $Value." }
}

if ($IssueNumber -and ($TicketId -or $TicketIds)) { throw 'Use either a GitHub issue number or GNOME ticket IDs.' }
switch ($Action) {
    'List' {
        $snapshot = Get-ProjectSnapshot
        $rowsSeen = 0
        $rows = foreach ($item in $snapshot.Items) {
            $rowsSeen++
            $statusValue = Get-FieldValue -Item $item -Name 'GNOME Status'
            $vikunjaId = Get-FieldValue -Item $item -Name 'Vikunja ID'
            if (-not $All -and ($item.content.state -eq 'CLOSED' -or $statusValue.name -eq 'Done')) { continue }
            $priority = Get-FieldValue -Item $item -Name 'GNOME Priority'
            $difficulty = (Get-FieldValue -Item $item -Name 'GNOME Difficulty').number
            $labels = @($item.content.labels.nodes | ForEach-Object { $_.name })
            if (-not $difficulty -and ($labels -match '^Difficulty: ([1-5])$')) {
                $difficulty = ($labels -match '^Difficulty: [1-5]$')[0].Split(' ')[-1]
            }
            $assigned = @($item.content.assignees.nodes | Where-Object { $_.login -eq 'ionpunk' }).Count -gt 0
            $displayTitle = [regex]::Replace([string]$item.content.title, '^\[GNOME-' + [regex]::Escape([string]$vikunjaId.text) + '\]\s*', '')
            [pscustomobject]@{
                Id = [int]$vikunjaId.text
                Number = $item.content.number
                Order = $rowsSeen
                Difficulty = $difficulty
                Status = [string]$statusValue.name
                Priority = if ($priority) { $priority.number } else { 0 }
                Title = $displayTitle
                Labels = $labels
                Assigned = $assigned
            }
        }
        foreach ($row in $rows | Sort-Object @{Expression='Priority';Descending=$true}, Order) {
            $key = if ($row.Id) { "[GNOME-$($row.Id)] " } else { '' }
            $line = "$key#$($row.Number) $($row.Status) | P$($row.Priority) D$($row.Difficulty) | $($row.Title)"
            if ($row.Labels.Count) { $line += ' | ' + ($row.Labels -join ', ') }
            if ($row.Assigned) { $line += ' | Assigned to owner' }
            Write-Output $line
        }
    }
    'Read' {
        $ids = @($TicketIds | Where-Object { $_ -gt 0 })
        if ($TicketId -gt 0) { $ids += $TicketId }
        $ids = @($ids | Select-Object -Unique)
        if (-not $ids -and -not $IssueNumber) { throw 'Provide -IssueNumber, -TicketId or -TicketIds.' }
        $snapshot = Get-ProjectSnapshot
        $selected = if ($IssueNumber) { Get-BoardItem -Snapshot $snapshot -Number $IssueNumber } else {
            foreach ($id in $ids) { Get-BoardItem -Snapshot $snapshot -Id $id }
        }
        foreach ($item in $selected) {
            $issue = $item.content
            $statusValue = Get-FieldValue -Item $item -Name 'GNOME Status'
            Write-Output "#$($issue.number) $($statusValue.name) | $($issue.title)"
            $issuePath = "repos/$($config.repository)/issues/$($issue.number)"
            Write-Output (Invoke-GitHubRest -Method Get -Path $issuePath).body
            for ($page = 1; ; $page++) {
                $blockers = @(Invoke-GitHubRest -Method Get -Path "$issuePath/dependencies/blocked_by?per_page=100&page=$page" | ForEach-Object { $_ })
                foreach ($blocker in $blockers) {
                    Write-Output "Blocked by $($blocker.html_url) ($($blocker.state)): $($blocker.title)"
                    if ($blocker.labels.name -contains 'owner-question' -and $blocker.repository_url -eq "https://api.github.com/repos/$($config.repository)") {
                        $reply = Get-BoardComments -IssueNumber $blocker.number | Where-Object { $_.user.type -ne 'Bot' -and $_.body -notmatch '^\s*<!--\s*(gnome-agent|gnome-ticket-usage|VIKUNJA-COMMENT)' } | Select-Object -Last 1
                        if ($reply.user.login -eq 'ionpunk') { Write-Output "Owner decision $($reply.html_url): $($reply.body)" }
                    }
                }
                if ($blockers.Count -lt 100) { break }
            }
            $boardComments = @(Get-BoardComments -IssueNumber $issue.number)
            foreach ($boardComment in $boardComments) {
                Write-Output "[Comment $($boardComment.id) by $($boardComment.user.login) at $($boardComment.created_at)]"
                Write-Output $boardComment.body
            }
        }
    }
    'SetStatus' {
        if ((-not $IssueNumber -and $TicketId -le 0) -or -not $Status) { throw 'Provide a ticket or issue number and -Status.' }
        $snapshot = Get-ProjectSnapshot
        $item = Get-BoardItem -Snapshot $snapshot -Id $TicketId -Number $IssueNumber
        Set-ProjectStatus -Snapshot $snapshot -Item $item -Value $Status
        Write-Output "Moved #$($item.content.number) $($item.content.title) to $Status."
    }
    'ReviewNote' {
        if ((-not $IssueNumber -and $TicketId -le 0) -or [string]::IsNullOrWhiteSpace($Comment)) { throw 'Provide a ticket or issue number and -Comment.' }
        $snapshot = Get-ProjectSnapshot
        $item = Get-BoardItem -Snapshot $snapshot -Id $TicketId -Number $IssueNumber
        $body = $Comment
        if ($SourceCommentId -gt 0) { $body += "`n`n[Steering handled: $SourceCommentId]" }
        $created = Invoke-GitHubRest -Method Post -Path "repos/$($config.repository)/issues/$($item.content.number)/comments" -Body @{ body = $body }
        if ($AssignOwner -and @($item.content.assignees.nodes | Where-Object { $_.login -eq 'ionpunk' }).Count -eq 0) {
            Invoke-GitHubRest -Method Post -Path "repos/$($config.repository)/issues/$($item.content.number)/assignees" -Body @{ assignees = @('ionpunk') } | Out-Null
        }
        Write-Output (ConvertTo-Json -InputObject @{ ticketId = $TicketId; commentId = $created.id; body = $created.body } -Compress)
    }
}
