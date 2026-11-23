param(
    [ValidateSet('Export', 'Apply', 'Verify')]
    [string]$Action = 'Export',
    [string]$Repository = 'ionpunk/gnomeworld',
    [string]$ProjectTitle = 'Gnome World',
    [string]$ExportPath,
    [string]$RuntimePath
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$stateRoot = Join-Path $repoRoot '.development/gnome-130'
if (-not $ExportPath) { $ExportPath = Join-Path $stateRoot 'vikunja-export.json' }
New-Item -ItemType Directory -Force -Path $stateRoot | Out-Null

function Find-VikunjaRuntime {
    if ($RuntimePath) {
        if (-not (Test-Path -LiteralPath (Join-Path $RuntimePath 'board-url.txt'))) {
            throw "Vikunja runtime path is incomplete: $RuntimePath"
        }
        return $RuntimePath
    }
    $cursor = Get-Item -LiteralPath $repoRoot
    while ($cursor) {
        $candidate = Join-Path $cursor.FullName '.development/vikunja'
        if (Test-Path -LiteralPath (Join-Path $candidate 'board-url.txt')) { return $candidate }
        $cursor = $cursor.Parent
    }
    throw 'Could not find .development/vikunja/board-url.txt. Supply -RuntimePath.'
}

function Get-VikunjaExport {
    $runtime = Find-VikunjaRuntime
    $boardUri = [Uri]((Get-Content -LiteralPath (Join-Path $runtime 'board-url.txt') -Raw).Trim())
    $api = $boardUri.GetLeftPart([UriPartial]::Authority) + '/api/v1'
    $credentials = Get-Content -LiteralPath (Join-Path $runtime 'owner-credentials.json') -Raw | ConvertFrom-Json
    $login = Invoke-RestMethod -Method Post -Uri ($api + '/login') -ContentType 'application/json' -Body (@{
        username = $credentials.username
        password = $credentials.password
    } | ConvertTo-Json)
    $headers = @{ Authorization = 'Bearer ' + $login.token }
    $owner = Invoke-RestMethod -Uri ($api + '/user') -Headers $headers
    $projects = Invoke-RestMethod -Uri ($api + '/projects') -Headers $headers
    $project = $projects | Where-Object { $_.title -eq 'Gnome World' } | Select-Object -First 1
    if (-not $project) { throw 'Could not find the Gnome World Vikunja project.' }
    $views = Invoke-RestMethod -Uri ($api + '/projects/' + $project.id + '/views') -Headers $headers
    $view = $views | Where-Object { $_.title -eq 'Board' } | Select-Object -First 1
    if (-not $view) { throw 'Could not find the Gnome World Board view.' }
    $buckets = Invoke-RestMethod -Uri ($api + '/projects/' + $project.id + '/views/' + $view.id + '/buckets') -Headers $headers
    $bucketRows = @()
    foreach ($bucket in $buckets) { if ($bucket) { $bucketRows += $bucket } }
    $statusById = @{}
    $page = 1
    do {
        $groups = Invoke-RestMethod -Uri ($api + '/projects/' + $project.id + '/views/' + $view.id + '/tasks?per_page=50&page=' + $page) -Headers $headers
        $hasMore = $false
        foreach ($group in $groups) {
            foreach ($card in $group.tasks) { if ($card) { $statusById[[string]$card.id] = [string]$group.title } }
            if (@($group.tasks | Where-Object { $_ }).Count -ge 50) { $hasMore = $true }
        }
        $page++
    } while ($hasMore)

    $tickets = @()
    foreach ($id in @($statusById.Keys | Sort-Object { [int]$_ })) {
        $task = Invoke-RestMethod -Uri ($api + '/tasks/' + $id) -Headers $headers
        $labels = Invoke-RestMethod -Uri ($api + '/tasks/' + $id + '/labels') -Headers $headers
        $assignees = Invoke-RestMethod -Uri ($api + '/tasks/' + $id + '/assignees') -Headers $headers
        $comments = @()
        $commentPage = 1
        do {
            $commentRows = Invoke-RestMethod -Uri ($api + '/tasks/' + $id + '/comments?per_page=50&page=' + $commentPage) -Headers $headers
            foreach ($comment in $commentRows) {
                $comments += [ordered]@{
                    id = $comment.id
                    body = $comment.comment
                    created = $comment.created
                    author = [ordered]@{ username = $comment.author.username; name = $comment.author.name }
                }
            }
            $commentPage++
        } while (@($commentRows | Where-Object { $_ }).Count -ge 50)
        $cleanAssignees = @()
        foreach ($assignee in $assignees) {
            if ($assignee) { $cleanAssignees += [ordered]@{ username = $assignee.username; name = $assignee.name } }
        }
        $tickets += [ordered]@{
            id = [int]$id
            identifier = $task.identifier
            status = $statusById[[string]$id]
            task = $task
            labels = @($labels | Where-Object { $_ } | ForEach-Object { $_ })
            assignees = $cleanAssignees
            comments = $comments
            relations = $task.related_tasks
        }
    }
    $allLabels = Invoke-RestMethod -Uri ($api + '/labels') -Headers $headers
    return [ordered]@{
        schemaVersion = 1
        exportedAt = [DateTimeOffset]::UtcNow.ToString('o')
        source = [ordered]@{ service = 'Vikunja'; projectId = $project.id; owner = $owner.username; buckets = $bucketRows; labels = @($allLabels) }
        ticketCount = $tickets.Count
        tickets = $tickets
    }
}

function Get-GitHubToken {
    $token = if ($env:GH_TOKEN) { $env:GH_TOKEN } else { $env:GITHUB_TOKEN }
    if (-not $token) { throw 'Set GH_TOKEN or GITHUB_TOKEN for this process. The value is never saved.' }
    return $token
}

function Invoke-GitHubRest {
    param([string]$Method, [string]$Path, $Body)
    $headers = @{
        Authorization = 'Bearer ' + (Get-GitHubToken)
        Accept = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
    }
    $params = @{ Method = $Method; Uri = 'https://api.github.com/' + $Path.TrimStart('/'); Headers = $headers }
    if ($null -ne $Body) {
        $params.ContentType = 'application/json'
        $params.Body = $Body | ConvertTo-Json -Depth 20 -Compress
    }
    return Invoke-RestMethod @params
}

function Invoke-GitHubGraphQL {
    param([string]$Query, [hashtable]$Variables = @{})
    $response = Invoke-GitHubRest -Method Post -Path 'graphql' -Body @{ query = $Query; variables = $Variables }
    if ($response.errors) { throw ('GitHub GraphQL failed: ' + (($response.errors | ForEach-Object { $_.message }) -join '; ')) }
    return $response.data
}

function Get-GitHubProject {
    param([switch]$Create)
    $parts = $Repository.Split('/')
    if ($parts.Count -ne 2) { throw 'Repository must be owner/name.' }
    $query = @'
query($owner:String!, $name:String!) {
  repository(owner:$owner, name:$name) {
    id nameWithOwner
    owner {
      ... on User {
        id login
        projectsV2(first:100) { nodes { id title number url repositories(first:100) { nodes { nameWithOwner } } } }
      }
      ... on Organization {
        id login
        projectsV2(first:100) { nodes { id title number url repositories(first:100) { nodes { nameWithOwner } } } }
      }
    }
  }
}
'@
    $repositoryData = (Invoke-GitHubGraphQL -Query $query -Variables @{ owner = $parts[0]; name = $parts[1] }).repository
    if (-not $repositoryData) { throw "Could not read GitHub repository $Repository." }
    $project = $repositoryData.owner.projectsV2.nodes | Where-Object { $_.title -eq $ProjectTitle } | Select-Object -First 1
    if (-not $project -and $Create) {
        $mutation = @'
mutation($ownerId:ID!, $repositoryId:ID!, $title:String!) {
  createProjectV2(input:{ownerId:$ownerId, repositoryId:$repositoryId, title:$title}) { projectV2 { id title number url } }
}
'@
        $project = (Invoke-GitHubGraphQL -Query $mutation -Variables @{
            ownerId = $repositoryData.owner.id
            repositoryId = $repositoryData.id
            title = $ProjectTitle
        }).createProjectV2.projectV2
    } elseif (-not $project) {
        throw "GitHub Project '$ProjectTitle' is missing. Run -Action Apply first."
    } elseif (@($project.repositories.nodes | Where-Object { $_.nameWithOwner -eq $Repository }).Count -eq 0) {
        $mutation = 'mutation($projectId:ID!,$repositoryId:ID!){linkProjectV2ToRepository(input:{projectId:$projectId,repositoryId:$repositoryId}){repository{id}}}'
        Invoke-GitHubGraphQL -Query $mutation -Variables @{ projectId = $project.id; repositoryId = $repositoryData.id } | Out-Null
    }
    return @{ Repository = $repositoryData; Project = $project }
}

function Get-ProjectFields {
    param([string]$ProjectId)
    $query = @'
query($id:ID!) {
  node(id:$id) {
    ... on ProjectV2 {
      fields(first:100) {
        nodes {
          __typename
          ... on ProjectV2FieldCommon { id name }
          ... on ProjectV2SingleSelectField { id name options { id name } }
        }
      }
    }
  }
}
'@
    return (Invoke-GitHubGraphQL -Query $query -Variables @{ id = $ProjectId }).node.fields.nodes
}

function Ensure-ProjectField {
    param([string]$ProjectId, [string]$Name, [string]$DataType, [string[]]$Options = @())
    $field = Get-ProjectFields -ProjectId $ProjectId | Where-Object { $_.name -eq $Name } | Select-Object -First 1
    if ($field) { return $field }
    $mutation = @'
mutation($projectId:ID!, $name:String!, $dataType:ProjectV2CustomFieldType!, $options:[ProjectV2SingleSelectFieldOptionInput!]) {
  createProjectV2Field(input:{projectId:$projectId,name:$name,dataType:$dataType,singleSelectOptions:$options}) {
    projectV2Field { ... on ProjectV2FieldCommon { id name } ... on ProjectV2SingleSelectField { id name options { id name } } }
  }
}
'@
    $variables = @{ projectId = $ProjectId; name = $Name; dataType = $DataType; options = $null }
    if ($DataType -eq 'SINGLE_SELECT') {
        $variables.options = @($Options | ForEach-Object { @{ name = $_; color = 'GRAY' } })
    }
    return (Invoke-GitHubGraphQL -Query $mutation -Variables $variables).createProjectV2Field.projectV2Field
}

function Ensure-ProjectSchema {
    param([string]$ProjectId)
    return @{
        Status = Ensure-ProjectField -ProjectId $ProjectId -Name 'GNOME Status' -DataType 'SINGLE_SELECT' -Options @('Backlog','Ready','In Progress','Blocked','Review','Done')
        Priority = Ensure-ProjectField -ProjectId $ProjectId -Name 'GNOME Priority' -DataType 'NUMBER'
        Difficulty = Ensure-ProjectField -ProjectId $ProjectId -Name 'GNOME Difficulty' -DataType 'NUMBER'
        VikunjaId = Ensure-ProjectField -ProjectId $ProjectId -Name 'Vikunja ID' -DataType 'TEXT'
    }
}

function Set-ProjectReadme {
    param([string]$ProjectId)
    $readme = @'
# Gnome World Roadmap

This private GitHub Project is the execution board for Gnome World in ionpunk/gnomeworld.

## Workflow

- Backlog: not yet ready for implementation.
- Ready: actionable and unblocked.
- In Progress: owned by an active worker.
- Blocked: waiting on a linked owner decision or dependency.
- Review: implementation is complete and awaits owner review or named technical evidence.
- Done: verified and integrated.

Priority is stored as the original Vikunja numeric value; Difficulty 1–5 selects the implementation worker fit described in docs/DEVELOPMENT.md. Original labels, comments, owner assignment, and dependency identifiers are preserved on imported issues. Issue titles and the Vikunja ID field retain the GNOME identifiers.

Keep the local Vikunja database intact until the migration export and the GitHub Project pass the parity check.
'@
    $mutation = @'
mutation($projectId:ID!, $readme:String!, $summary:String!) {
  updateProjectV2(input:{projectId:$projectId,readme:$readme,shortDescription:$summary}) {
    projectV2 { id readme shortDescription }
  }
}
'@
    Invoke-GitHubGraphQL -Query $mutation -Variables @{
        projectId = $ProjectId
        readme = $readme
        summary = 'Gnome World roadmap and execution workflow.'
    } | Out-Null
}

function Set-ProjectFieldValue {
    param([string]$ProjectId, [string]$ItemId, [string]$FieldId, [hashtable]$Value)
    $mutation = @'
mutation($projectId:ID!, $itemId:ID!, $fieldId:ID!, $value:ProjectV2FieldValue!) {
  updateProjectV2ItemFieldValue(input:{projectId:$projectId,itemId:$itemId,fieldId:$fieldId,value:$value}) { projectV2Item { id } }
}
'@
    Invoke-GitHubGraphQL -Query $mutation -Variables @{ projectId = $ProjectId; itemId = $ItemId; fieldId = $FieldId; value = $Value } | Out-Null
}

function Get-GitHubIssues {
    $issues = @()
    $page = 1
    do {
        $batch = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/issues?state=all&per_page=100&page=' + $page)
        foreach ($issue in $batch) { if (-not $issue.pull_request) { $issues += $issue } }
        $page++
    } while (@($batch).Count -ge 100)
    return $issues
}

function Get-LabelsForTicket {
    param($Ticket)
    $names = @($Ticket.labels | ForEach-Object { [string]$_.title } | Where-Object { $_ })
    if ($Ticket.task.title -like '[Owner Question]*') { $names += 'owner-question' }
    return @($names | Sort-Object -Unique)
}

function Get-Difficulty {
    param($Ticket)
    $label = $Ticket.labels | Where-Object { $_.title -match '^Difficulty: [1-5]$' } | Select-Object -First 1
    if ($label) { return [int]($label.title -replace '^Difficulty: ', '') }
    return $null
}

function Format-IssueBody {
    param($Ticket)
    $description = [string]$Ticket.task.description
    $relations = @()
    foreach ($relation in $Ticket.relations.PSObject.Properties) {
        foreach ($related in $relation.Value) {
            $target = if ($related.identifier) { $related.identifier } else { 'GNOME-' + $related.id }
            $relations += ('- ' + $relation.Name + ': ' + $target)
        }
    }
    $relationText = if ($relations.Count) { "### Relations" + [Environment]::NewLine + ($relations -join [Environment]::NewLine) + [Environment]::NewLine + [Environment]::NewLine } else { '' }
    $metadata = @(
        '<!-- GNOME-WORLD:ID=' + $Ticket.identifier + ';VIKUNJA-ID=' + $Ticket.id + ' -->',
        'Original Vikunja ticket: ' + $Ticket.identifier + ' (task ' + $Ticket.id + ')',
        'Status: ' + $Ticket.status,
        'Priority: P' + $Ticket.task.priority,
        'Difficulty: ' + (Get-Difficulty -Ticket $Ticket),
        'Source assignees: ' + (@($Ticket.assignees | ForEach-Object { $_.username }) -join ', '),
        'Source labels: ' + (@($Ticket.labels | ForEach-Object { $_.title }) -join ', ')
    ) -join [Environment]::NewLine
    return $metadata + [Environment]::NewLine + [Environment]::NewLine + $relationText + $description
}

function Ensure-GitHubLabels {
    param($Export)
    $existing = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/labels?per_page=100')
    $byName = @{}
    foreach ($label in $existing) { $byName[$label.name.ToLowerInvariant()] = $true }
    foreach ($source in $Export.source.labels) {
        $name = [string]$source.title
        if (-not $name -or $name.Length -gt 50 -or $byName.ContainsKey($name.ToLowerInvariant())) { continue }
        $color = ([string]$source.hex_color -replace '^#','')
        if ($color -notmatch '^[0-9A-Fa-f]{6}$') { $color = 'ededed' }
        Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/labels') -Body @{
            name = $name; color = $color; description = [string]$source.description
        } | Out-Null
        $byName[$name.ToLowerInvariant()] = $true
    }
    if (-not $byName.ContainsKey('owner-question')) {
        Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/labels') -Body @{
            name = 'owner-question'; color = 'D4A017'; description = 'Decision reserved for the project owner.'
        } | Out-Null
    }
}

function Add-GitHubComments {
    param($Ticket, [int]$IssueNumber)
    $old = @()
    $page = 1
    do {
        $batch = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/issues/' + $IssueNumber + '/comments?per_page=100&page=' + $page)
        $old += @($batch | ForEach-Object { $_ })
        $page++
    } while (@($batch).Count -ge 100)
    $seen = @{}
    foreach ($comment in $old) { if ($comment.body -match '<!-- VIKUNJA-COMMENT:([0-9]+) -->') { $seen[$Matches[1]] = $true } }
    foreach ($comment in $Ticket.comments | Sort-Object created) {
        if ($seen.ContainsKey([string]$comment.id)) { continue }
        $author = if ($comment.author.username) { $comment.author.username } else { $comment.author.name }
        $body = '<!-- VIKUNJA-COMMENT:' + $comment.id + ' -->' + [Environment]::NewLine +
            '**Imported from Vikunja. Original author:** ' + $author + '. **Original date:** ' + $comment.created +
            [Environment]::NewLine + [Environment]::NewLine + '---' + [Environment]::NewLine + [Environment]::NewLine + $comment.body
        Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/issues/' + $IssueNumber + '/comments') -Body @{ body = $body } | Out-Null
    }
}

function Add-IssueToProject {
    param($Ticket, $Issue, $Project, $Fields)
    $add = 'mutation($projectId:ID!,$contentId:ID!){addProjectV2ItemById(input:{projectId:$projectId,contentId:$contentId}){item{id}}}'
    $itemId = (Invoke-GitHubGraphQL -Query $add -Variables @{ projectId = $Project.id; contentId = $Issue.node_id }).addProjectV2ItemById.item.id
    $statusOption = $Fields.Status.options | Where-Object { $_.name -eq $Ticket.status } | Select-Object -First 1
    if (-not $statusOption) { throw "Project status option missing for $($Ticket.identifier)." }
    Set-ProjectFieldValue -ProjectId $Project.id -ItemId $itemId -FieldId $Fields.Status.id -Value @{ singleSelectOptionId = $statusOption.id }
    Set-ProjectFieldValue -ProjectId $Project.id -ItemId $itemId -FieldId $Fields.Priority.id -Value @{ number = [double]$Ticket.task.priority }
    Set-ProjectFieldValue -ProjectId $Project.id -ItemId $itemId -FieldId $Fields.VikunjaId.id -Value @{ text = [string]$Ticket.id }
    $difficulty = Get-Difficulty -Ticket $Ticket
    if ($null -ne $difficulty) {
        Set-ProjectFieldValue -ProjectId $Project.id -ItemId $itemId -FieldId $Fields.Difficulty.id -Value @{ number = $difficulty }
    }
    if ($Ticket.status -eq 'Done' -and $Issue.state -ne 'closed') {
        Invoke-GitHubRest -Method Patch -Path ('repos/' + $Repository + '/issues/' + $Issue.number) -Body @{ state = 'closed'; state_reason = 'completed' } | Out-Null
    } elseif ($Ticket.status -ne 'Done' -and $Issue.state -ne 'open') {
        Invoke-GitHubRest -Method Patch -Path ('repos/' + $Repository + '/issues/' + $Issue.number) -Body @{ state = 'open' } | Out-Null
    }
}

function Get-ProjectItems {
    param([string]$ProjectId)
    $query = @'
query($id:ID!, $cursor:String) {
  node(id:$id) {
    ... on ProjectV2 {
      items(first:100, after:$cursor) {
        nodes {
          id
          fieldValues(first:100) {
            nodes {
              ... on ProjectV2ItemFieldSingleSelectValue { name field { ... on ProjectV2FieldCommon { name } } }
              ... on ProjectV2ItemFieldNumberValue { number field { ... on ProjectV2FieldCommon { name } } }
              ... on ProjectV2ItemFieldTextValue { text field { ... on ProjectV2FieldCommon { name } } }
            }
          }
          content { ... on Issue { id number title body url labels(first:100) { nodes { name } } } }
        }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
'@
    $items = @()
    $cursor = $null
    do {
        $data = Invoke-GitHubGraphQL -Query $query -Variables @{ id = $ProjectId; cursor = $cursor }
        $connection = $data.node.items
        $items += @($connection.nodes | ForEach-Object { $_ })
        $cursor = $connection.pageInfo.endCursor
    } while ($connection.pageInfo.hasNextPage)
    return $items
}

function Assert-ImportedComments {
    param($Ticket, [int]$IssueNumber)
    $source = @{}
    foreach ($comment in $Ticket.comments) { $source[[string]$comment.id] = $comment }
    $seen = @{}
    $page = 1
    do {
        $comments = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/issues/' + $IssueNumber + '/comments?per_page=100&page=' + $page)
        foreach ($comment in $comments) {
            if ($comment.body -match '<!-- VIKUNJA-COMMENT:([0-9]+) -->') {
                $commentId = $Matches[1]
                if (-not $source.ContainsKey($commentId)) { throw "Unexpected migrated comment $commentId on $($Ticket.identifier)." }
                if (-not ([string]$comment.body).EndsWith([string]$source[$commentId].body)) {
                    throw "Comment content mismatch for source comment $commentId."
                }
                $seen[$commentId] = $true
            }
        }
        $page++
    } while (@($comments).Count -ge 100)
    if ($seen.Count -ne $source.Count) { throw "Comment history mismatch for $($Ticket.identifier)." }
}

if ($Action -eq 'Export') {
    $export = Get-VikunjaExport
    $export | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $ExportPath -Encoding utf8
    $comments = (@($export.tickets | ForEach-Object { $_.comments.Count } | Measure-Object -Sum).Sum)
    Write-Output ("Exported {0} tickets and {1} comments to {2}" -f $export.ticketCount, $comments, $ExportPath)
    return
}

$export = if (Test-Path -LiteralPath $ExportPath) { Get-Content -LiteralPath $ExportPath -Raw | ConvertFrom-Json } else { Get-VikunjaExport }
if (-not $export.ticketCount -or $export.ticketCount -ne $export.tickets.Count) { throw 'Vikunja export is incomplete.' }

if ($Action -eq 'Apply') {
    Get-GitHubToken | Out-Null
    $projectRecord = Get-GitHubProject -Create
    $project = $projectRecord.Project
    $fields = Ensure-ProjectSchema -ProjectId $project.id
    Set-ProjectReadme -ProjectId $project.id
    Ensure-GitHubLabels -Export $export
    $existing = Get-GitHubIssues
    $issuesById = @{}
    foreach ($issue in $existing) {
        if ($issue.body -match '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=[0-9]+ -->') { $issuesById[$Matches[1]] = $issue }
    }
    $issueMap = @{}
    $mapPath = Join-Path $stateRoot 'github-map.json'
    foreach ($ticket in $export.tickets) {
        $issue = $issuesById[$ticket.identifier]
        if (-not $issue) {
            $ownerLogin = $projectRecord.Repository.owner.login
            $assignees = if (@($ticket.assignees | Where-Object { $_.username -eq 'gnomeworld-local' }).Count) { @($ownerLogin) } else { @() }
            $issue = Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/issues') -Body @{
                title = '[' + $ticket.identifier + '] ' + $ticket.task.title
                body = Format-IssueBody -Ticket $ticket
                labels = @(Get-LabelsForTicket -Ticket $ticket)
                assignees = $assignees
            }
            $issuesById[$ticket.identifier] = $issue
        }
        $existingLabels = @($issue.labels | ForEach-Object { $_.name })
        $missingLabels = @(Get-LabelsForTicket -Ticket $ticket | Where-Object { $_ -notin $existingLabels })
        if ($missingLabels.Count -gt 0) {
            Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/issues/' + $issue.number + '/labels') -Body @{ labels = $missingLabels } | Out-Null
        }
        $issueMap[$ticket.identifier] = [int]$issue.number
        Add-IssueToProject -Ticket $ticket -Issue $issue -Project $project -Fields $fields
        Add-GitHubComments -Ticket $ticket -IssueNumber $issue.number
        $issueMap | ConvertTo-Json | Set-Content -LiteralPath $mapPath -Encoding utf8
    }
    [ordered]@{
        repository = $Repository; projectTitle = $project.title; projectNumber = $project.number
        projectId = $project.id; projectUrl = $project.url; verified = $false
        fieldIds = @{ status = $fields.Status.id; priority = $fields.Priority.id; difficulty = $fields.Difficulty.id; vikunjaId = $fields.VikunjaId.id }
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $stateRoot 'github-project.json') -Encoding utf8
    Write-Output "Applied $($export.ticketCount) tickets to $($project.url). Run Verify before switching backends."
    return
}

if ($Action -eq 'Verify') {
    Get-GitHubToken | Out-Null
    $projectConfigPath = Join-Path $stateRoot 'github-project.json'
    if (-not (Test-Path -LiteralPath $projectConfigPath)) { throw 'Run -Action Apply before Verify.' }
    $config = Get-Content -LiteralPath $projectConfigPath -Raw | ConvertFrom-Json
    if ($config.repository -ne $Repository) { throw 'Configured repository does not match.' }
    $currentExport = Get-VikunjaExport
    if ($currentExport.ticketCount -ne $export.ticketCount) { throw 'Vikunja changed after Apply; re-export and Apply again before Verify.' }
    $sourceById = @{}
    foreach ($sourceTicket in $export.tickets) { $sourceById[$sourceTicket.identifier] = $sourceTicket }
    foreach ($sourceTicket in $currentExport.tickets) {
        $applied = $sourceById[$sourceTicket.identifier]
        if (-not $applied -or $sourceTicket.status -ne $applied.status -or
            $sourceTicket.task.title -cne $applied.task.title -or
            $sourceTicket.task.description -cne $applied.task.description -or
            $sourceTicket.task.priority -ne $applied.task.priority) {
            throw "Vikunja ticket $($sourceTicket.identifier) changed after Apply; re-run Apply before Verify."
        }
        if ((@($sourceTicket.labels.title | Sort-Object) -join '|') -cne (@($applied.labels.title | Sort-Object) -join '|')) {
            throw "Labels changed for $($sourceTicket.identifier) after Apply."
        }
        if ((@($sourceTicket.comments.id | Sort-Object) -join '|') -cne (@($applied.comments.id | Sort-Object) -join '|')) {
            throw "Comments changed for $($sourceTicket.identifier) after Apply."
        }
    }
    $projectRecord = Get-GitHubProject
    $project = $projectRecord.Project
    if ($project.id -ne $config.projectId) { throw 'Project configuration is not linked to the target repository.' }
    $items = Get-ProjectItems -ProjectId $project.id
    $byIdentifier = @{}
    foreach ($item in $items) {
        if ($item.content.body -match '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=([0-9]+) -->') { $byIdentifier[$Matches[1]] = $item }
    }
    if ($byIdentifier.Count -ne $export.ticketCount) {
        throw "Parity failed: expected $($export.ticketCount) tickets, found $($byIdentifier.Count)."
    }
    foreach ($ticket in $export.tickets) {
        $item = $byIdentifier[$ticket.identifier]
        if (-not $item -or $item.content.title -notlike "[$($ticket.identifier)]*") { throw "Identifier/title mismatch for $($ticket.identifier)." }
        $observedLabels = @($item.content.labels.nodes | ForEach-Object { $_.name })
        foreach ($label in Get-LabelsForTicket -Ticket $ticket) {
            if ($label -notin $observedLabels) { throw "Label '$label' missing for $($ticket.identifier)." }
        }
        foreach ($relation in $ticket.relations.PSObject.Properties) {
            foreach ($related in $relation.Value) {
                $target = if ($related.identifier) { $related.identifier } else { 'GNOME-' + $related.id }
                if ($item.content.body -notmatch [regex]::Escape($target)) { throw "Relation to $target missing for $($ticket.identifier)." }
            }
        }
        Assert-ImportedComments -Ticket $ticket -IssueNumber $item.content.number
        $githubIssue = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/issues/' + $item.content.number)
        if (($ticket.status -eq 'Done') -ne ($githubIssue.state -eq 'closed')) {
            throw "Issue open/closed state mismatch for $($ticket.identifier)."
        }
        $difficulty = Get-Difficulty -Ticket $ticket
        if ($null -ne $difficulty) {
            $difficultyValue = $item.fieldValues.nodes | Where-Object { $_.field.name -eq 'GNOME Difficulty' } | Select-Object -First 1
            if (-not $difficultyValue -or $difficultyValue.number -ne $difficulty) { throw "Difficulty mismatch for $($ticket.identifier)." }
        }
        foreach ($value in $item.fieldValues.nodes) {
            switch ($value.field.name) {
                'GNOME Status' { if ($value.name -ne $ticket.status) { throw "Status mismatch for $($ticket.identifier)." } }
                'GNOME Priority' { if ($value.number -ne [double]$ticket.task.priority) { throw "Priority mismatch for $($ticket.identifier)." } }
                'Vikunja ID' { if ($value.text -ne [string]$ticket.id) { throw "Vikunja ID mismatch for $($ticket.identifier)." } }
            }
        }
    }
    $config.verified = $true
    $config.verifiedAt = [DateTimeOffset]::UtcNow.ToString('o')
    $config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $stateRoot 'github-project.json') -Encoding utf8
    Write-Output "Parity passed for $($export.ticketCount) tickets. The local Vikunja board remains intact; board-helper cutover is still required."
}
