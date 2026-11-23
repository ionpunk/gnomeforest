param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('List', 'Read', 'SetStatus', 'ReviewNote')]
    [string]$Action,
    [int]$TicketId,
    [int[]]$TicketIds,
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
          id
          fieldValues(first:100) {
            nodes {
              ... on ProjectV2ItemFieldSingleSelectValue { name optionId field { ... on ProjectV2FieldCommon { id name } } }
              ... on ProjectV2ItemFieldNumberValue { number field { ... on ProjectV2FieldCommon { id name } } }
              ... on ProjectV2ItemFieldTextValue { text field { ... on ProjectV2FieldCommon { id name } } }
            }
          }
          content {
            ... on Issue {
              id number title body url state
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
        $items += @($connection.nodes | Where-Object { $_.content } | ForEach-Object { $_ })
        $cursor = $connection.pageInfo.endCursor
    } while ($connection.pageInfo.hasNextPage)
    return [pscustomobject]@{ Fields = $fields; Items = $items }
}

function Get-FieldValue {
    param($Item, [string]$Name)
    return $Item.fieldValues.nodes | Where-Object { $_.field.name -eq $Name } | Select-Object -First 1
}

function Get-BoardItem {
    param($Snapshot, [int]$Id)
    $matches = @($Snapshot.Items | Where-Object { (Get-FieldValue -Item $_ -Name 'Vikunja ID').text -eq [string]$Id })
    if ($matches.Count -ne 1) { throw "Expected one Project item for Vikunja ticket $Id; found $($matches.Count)." }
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
    $freshItem = Get-BoardItem -Snapshot $fresh -Id ([int](Get-FieldValue -Item $Item -Name 'Vikunja ID').text)
    if ((Get-FieldValue -Item $freshItem -Name 'GNOME Status').name -ne $Value) { throw "Project status readback failed for $Value." }
}

switch ($Action) {
    'List' {
        $snapshot = Get-ProjectSnapshot
        $rows = foreach ($item in $snapshot.Items) {
            $statusValue = Get-FieldValue -Item $item -Name 'GNOME Status'
            $vikunjaId = Get-FieldValue -Item $item -Name 'Vikunja ID'
            if (-not $vikunjaId.text -or (-not $All -and $statusValue.name -in @('Backlog', 'Done'))) { continue }
            $priority = Get-FieldValue -Item $item -Name 'GNOME Priority'
            $labels = @($item.content.labels.nodes | ForEach-Object { $_.name })
            $assigned = @($item.content.assignees.nodes | Where-Object { $_.login -eq 'ionpunk' }).Count -gt 0
            $displayTitle = [regex]::Replace([string]$item.content.title, '^\[GNOME-' + [regex]::Escape([string]$vikunjaId.text) + '\]\s*', '')
            [pscustomobject]@{
                Id = [int]$vikunjaId.text
                Status = [string]$statusValue.name
                Priority = if ($priority) { $priority.number } else { 0 }
                Title = $displayTitle
                Labels = $labels
                Assigned = $assigned
            }
        }
        foreach ($row in $rows | Sort-Object @{Expression='Priority';Descending=$true}, Id) {
            $line = "[GNOME-$($row.Id)] $($row.Status) | P$($row.Priority) | $($row.Title)"
            if ($row.Labels.Count) { $line += ' | ' + ($row.Labels -join ', ') }
            if ($row.Assigned) { $line += ' | Assigned to owner' }
            Write-Output $line
        }
    }
    'Read' {
        $ids = @($TicketIds | Where-Object { $_ -gt 0 })
        if ($TicketId -gt 0) { $ids += $TicketId }
        $ids = @($ids | Select-Object -Unique)
        if (-not $ids) { throw 'Provide -TicketId or -TicketIds.' }
        $snapshot = Get-ProjectSnapshot
        foreach ($id in $ids) {
            $item = Get-BoardItem -Snapshot $snapshot -Id $id
            $issue = $item.content
            $statusValue = Get-FieldValue -Item $item -Name 'GNOME Status'
            $displayTitle = [regex]::Replace([string]$issue.title, '^\[GNOME-' + [regex]::Escape([string]$id) + '\]\s*', '')
            Write-Output "[GNOME-$id] $($statusValue.name) | #$($issue.number) $displayTitle"
            Write-Output $issue.body
            $boardComments = @(Get-BoardComments -IssueNumber $issue.number)
            foreach ($boardComment in $boardComments) {
                Write-Output "[Comment $($boardComment.id) by $($boardComment.user.login) at $($boardComment.created_at)]"
                Write-Output $boardComment.body
            }
        }
    }
    'SetStatus' {
        if ($TicketId -le 0 -or [string]::IsNullOrWhiteSpace($Status)) { throw 'Provide -TicketId and -Status.' }
        $snapshot = Get-ProjectSnapshot
        $item = Get-BoardItem -Snapshot $snapshot -Id $TicketId
        Set-ProjectStatus -Snapshot $snapshot -Item $item -Value $Status
        Write-Output "Moved [GNOME-$TicketId] $($item.content.title) to $Status."
    }
    'ReviewNote' {
        if ($TicketId -le 0 -or [string]::IsNullOrWhiteSpace($Comment)) { throw 'Provide -TicketId and -Comment.' }
        $snapshot = Get-ProjectSnapshot
        $item = Get-BoardItem -Snapshot $snapshot -Id $TicketId
        $body = $Comment
        if ($SourceCommentId -gt 0) { $body += "`n`n[Steering handled: $SourceCommentId]" }
        $created = Invoke-GitHubRest -Method Post -Path "repos/$($config.repository)/issues/$($item.content.number)/comments" -Body @{ body = $body }
        if ($AssignOwner -and @($item.content.assignees.nodes | Where-Object { $_.login -eq 'ionpunk' }).Count -eq 0) {
            Invoke-GitHubRest -Method Post -Path "repos/$($config.repository)/issues/$($item.content.number)/assignees" -Body @{ assignees = @('ionpunk') } | Out-Null
        }
        Write-Output (ConvertTo-Json -InputObject @{ ticketId = $TicketId; commentId = $created.id; body = $created.body } -Compress)
    }
}
