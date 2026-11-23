param(
    [ValidateSet('Export', 'Preflight', 'SetupCheck', 'RefreshCheck', 'Apply', 'Verify')]
    [string]$Action = 'Export',
    [string]$Repository = 'ionpunk/gnomeworld',
    [string]$ProjectTitle = 'Gnome World',
    [string]$ExportPath,
    [string]$PreviousExportPath,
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
    param([switch]$Create, [switch]$Link, [switch]$Optional)
    $parts = $Repository.Split('/')
    if ($parts.Count -ne 2) { throw 'Repository must be owner/name.' }
    $query = @'
query($owner:String!, $name:String!) {
  repository(owner:$owner, name:$name) {
    id nameWithOwner
    owner {
      ... on User {
        id login
        projectsV2(first:100) { nodes { id title number url readme shortDescription repositories(first:100) { nodes { nameWithOwner } } } }
      }
      ... on Organization {
        id login
        projectsV2(first:100) { nodes { id title number url readme shortDescription repositories(first:100) { nodes { nameWithOwner } } } }
      }
    }
  }
}
'@
    $repositoryData = (Invoke-GitHubGraphQL -Query $query -Variables @{ owner = $parts[0]; name = $parts[1] }).repository
    if (-not $repositoryData) { throw "Could not read GitHub repository $Repository." }
    $matches = @($repositoryData.owner.projectsV2.nodes | Where-Object { $_.title -ceq $ProjectTitle })
    if ($matches.Count -gt 1) { throw "Multiple owner Projects are titled '$ProjectTitle'; resolve the collision before migration." }
    $project = $matches | Select-Object -First 1
    if (-not $project -and $Create) {
        $mutation = @'
mutation($ownerId:ID!, $repositoryId:ID!, $title:String!) {
  createProjectV2(input:{ownerId:$ownerId, repositoryId:$repositoryId, title:$title}) {
    projectV2 { id title number url readme shortDescription repositories(first:100) { nodes { nameWithOwner } } }
  }
}
'@
        $project = (Invoke-GitHubGraphQL -Query $mutation -Variables @{
            ownerId = $repositoryData.owner.id
            repositoryId = $repositoryData.id
            title = $ProjectTitle
        }).createProjectV2.projectV2
    } elseif (-not $project -and -not $Optional) {
        throw "GitHub Project '$ProjectTitle' is missing. Run -Action Apply first."
    }
    $isLinked = $project -and @($project.repositories.nodes | Where-Object { $_.nameWithOwner -eq $Repository }).Count -gt 0
    if ($project -and -not $isLinked -and $Link) {
        $mutation = 'mutation($projectId:ID!,$repositoryId:ID!){linkProjectV2ToRepository(input:{projectId:$projectId,repositoryId:$repositoryId}){repository{id}}}'
        Invoke-GitHubGraphQL -Query $mutation -Variables @{ projectId = $project.id; repositoryId = $repositoryData.id } | Out-Null
        $isLinked = $true
    }
    return @{ Repository = $repositoryData; Project = $project; IsLinked = [bool]$isLinked }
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
          ... on ProjectV2Field { dataType }
          ... on ProjectV2SingleSelectField { dataType options { id name description } }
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
    if ($field) {
        if ($field.dataType -ne $DataType) { throw "Project field '$Name' exists as '$($field.dataType)', expected '$DataType'." }
        if ($DataType -eq 'SINGLE_SELECT') {
            $currentOptions = @($field.options | ForEach-Object { $_.name })
            $missingOptions = @($Options | Where-Object { $_ -notin $currentOptions })
            if ($missingOptions.Count -gt 0) { throw "Project field '$Name' is missing options: $($missingOptions -join ', ')." }
        }
        return $field
    }
    $mutation = @'
mutation($projectId:ID!, $name:String!, $dataType:ProjectV2CustomFieldType!, $options:[ProjectV2SingleSelectFieldOptionInput!]) {
  createProjectV2Field(input:{projectId:$projectId,name:$name,dataType:$dataType,singleSelectOptions:$options}) {
    projectV2Field { ... on ProjectV2FieldCommon { id name } ... on ProjectV2SingleSelectField { id name options { id name } } }
  }
}
'@
    $variables = @{ projectId = $ProjectId; name = $Name; dataType = $DataType; options = $null }
    if ($DataType -eq 'SINGLE_SELECT') {
        $variables.options = @($Options | ForEach-Object { @{ name = $_; description = "GNOME status: $_"; color = 'GRAY' } })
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

## Labels

- Human marks implementation work awaiting owner review or playtesting, typically while the issue is in Review.
- owner-question marks a dedicated [Owner Question] ticket requesting an owner decision. Linked implementation work remains Blocked until the decision is recorded.
- Human and owner-question have distinct meanings and are preserved as separate labels.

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

function Assert-ProjectSetup {
    param([string]$ProjectId)
    $projectRecord = Get-GitHubProject
    if ($projectRecord.Project.id -ne $ProjectId -or -not $projectRecord.IsLinked) {
        throw "Project '$ProjectTitle' is not linked to $Repository."
    }
    foreach ($text in @('## Workflow','- Backlog:','- Ready:','- In Progress:','- Blocked:','- Review:','- Done:','## Labels','Human marks implementation work awaiting owner review or playtesting','owner-question marks a dedicated [Owner Question] ticket','distinct meanings and are preserved as separate labels','Keep the local Vikunja database intact')) {
        if (-not ([string]$projectRecord.Project.readme).Contains($text)) { throw "Project README is missing required workflow text: $text" }
    }
    if ($projectRecord.Project.shortDescription -ne 'Gnome World roadmap and execution workflow.') {
        throw 'Project short description did not persist.'
    }
    $fields = Get-ProjectFields -ProjectId $ProjectId
    $definitions = @(
        @{ Name = 'GNOME Status'; DataType = 'SINGLE_SELECT'; Options = @('Backlog','Ready','In Progress','Blocked','Review','Done') },
        @{ Name = 'GNOME Priority'; DataType = 'NUMBER'; Options = @() },
        @{ Name = 'GNOME Difficulty'; DataType = 'NUMBER'; Options = @() },
        @{ Name = 'Vikunja ID'; DataType = 'TEXT'; Options = @() }
    )
    foreach ($definition in $definitions) {
        $field = $fields | Where-Object { $_.name -eq $definition.Name } | Select-Object -First 1
        if (-not $field) { throw "Project field '$($definition.Name)' was not created." }
        if ($field.dataType -ne $definition.DataType) { throw "Project field '$($definition.Name)' has an unexpected data type." }
        foreach ($optionName in $definition.Options) {
            $option = $field.options | Where-Object { $_.name -eq $optionName } | Select-Object -First 1
            if (-not $option) { throw "Project field '$($definition.Name)' is missing option '$optionName'." }
            if ($option.description -ne "GNOME status: $optionName") { throw "Project option '$optionName' has an unexpected description." }
        }
    }
    return [pscustomobject]@{
        projectId = $ProjectId
        projectTitle = $projectRecord.Project.title
        linkedRepository = $Repository
        fields = @($definitions | ForEach-Object { $_.Name })
        statusOptions = @($definitions[0].Options)
        readmeVerified = $true
    }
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

function Get-GitHubLabels {
    $labels = @()
    $page = 1
    do {
        $batch = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/labels?per_page=100&page=' + $page)
        $labels += @($batch | ForEach-Object { $_ })
        $page++
    } while (@($batch).Count -ge 100)
    return $labels
}

function Get-LabelsForTicket {
    param($Ticket)
    $names = @($Ticket.labels | ForEach-Object { [string]$_.title } | Where-Object { $_ })
    if ($Ticket.task.title -is [string] -and $Ticket.task.title.StartsWith('[Owner Question]', [StringComparison]::OrdinalIgnoreCase)) { $names += 'owner-question' }
    return @($names | Sort-Object -Unique)
}

function Get-GitHubAssignees {
    param($Ticket, [string]$RepositoryOwner)
    $names = @()
    foreach ($assignee in $Ticket.assignees) {
        if ($assignee.username -eq 'gnomeworld-local') { $names += $RepositoryOwner }
        elseif ($assignee.username) { $names += [string]$assignee.username }
    }
    return @($names | Sort-Object -Unique)
}

function Ensure-GitHubAssignees {
    param($Ticket, $Issue, [string]$RepositoryOwner)
    $expected = Get-GitHubAssignees -Ticket $Ticket -RepositoryOwner $RepositoryOwner
    $existing = @($Issue.assignees | ForEach-Object { $_.login })
    $missing = @($expected | Where-Object { $_ -notin $existing })
    if ($missing.Count -gt 0) {
        Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/issues/' + $Issue.number + '/assignees') -Body @{ assignees = $missing } | Out-Null
    }
}

function Get-Difficulty {
    param($Ticket)
    $label = $Ticket.labels | Where-Object { $_.title -match '^Difficulty: [1-5]$' } | Select-Object -First 1
    if ($label) { return [int]($label.title -replace '^Difficulty: ', '') }
    return $null
}

function Get-RelationSignature {
    param($Relations)
    $parts = @()
    foreach ($relation in $Relations.PSObject.Properties) {
        foreach ($related in $relation.Value) {
            $parts += ($relation.Name + ':' + $related.id)
        }
    }
    return (@($parts | Sort-Object) -join '|')
}

function Format-ImportedComment {
    param($Comment)
    $author = if ($Comment.author.username) { $Comment.author.username } else { $Comment.author.name }
    return '<!-- VIKUNJA-COMMENT:' + $Comment.id + ' -->' + [Environment]::NewLine +
        '**Imported from Vikunja. Original author:** ' + $author + '. **Original date:** ' + $Comment.created +
        [Environment]::NewLine + [Environment]::NewLine + '---' + [Environment]::NewLine + [Environment]::NewLine + $Comment.body
}

function Assert-PreviousExportCompatible {
    param($Current, $Previous)
    if ($Previous.ticketCount -ne $Current.ticketCount) { throw 'Previous export ticket count differs; refusing content refresh.' }
    $previousById = @{}
    foreach ($ticket in $Previous.tickets) { $previousById[$ticket.identifier] = $ticket }
    foreach ($ticket in $Current.tickets) {
        $old = $previousById[$ticket.identifier]
        if (-not $old -or $ticket.id -ne $old.id -or $ticket.status -cne $old.status -or
            $ticket.task.title -cne $old.task.title -or $ticket.task.priority -ne $old.task.priority -or
            (@($ticket.labels.title | Sort-Object) -join '|') -cne (@($old.labels.title | Sort-Object) -join '|') -or
            (@($ticket.assignees.username | Sort-Object) -join '|') -cne (@($old.assignees.username | Sort-Object) -join '|') -or
            (Get-RelationSignature -Relations $ticket.relations) -cne (Get-RelationSignature -Relations $old.relations)) {
            throw "Non-text Vikunja fields changed for $($ticket.identifier); refusing previous-export refresh."
        }
        $currentCommentIds = @($ticket.comments.id | Sort-Object) -join '|'
        $previousCommentIds = @($old.comments.id | Sort-Object) -join '|'
        if ($currentCommentIds -cne $previousCommentIds) { throw "Comment IDs changed for $($ticket.identifier); refusing previous-export refresh." }
    }
    foreach ($old in $Previous.tickets) {
        if (-not ($Current.tickets | Where-Object { $_.identifier -eq $old.identifier })) {
            throw "Vikunja ticket $($old.identifier) is missing from the current export; refusing refresh."
        }
    }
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
    $existing = Get-GitHubLabels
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
    param($Ticket, [int]$IssueNumber, $PreviousTicket)
    $old = @()
    $page = 1
    do {
        $batch = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/issues/' + $IssueNumber + '/comments?per_page=100&page=' + $page)
        $old += @($batch | ForEach-Object { $_ })
        $page++
    } while (@($batch).Count -ge 100)
    $sourceById = @{}
    foreach ($comment in $Ticket.comments) { $sourceById[[string]$comment.id] = $comment }
    $previousById = @{}
    if ($PreviousTicket) { foreach ($comment in $PreviousTicket.comments) { $previousById[[string]$comment.id] = $comment } }
    $existingById = @{}
    foreach ($comment in $old) {
        if ($comment.body -match '<!-- VIKUNJA-COMMENT:([0-9]+) -->') {
            $commentId = $Matches[1]
            if (-not $sourceById.ContainsKey($commentId)) { throw "Unexpected imported comment $commentId on issue #$IssueNumber." }
            if ($existingById.ContainsKey($commentId)) { throw "Duplicate imported comment marker $commentId on issue #$IssueNumber." }
            $existingById[$commentId] = $comment
        }
    }
    foreach ($comment in $Ticket.comments | Sort-Object created) {
        $commentId = [string]$comment.id
        $body = Format-ImportedComment -Comment $comment
        $existing = $existingById[$commentId]
        if ($existing) {
            if ([string]$existing.body -ceq [string]$body) { continue }
            $previous = $previousById[$commentId]
            if (-not $previous -or [string]$existing.body -cne [string](Format-ImportedComment -Comment $previous)) {
                throw "Imported comment $commentId on issue #$IssueNumber differs from both exports; refusing overwrite."
            }
            Invoke-GitHubRest -Method Patch -Path ('repos/' + $Repository + '/issues/comments/' + $existing.id) -Body @{ body = $body } | Out-Null
        } else {
            Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/issues/' + $IssueNumber + '/comments') -Body @{ body = $body } | Out-Null
        }
    }
}

function Sync-GitHubIssueBody {
    param($Ticket, $Issue, $PreviousTicket)
    $newBody = Format-IssueBody -Ticket $Ticket
    if ([string]$Issue.body -ceq [string]$newBody) { return }
    if (-not $PreviousTicket) { throw "Issue #$($Issue.number) body differs from current source and has no previous-export baseline." }
    $oldBody = Format-IssueBody -Ticket $PreviousTicket
    if ([string]$Issue.body -cne [string]$oldBody) {
        throw "Issue #$($Issue.number) body differs from the prior migration and current source; refusing overwrite."
    }
    Invoke-GitHubRest -Method Patch -Path ('repos/' + $Repository + '/issues/' + $Issue.number) -Body @{ body = $newBody } | Out-Null
}

function Add-IssueToProject {
    param($Ticket, $Issue, $Project, $Fields, $ExistingItem)
    if ($ExistingItem) {
        if ($ExistingItem.content.id -ne $Issue.node_id) { throw "Project item for $($Ticket.identifier) points to a different issue." }
        $itemId = $ExistingItem.id
    } else {
        $add = 'mutation($projectId:ID!,$contentId:ID!){addProjectV2ItemById(input:{projectId:$projectId,contentId:$contentId}){item{id}}}'
        $itemId = (Invoke-GitHubGraphQL -Query $add -Variables @{ projectId = $Project.id; contentId = $Issue.node_id }).addProjectV2ItemById.item.id
    }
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
                $sourceComment = $source[$commentId]
                $author = if ($sourceComment.author.username) { $sourceComment.author.username } else { $sourceComment.author.name }
                $header = '**Imported from Vikunja. Original author:** ' + $author + '. **Original date:** ' + $sourceComment.created
                if (-not ([string]$comment.body).Contains($header)) { throw "Comment author/date mismatch for source comment $commentId." }
                $seen[$commentId] = $true
            }
        }
        $page++
    } while (@($comments).Count -ge 100)
    if ($seen.Count -ne $source.Count) { throw "Comment history mismatch for $($Ticket.identifier)." }
}

function Get-MigrationPreflight {
    param($Export)
    $blockers = [System.Collections.Generic.List[string]]::new()
    $sourceById = @{}
    foreach ($ticket in $Export.tickets) { $sourceById[$ticket.identifier] = $ticket }

    $issues = Get-GitHubIssues
    $markers = @{}
    $titleCollisions = @()
    foreach ($issue in $issues) {
        $marker = [regex]::Match([string]$issue.body, '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=([0-9]+) -->')
        $title = [regex]::Match([string]$issue.title, '^\[(GNOME-[0-9]+)\]')
        if ($marker.Success) {
            $identifier = $marker.Groups[1].Value
            if (-not $sourceById.ContainsKey($identifier)) {
                $blockers.Add("Issue #$($issue.number) has an unknown GNOME migration marker ($identifier).")
                continue
            }
            $ticket = $sourceById[$identifier]
            if ([string]$ticket.id -ne $marker.Groups[2].Value) {
                $blockers.Add("Issue #$($issue.number) maps $identifier to a different Vikunja ID.")
            }
            $expectedTitle = '[' + $identifier + '] ' + $ticket.task.title
            if ($issue.title -cne $expectedTitle) {
                $blockers.Add("Issue #$($issue.number) has an existing GNOME marker but a different title.")
            }
            if (-not $markers.ContainsKey($identifier)) { $markers[$identifier] = @() }
            $markers[$identifier] += $issue
        } elseif ($title.Success -and $sourceById.ContainsKey($title.Groups[1].Value)) {
            $titleCollisions += [string]$issue.title
        }
    }
    foreach ($identifier in $markers.Keys) {
        if ($markers[$identifier].Count -gt 1) { $blockers.Add("Multiple GitHub issues contain the migration marker for $identifier.") }
    }
    foreach ($collision in $titleCollisions) { $blockers.Add("Issue title collision without a migration marker: $collision") }

    $labels = Get-GitHubLabels
    $labelNames = @{}
    foreach ($label in $labels) { $labelNames[[string]$label.name.ToLowerInvariant()] = $true }
    $missingLabels = @()
    foreach ($label in $Export.source.labels) {
        $name = [string]$label.title
        if ($name.Length -gt 50) { $blockers.Add("Source label exceeds GitHub's 50-character limit: $name") }
        if ([string]$label.description -and $label.description.Length -gt 100) { $blockers.Add("Source label description exceeds GitHub's 100-character limit: $name") }
        if ($name -and -not $labelNames.ContainsKey($name.ToLowerInvariant())) { $missingLabels += $name }
    }

    $commentCount = 0
    foreach ($ticket in $Export.tickets) {
        $title = '[' + $ticket.identifier + '] ' + $ticket.task.title
        if ($title.Length -gt 256) { $blockers.Add("Issue title exceeds GitHub's 256-character limit: $($ticket.identifier)") }
        if ((Format-IssueBody -Ticket $ticket).Length -gt 65536) { $blockers.Add("Issue body exceeds GitHub's 65,536-character limit: $($ticket.identifier)") }
        foreach ($comment in $ticket.comments) {
            $commentCount++
            $author = if ($comment.author.username) { $comment.author.username } else { $comment.author.name }
            $body = '<!-- VIKUNJA-COMMENT:' + $comment.id + ' -->' + [Environment]::NewLine +
                '**Imported from Vikunja. Original author:** ' + $author + '. **Original date:** ' + $comment.created +
                [Environment]::NewLine + [Environment]::NewLine + '---' + [Environment]::NewLine + [Environment]::NewLine + $comment.body
            if ($body.Length -gt 65536) { $blockers.Add("Comment $($comment.id) exceeds GitHub's 65,536-character limit.") }
        }
    }

    $projectRecord = Get-GitHubProject -Optional
    $projectItems = @()
    if ($projectRecord.Project) {
        $fieldDefinitions = @(
            @{ Name = 'GNOME Status'; DataType = 'SINGLE_SELECT'; Options = @('Backlog','Ready','In Progress','Blocked','Review','Done') },
            @{ Name = 'GNOME Priority'; DataType = 'NUMBER'; Options = @() },
            @{ Name = 'GNOME Difficulty'; DataType = 'NUMBER'; Options = @() },
            @{ Name = 'Vikunja ID'; DataType = 'TEXT'; Options = @() }
        )
        $fields = Get-ProjectFields -ProjectId $projectRecord.Project.id
        foreach ($definition in $fieldDefinitions) {
            $field = $fields | Where-Object { $_.name -eq $definition.Name } | Select-Object -First 1
            if (-not $field) { continue }
            if ($field.dataType -ne $definition.DataType) {
                $blockers.Add("Project field '$($definition.Name)' exists as '$($field.dataType)', expected '$($definition.DataType)'.")
            } elseif ($definition.DataType -eq 'SINGLE_SELECT') {
                $existingOptions = @($field.options | ForEach-Object { $_.name })
                $missingOptions = @($definition.Options | Where-Object { $_ -notin $existingOptions })
                if ($missingOptions.Count -gt 0) { $blockers.Add("Project field '$($definition.Name)' lacks options: $($missingOptions -join ', ').") }
            }
        }
        $projectItems = Get-ProjectItems -ProjectId $projectRecord.Project.id
        $projectMarkers = @{}
        foreach ($item in $projectItems) {
            $marker = [regex]::Match([string]$item.content.body, '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=([0-9]+) -->')
            if (-not $marker.Success) { continue }
            $identifier = $marker.Groups[1].Value
            if (-not $sourceById.ContainsKey($identifier)) {
                $blockers.Add("Project item $($item.id) has an unknown GNOME migration marker ($identifier).")
                continue
            }
            if ([string]$sourceById[$identifier].id -ne $marker.Groups[2].Value) {
                $blockers.Add("Project item for $identifier maps to a different Vikunja ID.")
            }
            if ($projectMarkers.ContainsKey($identifier)) {
                $blockers.Add("Multiple Project items contain the migration marker for $identifier.")
            } else {
                $projectMarkers[$identifier] = $item
            }
        }
    }

    return [pscustomobject]@{
        safe = ($blockers.Count -eq 0)
        ticketCount = $Export.ticketCount
        commentCount = $commentCount
        existingIssueCount = $issues.Count
        existingMarkerCount = (@($markers.Keys | ForEach-Object { $markers[$_].Count } | Measure-Object -Sum).Sum)
        existingProjectItemCount = $projectItems.Count
        repositoryLabelCount = $labels.Count
        missingLabelCount = $missingLabels.Count
        projectExists = [bool]$projectRecord.Project
        projectLinked = [bool]$projectRecord.IsLinked
        blockers = @($blockers)
    }
}

function Test-MigrationRefresh {
    param($Current, $Previous)
    $blockers = [System.Collections.Generic.List[string]]::new()
    $currentById = @{}
    $previousById = @{}
    foreach ($ticket in $Current.tickets) { $currentById[$ticket.identifier] = $ticket }
    if ($Previous) { foreach ($ticket in $Previous.tickets) { $previousById[$ticket.identifier] = $ticket } }

    $issuesById = @{}
    foreach ($issue in Get-GitHubIssues) {
        if ($issue.body -match '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=([0-9]+) -->') {
            $identifier = $Matches[1]
            if ($issuesById.ContainsKey($identifier)) {
                $blockers.Add("Multiple issues carry the migration marker for $identifier.")
            } else {
                $issuesById[$identifier] = $issue
            }
        }
    }

    $issueBodyUpdates = 0
    $commentUpdates = 0
    $commentCount = 0
    foreach ($ticket in $Current.tickets) {
        $issue = $issuesById[$ticket.identifier]
        if (-not $issue) { $blockers.Add("Issue missing for $($ticket.identifier)." ); continue }
        $previousTicket = $previousById[$ticket.identifier]
        $expectedTitle = '[' + $ticket.identifier + '] ' + $ticket.task.title
        if ($issue.title -cne $expectedTitle) { $blockers.Add("Title mismatch for $($ticket.identifier).") }
        $newBody = Format-IssueBody -Ticket $ticket
        if ([string]$issue.body -cne [string]$newBody) {
            if ($previousTicket -and [string]$issue.body -ceq [string](Format-IssueBody -Ticket $previousTicket)) {
                $issueBodyUpdates++
            } else {
                $blockers.Add("Issue body for $($ticket.identifier) differs from both exact exports.")
            }
        }

        $previousComments = @{}
        if ($previousTicket) { foreach ($comment in $previousTicket.comments) { $previousComments[[string]$comment.id] = $comment } }
        $currentComments = @{}
        foreach ($comment in $ticket.comments) { $currentComments[[string]$comment.id] = $comment }
        $existingComments = @{}
        $page = 1
        do {
            $batch = Invoke-GitHubRest -Method Get -Path ('repos/' + $Repository + '/issues/' + $issue.number + '/comments?per_page=100&page=' + $page)
            foreach ($comment in $batch) {
                if ($comment.body -match '<!-- VIKUNJA-COMMENT:([0-9]+) -->') {
                    $commentId = $Matches[1]
                    if (-not $currentComments.ContainsKey($commentId)) {
                        $blockers.Add("Unexpected migrated comment $commentId on $($ticket.identifier).")
                    } elseif ($existingComments.ContainsKey($commentId)) {
                        $blockers.Add("Duplicate migrated comment $commentId on $($ticket.identifier).")
                    } else {
                        $existingComments[$commentId] = $comment
                    }
                }
            }
            $page++
        } while (@($batch).Count -ge 100)

        foreach ($comment in $ticket.comments) {
            $commentCount++
            $commentId = [string]$comment.id
            $existingComment = $existingComments[$commentId]
            if (-not $existingComment) { $blockers.Add("Imported comment $commentId is missing from $($ticket.identifier)." ); continue }
            $newCommentBody = Format-ImportedComment -Comment $comment
            if ([string]$existingComment.body -ceq [string]$newCommentBody) { continue }
            $previousComment = $previousComments[$commentId]
            if ($previousComment -and [string]$existingComment.body -ceq [string](Format-ImportedComment -Comment $previousComment)) {
                $commentUpdates++
            } else {
                $blockers.Add("Comment $commentId on $($ticket.identifier) differs from both exact exports.")
            }
        }
    }
    return [pscustomobject]@{
        safe = ($blockers.Count -eq 0)
        ticketCount = $Current.ticketCount
        commentCount = $commentCount
        issueBodyUpdates = $issueBodyUpdates
        commentUpdates = $commentUpdates
        blockers = @($blockers)
    }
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
$previousExport = $null
if ($PreviousExportPath) {
    if (-not (Test-Path -LiteralPath $PreviousExportPath)) { throw "Previous export not found: $PreviousExportPath" }
    $previousExport = Get-Content -LiteralPath $PreviousExportPath -Raw | ConvertFrom-Json
    Assert-PreviousExportCompatible -Current $export -Previous $previousExport
}

if ($Action -eq 'Preflight') {
    Get-GitHubToken | Out-Null
    $preflight = Get-MigrationPreflight -Export $export
    $preflight | ConvertTo-Json -Depth 6
    if (-not $preflight.safe) { throw 'Preflight found collisions or unsupported source data; no changes were made.' }
    return
}

if ($Action -eq 'SetupCheck') {
    Get-GitHubToken | Out-Null
    $projectRecord = Get-GitHubProject
    $setup = Assert-ProjectSetup -ProjectId $projectRecord.Project.id
    $setup | ConvertTo-Json -Depth 4
    return
}

if ($Action -eq 'RefreshCheck') {
    Get-GitHubToken | Out-Null
    if (-not $previousExport) { throw 'Supply -PreviousExportPath for an exact-content refresh check.' }
    $refresh = Test-MigrationRefresh -Current $export -Previous $previousExport
    $refresh | ConvertTo-Json -Depth 5
    if (-not $refresh.safe) { throw 'Refresh check found changed GitHub content; no changes were made.' }
    return
}

if ($Action -eq 'Apply') {
    Get-GitHubToken | Out-Null
    $preflight = Get-MigrationPreflight -Export $export
    $preflight | ConvertTo-Json -Depth 6
    if (-not $preflight.safe) { throw 'Preflight found collisions or unsupported source data; no changes were made.' }
    if ($previousExport) {
        $refresh = Test-MigrationRefresh -Current $export -Previous $previousExport
        $refresh | ConvertTo-Json -Depth 5
        if (-not $refresh.safe) { throw 'Refresh check found changed GitHub content; no changes were made.' }
    }
    $projectRecord = Get-GitHubProject -Create -Link
    $project = $projectRecord.Project
    $fields = Ensure-ProjectSchema -ProjectId $project.id
    Set-ProjectReadme -ProjectId $project.id
    $setup = Assert-ProjectSetup -ProjectId $project.id
    $setup | ConvertTo-Json -Depth 4
    Ensure-GitHubLabels -Export $export
    $existing = Get-GitHubIssues
    $projectItems = Get-ProjectItems -ProjectId $project.id
    $projectItemsById = @{}
    foreach ($item in $projectItems) {
        if ($item.content.body -match '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=([0-9]+) -->') {
            $projectItemsById[$Matches[1]] = $item
        }
    }
    $issuesById = @{}
    foreach ($issue in $existing) {
        if ($issue.body -match '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=[0-9]+ -->') { $issuesById[$Matches[1]] = $issue }
    }
    $issueMap = @{}
    $previousById = @{}
    if ($previousExport) { foreach ($ticket in $previousExport.tickets) { $previousById[$ticket.identifier] = $ticket } }
    $mapPath = Join-Path $stateRoot 'github-map.json'
    $completedTickets = 0
    $completedComments = 0
    foreach ($ticket in $export.tickets) {
        $issue = $issuesById[$ticket.identifier]
        if (-not $issue) {
            $ownerLogin = $projectRecord.Repository.owner.login
            $assignees = Get-GitHubAssignees -Ticket $ticket -RepositoryOwner $ownerLogin
            $issueLabels = @(Get-LabelsForTicket -Ticket $ticket)
            $issuePayload = @{
                title = '[' + $ticket.identifier + '] ' + $ticket.task.title
                body = Format-IssueBody -Ticket $ticket
            }
            if ($issueLabels.Count -gt 0) { $issuePayload.labels = $issueLabels }
            if (@($assignees).Count -gt 0) { $issuePayload.assignees = @($assignees) }
            $issue = Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/issues') -Body $issuePayload
            $issuesById[$ticket.identifier] = $issue
        }
        $previousTicket = $previousById[$ticket.identifier]
        Sync-GitHubIssueBody -Ticket $ticket -Issue $issue -PreviousTicket $previousTicket
        $existingLabelKeys = @($issue.labels | ForEach-Object { [string]$_.name.ToLowerInvariant() })
        $missingLabels = @(Get-LabelsForTicket -Ticket $ticket | Where-Object { $_.ToLowerInvariant() -notin $existingLabelKeys })
        if ($missingLabels.Count -gt 0) {
            Invoke-GitHubRest -Method Post -Path ('repos/' + $Repository + '/issues/' + $issue.number + '/labels') -Body @{ labels = $missingLabels } | Out-Null
        }
        Ensure-GitHubAssignees -Ticket $ticket -Issue $issue -RepositoryOwner $projectRecord.Repository.owner.login
        $issueMap[$ticket.identifier] = [int]$issue.number
        Add-IssueToProject -Ticket $ticket -Issue $issue -Project $project -Fields $fields -ExistingItem $projectItemsById[$ticket.identifier]
        Add-GitHubComments -Ticket $ticket -IssueNumber $issue.number -PreviousTicket $previousTicket
        $issueMap | ConvertTo-Json | Set-Content -LiteralPath $mapPath -Encoding utf8
        $completedTickets++
        $completedComments += $ticket.comments.Count
        Write-Output ("Applied {0}/{1} tickets; {2} comments complete ({3})." -f $completedTickets, $export.ticketCount, $completedComments, $ticket.identifier)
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
        if ((@($sourceTicket.comments | ForEach-Object { "$($_.id):$($_.created):$($_.author.username):$($_.author.name):$($_.body)" } | Sort-Object) -join "`n") -cne
            (@($applied.comments | ForEach-Object { "$($_.id):$($_.created):$($_.author.username):$($_.author.name):$($_.body)" } | Sort-Object) -join "`n")) {
            throw "Comment content or evidence changed for $($sourceTicket.identifier) after Apply."
        }
        if ((@($sourceTicket.assignees.username | Sort-Object) -join '|') -cne (@($applied.assignees.username | Sort-Object) -join '|')) {
            throw "Assignees changed for $($sourceTicket.identifier) after Apply."
        }
        if ((Get-RelationSignature -Relations $sourceTicket.relations) -cne (Get-RelationSignature -Relations $applied.relations)) {
            throw "Relations changed for $($sourceTicket.identifier) after Apply."
        }
    }
    $projectRecord = Get-GitHubProject
    $project = $projectRecord.Project
    if (-not $projectRecord.IsLinked) { throw "GitHub Project '$ProjectTitle' is not linked to $Repository." }
    if ($project.id -ne $config.projectId) { throw 'Project configuration is not linked to the target repository.' }
    Assert-ProjectSetup -ProjectId $project.id | Out-Null
    $items = Get-ProjectItems -ProjectId $project.id
    $byIdentifier = @{}
    foreach ($item in $items) {
        if ($item.content.body -match '<!-- GNOME-WORLD:ID=(GNOME-[0-9]+);VIKUNJA-ID=([0-9]+) -->') { $byIdentifier[$Matches[1]] = $item }
    }
    if ($byIdentifier.Count -ne $export.ticketCount) {
        throw "Parity failed: expected $($export.ticketCount) tickets, found $($byIdentifier.Count)."
    }
    $verifiedTickets = 0
    foreach ($ticket in $export.tickets) {
        $item = $byIdentifier[$ticket.identifier]
        $expectedTitle = '[' + $ticket.identifier + '] ' + $ticket.task.title
        if (-not $item -or $item.content.title -cne $expectedTitle) { throw "Identifier/title mismatch for $($ticket.identifier)." }
        $expectedMarker = '<!-- GNOME-WORLD:ID=' + [regex]::Escape($ticket.identifier) + ';VIKUNJA-ID=' + [regex]::Escape([string]$ticket.id) + ' -->'
        if ($item.content.body -notmatch $expectedMarker) {
            throw "Vikunja identifier metadata mismatch for $($ticket.identifier)."
        }
        if (-not ([string]$item.content.body).EndsWith([string]$ticket.task.description)) {
            throw "Description mismatch for $($ticket.identifier)."
        }
        $observedLabels = @($item.content.labels.nodes | ForEach-Object { $_.name })
        $expectedLabels = @(Get-LabelsForTicket -Ticket $ticket | Sort-Object)
        $observedLabelKeys = @($observedLabels | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object)
        $expectedLabelKeys = @($expectedLabels | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object)
        # GitHub label names are case-insensitive; the issue body retains source casing.
        if (($observedLabelKeys -join '|') -cne ($expectedLabelKeys -join '|')) {
            throw "Label set mismatch for $($ticket.identifier)."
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
        $expectedAssignees = Get-GitHubAssignees -Ticket $ticket -RepositoryOwner $projectRecord.Repository.owner.login
        $observedAssignees = @($githubIssue.assignees | ForEach-Object { $_.login })
        if ((@($expectedAssignees | Sort-Object) -join '|') -cne (@($observedAssignees | Sort-Object) -join '|')) {
            throw "Assignee set mismatch for $($ticket.identifier)."
        }
        $difficulty = Get-Difficulty -Ticket $ticket
        if ($null -ne $difficulty) {
            $difficultyValue = $item.fieldValues.nodes | Where-Object { $_.field.name -eq 'GNOME Difficulty' } | Select-Object -First 1
            if (-not $difficultyValue -or $difficultyValue.number -ne $difficulty) { throw "Difficulty mismatch for $($ticket.identifier)." }
        }
        $verifiedFields = @{}
        foreach ($value in $item.fieldValues.nodes) {
            $fieldName = [string]$value.field.name
            if (-not $fieldName) { continue }
            $verifiedFields[$fieldName] = $value
            switch ($fieldName) {
                'GNOME Status' { if ($value.name -ne $ticket.status) { throw "Status mismatch for $($ticket.identifier)." } }
                'GNOME Priority' { if ($value.number -ne [double]$ticket.task.priority) { throw "Priority mismatch for $($ticket.identifier)." } }
                'Vikunja ID' { if ($value.text -ne [string]$ticket.id) { throw "Vikunja ID mismatch for $($ticket.identifier)." } }
            }
        }
        foreach ($requiredField in @('GNOME Status','GNOME Priority','Vikunja ID')) {
            if (-not $verifiedFields.ContainsKey($requiredField)) { throw "Project field '$requiredField' missing for $($ticket.identifier)." }
        }
        $verifiedTickets++
        if (($verifiedTickets % 10) -eq 0 -or $verifiedTickets -eq $export.ticketCount) {
            Write-Output ("Verified {0}/{1} tickets." -f $verifiedTickets, $export.ticketCount)
        }
    }
    $config.verified = $true
    $config | Add-Member -NotePropertyName verifiedAt -NotePropertyValue ([DateTimeOffset]::UtcNow.ToString('o')) -Force
    $config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $stateRoot 'github-project.json') -Encoding utf8
    Write-Output "Parity passed for $($export.ticketCount) tickets. The local Vikunja board remains intact; board-helper cutover is still required."
}
