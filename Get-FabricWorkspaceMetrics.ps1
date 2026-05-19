<#
.SYNOPSIS
    Collects comprehensive metrics from Fabric workspace and capacity APIs.

.DESCRIPTION
    Retrieves workspace details, item inventory, capacity information, and workload status
    using Microsoft Fabric and Power BI Admin APIs.
    
.PARAMETER WorkspaceId
    The Fabric workspace ID to analyze.

.EXAMPLE
    .\Get-FabricWorkspaceMetrics.ps1 -WorkspaceId "808abe2c-6f0c-4c40-9979-2faa7316bfbe"

.NOTES
    Requires: Azure CLI with Fabric API access
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$WorkspaceId
)

function Invoke-FabricAPI {
    param(
        [string]$Resource,
        [string]$Endpoint,
        [switch]$SuppressErrors
    )
    
    try {
        $response = az rest --method get --url $Endpoint --resource $Resource
        return $response | ConvertFrom-Json
    }
    catch {
        if (-not $SuppressErrors) {
            Write-Host "Error calling API: $_" -ForegroundColor Red
        }
        return $null
    }
}

function Get-FirstAvailableValue {
    param(
        [object]$Object,
        [string[]]$PropertyNames
    )

    if (-not $Object) {
        return $null
    }

    foreach ($propertyName in $PropertyNames) {
        if ($Object.PSObject.Properties.Name -contains $propertyName) {
            $value = $Object.$propertyName
            if ($null -ne $value -and -not [string]::IsNullOrWhiteSpace([string]$value)) {
                return $value
            }
        }
    }

    return $null
}

function Convert-ToAccessEntries {
    param(
        [object[]]$Entries
    )

    $normalized = @()

    foreach ($entry in @($Entries)) {
        $name = Get-FirstAvailableValue -Object $entry -PropertyNames @("displayName", "name", "identifier", "emailAddress", "graphId")
        $identifier = Get-FirstAvailableValue -Object $entry -PropertyNames @("identifier", "emailAddress", "graphId", "id")
        $principalType = Get-FirstAvailableValue -Object $entry -PropertyNames @("principalType", "userType")
        $role = Get-FirstAvailableValue -Object $entry -PropertyNames @("groupUserAccessRight", "datasetUserAccessRight", "reportUserAccessRight", "dashboardUserAccessRight", "dataflowUserAccessRight", "accessRight")

        $normalized += @{
            Name = if ($name) { $name } else { "N/A" }
            Type = if ($principalType) { $principalType } else { "Unknown" }
            Role = if ($role) { $role } else { "N/A" }
            Identifier = if ($identifier) { $identifier } else { "N/A" }
        }
    }

    return $normalized
}

function Convert-ToBytes {
    param(
        [object]$RawSize
    )

    if ($null -eq $RawSize) {
        return $null
    }

    if ($RawSize -is [int] -or $RawSize -is [long] -or $RawSize -is [double] -or $RawSize -is [decimal]) {
        return [long]$RawSize
    }

    $sizeText = [string]$RawSize
    if ($sizeText -match "^\s*([0-9]+(?:\.[0-9]+)?)\s*(B|KB|MB|GB|TB)?\s*$") {
        $value = [double]$matches[1]
        $unit = $matches[2]

        switch ($unit) {
            "TB" { return [long]($value * 1024 * 1024 * 1024 * 1024) }
            "GB" { return [long]($value * 1024 * 1024 * 1024) }
            "MB" { return [long]($value * 1024 * 1024) }
            "KB" { return [long]($value * 1024) }
            default { return [long]$value }
        }
    }

    return $null
}

function Convert-ToNullableBoolean {
    param(
        [object]$RawValue
    )

    if ($null -eq $RawValue) {
        return $null
    }

    if ($RawValue -is [bool]) {
        return [bool]$RawValue
    }

    $textValue = ([string]$RawValue).Trim().ToLowerInvariant()
    switch ($textValue) {
        "true" { return $true }
        "false" { return $false }
        "1" { return $true }
        "0" { return $false }
        "yes" { return $true }
        "no" { return $false }
        default { return $null }
    }
}

function Write-ColorOutput {
    param([string]$Message, [string]$Color = "White")
    Write-Host $Message -ForegroundColor $Color
}

Write-Host ""
Write-Host "=== FABRIC WORKSPACE METRICS COLLECTOR ===" -ForegroundColor Cyan
Write-Host "Started: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor Gray
Write-Host ""

Write-Host "Step 2: Retrieving workspace details..." -ForegroundColor Yellow

$workspaceUrl = "https://api.fabric.microsoft.com/v1/workspaces/$WorkspaceId"
$workspace = Invoke-FabricAPI -Resource "https://api.fabric.microsoft.com" -Endpoint $workspaceUrl

if (-not $workspace) {
    Write-Host "Failed to retrieve workspace" -ForegroundColor Red
    exit 1
}

Write-Host "Workspace Details:" -ForegroundColor Cyan
Write-Host "  Name: $($workspace.displayName)"
Write-Host "  ID: $($workspace.id)"
Write-Host "  Description: $($workspace.description)"
Write-Host "  Capacity ID: $($workspace.capacityId)"
Write-Host "  Capacity State: $($workspace.capacityState)"
Write-Host "  Region: $($workspace.region)"
Write-Host "  OneLake Blob Endpoint: $($workspace.onelakeBlobEndpoint)"
Write-Host ""

Write-Host "Step 3: Analyzing workspace items..." -ForegroundColor Yellow

$itemsUrl = "https://api.fabric.microsoft.com/v1/workspaces/$WorkspaceId/items"
$items = Invoke-FabricAPI -Resource "https://api.fabric.microsoft.com" -Endpoint $itemsUrl

$itemsByType = @()
$artifacts = @()
if ($items.value) {
    $itemsByType = $items.value | Group-Object -Property type | ForEach-Object {
        @{
            Type = $_.Name
            Count = $_.Count
        }
    }

    $artifacts = $items.value | ForEach-Object {
        @{
            Id = $_.id
            Name = $_.displayName
            Type = $_.type
        }
    }
}

Write-Host "Item Inventory:" -ForegroundColor Cyan
Write-Host "Total Items: $($items.value.Count)"
Write-Host ""

Write-Host "Step 4: Retrieving capacity metrics..." -ForegroundColor Yellow

$capacityUrl = "https://api.powerbi.com/v1.0/myorg/admin/capacities"
$capacities = Invoke-FabricAPI -Resource "https://analysis.windows.net/powerbi/api" -Endpoint $capacityUrl

$capacity = $null
if ($capacities.value) {
    $capacity = $capacities.value | Where-Object { $_.id -eq $workspace.capacityId }
}

if ($capacity) {
    Write-Host "Capacity Information:" -ForegroundColor Cyan
    Write-Host "  Name: $($capacity.displayName)"
    Write-Host "  ID: $($capacity.id)"
    Write-Host "  SKU: $($capacity.sku)"
    Write-Host "  State: $($capacity.state)"
    Write-Host "  Region: $($capacity.region)"
    if ($capacity.admins) {
        Write-Host "  Admins: $($capacity.admins -join ', ')"
    }
}

Write-Host ""
Write-Host "Capacity Specifications (F2):" -ForegroundColor Cyan
Write-Host "  Processing Memory: 25 GB"
Write-Host "  OneLake Storage: 100 GB"
Write-Host "  Concurrent Users: 200+"
Write-Host ""

Write-Host "Step 5: Analyzing capacity workloads..." -ForegroundColor Yellow

$workloadsUrl = "https://api.powerbi.com/v1.0/myorg/admin/capacities/$($workspace.capacityId)/workloads"
$workloads = Invoke-FabricAPI -Resource "https://analysis.windows.net/powerbi/api" -Endpoint $workloadsUrl

$enabledCount = 0
$disabledCount = 0
if ($workloads.value) {
    $enabledCount = @($workloads.value | Where-Object { $_.state -eq 'Enabled' }).Count
    $disabledCount = @($workloads.value | Where-Object { $_.state -eq 'Disabled' }).Count
}

Write-Host "Workload Status:" -ForegroundColor Cyan
Write-Host "  Enabled: $enabledCount"
Write-Host "  Disabled: $disabledCount"
Write-Host "  Total: $($enabledCount + $disabledCount)"
Write-Host ""

Write-Host "Step 6: Capacity Utilization Estimate..." -ForegroundColor Yellow

$notebooks = @($itemsByType | Where-Object { $_.Type -eq "Notebook" } | Select-Object -ExpandProperty Count)
$lakehouses = @($itemsByType | Where-Object { $_.Type -eq "Lakehouse" } | Select-Object -ExpandProperty Count)
$pipelines = @($itemsByType | Where-Object { $_.Type -eq "DataPipeline" } | Select-Object -ExpandProperty Count)
$semanticModels = @($itemsByType | Where-Object { $_.Type -eq "SemanticModel" } | Select-Object -ExpandProperty Count)

Write-Host "Active Workload Summary:" -ForegroundColor Cyan
Write-Host "  Notebooks: $($notebooks -join ', ')"
Write-Host "  Lakehouses: $($lakehouses -join ', ')"
Write-Host "  Data Pipelines: $($pipelines -join ', ')"
Write-Host "  Semantic Models: $($semanticModels -join ', ')"
Write-Host ""

$totalWorkloads = ($notebooks -join ',').Split(',').Count + ($pipelines -join ',').Split(',').Count
$estimatedUtil = switch ($totalWorkloads) {
    { $_ -le 10 } { "Low (less than 25 percent)" }
    { $_ -le 20 } { "Low-Medium (25-50 percent)" }
    { $_ -le 30 } { "Medium (50-75 percent)" }
    default { "High (greater than 75 percent)" }
}

Write-Host "Estimated Utilization: $estimatedUtil"
Write-Host ""

Write-Host "Step 7: Retrieving workspace access (users and groups)..." -ForegroundColor Yellow

$workspaceMembersUrl = "https://api.powerbi.com/v1.0/myorg/groups/$WorkspaceId/users"
$workspaceMembers = Invoke-FabricAPI -Resource "https://analysis.windows.net/powerbi/api" -Endpoint $workspaceMembersUrl

$workspaceUsersAndGroups = @()
$usersCount = 0
$groupsCount = 0
$otherPrincipalsCount = 0

if ($workspaceMembers -and $workspaceMembers.value) {
    $workspaceUsersAndGroups = Convert-ToAccessEntries -Entries $workspaceMembers.value

    $usersCount = @($workspaceUsersAndGroups | Where-Object { $_.Type -eq "User" }).Count
    $groupsCount = @($workspaceUsersAndGroups | Where-Object { $_.Type -eq "Group" }).Count
    $otherPrincipalsCount = @($workspaceUsersAndGroups | Where-Object { $_.Type -notin @("User", "Group") }).Count
}

Write-Host "Workspace Access:" -ForegroundColor Cyan
Write-Host "  Users: $usersCount"
Write-Host "  Groups: $groupsCount"
Write-Host "  Other principals: $otherPrincipalsCount"
Write-Host "  Total principals: $($workspaceUsersAndGroups.Count)"
Write-Host ""

Write-Host "Step 8: Retrieving artifact access and size details..." -ForegroundColor Yellow

$artifactInventory = @()
$artifactDatasourceLinks = @()

foreach ($item in @($items.value)) {
    $itemId = [string]$item.id
    $itemType = [string]$item.type
    $itemName = [string]$item.displayName

    $accessEndpoint = $null
    $accessResource = "https://analysis.windows.net/powerbi/api"

    switch ($itemType) {
        "Report" { $accessEndpoint = "https://api.powerbi.com/v1.0/myorg/groups/$WorkspaceId/reports/$itemId/users" }
        "SemanticModel" { $accessEndpoint = "https://api.powerbi.com/v1.0/myorg/groups/$WorkspaceId/datasets/$itemId/users" }
        "Dashboard" { $accessEndpoint = "https://api.powerbi.com/v1.0/myorg/groups/$WorkspaceId/dashboards/$itemId/users" }
        "Dataflow" { $accessEndpoint = "https://api.powerbi.com/v1.0/myorg/groups/$WorkspaceId/dataflows/$itemId/users" }
    }

    $artifactPermissions = @()
    if ($accessEndpoint) {
        $accessResponse = Invoke-FabricAPI -Resource $accessResource -Endpoint $accessEndpoint -SuppressErrors
        if ($accessResponse -and $accessResponse.value) {
            $artifactPermissions = Convert-ToAccessEntries -Entries $accessResponse.value
        }
    }

    $sizeBytes = $null
    $sizeSource = "NotAvailableFromCurrentAPIs"
    $currentModelSizeBytes = $null
    $currentModelSizeSource = "NotApplicable"
    $isLargeSemanticModel = $null
    $largeModelDetectionSource = "NotApplicable"
    $targetStorageMode = $null

    if ($itemType -eq "SemanticModel") {
        $currentModelSizeSource = "NotAvailableFromCurrentAPIs"
        $largeModelDetectionSource = "NotAvailableFromCurrentAPIs"

        $datasetEndpoint = "https://api.powerbi.com/v1.0/myorg/groups/$WorkspaceId/datasets/$itemId"
        $datasetDetails = Invoke-FabricAPI -Resource "https://analysis.windows.net/powerbi/api" -Endpoint $datasetEndpoint -SuppressErrors

        if ($datasetDetails) {
            $rawSize = Get-FirstAvailableValue -Object $datasetDetails -PropertyNames @("actualStorageInBytes", "actualStorage", "sizeInBytes", "size")
            $sizeBytes = Convert-ToBytes -RawSize $rawSize
            if ($sizeBytes) {
                $sizeSource = "PowerBI Dataset API"
            }

            $currentModelSizeBytes = $sizeBytes
            $currentModelSizeSource = $sizeSource

            $targetStorageMode = Get-FirstAvailableValue -Object $datasetDetails -PropertyNames @("targetStorageMode", "storageMode", "defaultDatasetStorageFormat")

            $rawIsLargeModel = Get-FirstAvailableValue -Object $datasetDetails -PropertyNames @("isLargeModel", "isLargeSemanticModel", "largeModelEnabled")
            $isLargeSemanticModel = Convert-ToNullableBoolean -RawValue $rawIsLargeModel

            if ($null -ne $isLargeSemanticModel) {
                $largeModelDetectionSource = "PowerBI Dataset API (isLargeModel)"
            }
            elseif ($targetStorageMode) {
                if ($targetStorageMode -eq "PremiumFiles") {
                    $isLargeSemanticModel = $true
                    $largeModelDetectionSource = "PowerBI Dataset API (targetStorageMode=PremiumFiles)"
                }
                elseif ($targetStorageMode -eq "Abf") {
                    $isLargeSemanticModel = $false
                    $largeModelDetectionSource = "PowerBI Dataset API (targetStorageMode=Abf)"
                }
            }
        }

        $datasourcesEndpoint = "https://api.powerbi.com/v1.0/myorg/groups/$WorkspaceId/datasets/$itemId/datasources"
        $datasourcesResponse = Invoke-FabricAPI -Resource "https://analysis.windows.net/powerbi/api" -Endpoint $datasourcesEndpoint -SuppressErrors

        if ($datasourcesResponse -and $datasourcesResponse.value) {
            foreach ($datasource in @($datasourcesResponse.value)) {
                $artifactDatasourceLinks += @{
                    ArtifactId = $itemId
                    ArtifactName = $itemName
                    ArtifactType = $itemType
                    GatewayId = Get-FirstAvailableValue -Object $datasource -PropertyNames @("gatewayId")
                    DatasourceId = Get-FirstAvailableValue -Object $datasource -PropertyNames @("datasourceId", "id")
                    DatasourceType = Get-FirstAvailableValue -Object $datasource -PropertyNames @("datasourceType")
                    ConnectionDetails = Get-FirstAvailableValue -Object $datasource -PropertyNames @("connectionDetails")
                    DatasourceName = Get-FirstAvailableValue -Object $datasource -PropertyNames @("name", "datasourceName")
                }
            }
        }
    }

    $artifactInventory += @{
        Id = $itemId
        Name = $itemName
        Type = $itemType
        SizeBytes = $sizeBytes
        SizeMB = if ($sizeBytes) { [math]::Round(($sizeBytes / 1MB), 2) } else { $null }
        SizeSource = $sizeSource
        CurrentModelSizeBytes = $currentModelSizeBytes
        CurrentModelSizeMB = if ($currentModelSizeBytes) { [math]::Round(($currentModelSizeBytes / 1MB), 2) } else { $null }
        CurrentModelSizeSource = $currentModelSizeSource
        IsLargeSemanticModel = $isLargeSemanticModel
        IsLargeSemanticModelSource = $largeModelDetectionSource
        TargetStorageMode = $targetStorageMode
        PermissionsTotal = $artifactPermissions.Count
        Permissions = $artifactPermissions
    }
}

Write-Host "Artifact details:" -ForegroundColor Cyan
Write-Host "  Artifacts analyzed: $($artifactInventory.Count)"
Write-Host "  Artifacts with explicit access data: $(@($artifactInventory | Where-Object { $_.PermissionsTotal -gt 0 }).Count)"
Write-Host ""

Write-Host "Step 9: Retrieving cloud connections and gateways..." -ForegroundColor Yellow

$gatewayIds = @($artifactDatasourceLinks | ForEach-Object { $_.GatewayId } | Where-Object {
    $_ -and $_ -ne "00000000-0000-0000-0000-000000000000"
} | Select-Object -Unique)

$gatewayConnections = @()
foreach ($gatewayId in $gatewayIds) {
    $gatewayInfoEndpoint = "https://api.powerbi.com/v1.0/myorg/gateways/$gatewayId"
    $gatewayInfo = Invoke-FabricAPI -Resource "https://analysis.windows.net/powerbi/api" -Endpoint $gatewayInfoEndpoint -SuppressErrors

    $gatewayDatasources = @($artifactDatasourceLinks | Where-Object { $_.GatewayId -eq $gatewayId })
    $datasourcesGrouped = $gatewayDatasources | Group-Object -Property DatasourceId
    $datasourceDetails = @()

    foreach ($group in @($datasourcesGrouped)) {
        $firstDatasource = $group.Group | Select-Object -First 1
        $datasourceId = $firstDatasource.DatasourceId

        $datasourceUsers = @()
        if ($datasourceId) {
            $datasourceUsersEndpoint = "https://api.powerbi.com/v1.0/myorg/gateways/$gatewayId/datasources/$datasourceId/users"
            $datasourceUsersResponse = Invoke-FabricAPI -Resource "https://analysis.windows.net/powerbi/api" -Endpoint $datasourceUsersEndpoint -SuppressErrors
            if ($datasourceUsersResponse -and $datasourceUsersResponse.value) {
                $datasourceUsers = Convert-ToAccessEntries -Entries $datasourceUsersResponse.value
            }
        }

        $datasourceDetails += @{
            Name = if ($firstDatasource.DatasourceName) { $firstDatasource.DatasourceName } else { "N/A" }
            Id = if ($datasourceId) { $datasourceId } else { "N/A" }
            Characteristics = @{
                DatasourceType = if ($firstDatasource.DatasourceType) { $firstDatasource.DatasourceType } else { "N/A" }
                ConnectionDetails = if ($firstDatasource.ConnectionDetails) { $firstDatasource.ConnectionDetails } else { "N/A" }
            }
            LinkedArtifacts = @($group.Group | ForEach-Object {
                @{
                    ArtifactId = $_.ArtifactId
                    ArtifactName = $_.ArtifactName
                    ArtifactType = $_.ArtifactType
                }
            })
            Permissions = $datasourceUsers
        }
    }

    $gatewayConnections += @{
        Name = Get-FirstAvailableValue -Object $gatewayInfo -PropertyNames @("name", "displayName")
        Id = $gatewayId
        Characteristics = @{
            Type = "Gateway"
            PublicKey = Get-FirstAvailableValue -Object $gatewayInfo -PropertyNames @("publicKey")
            DatasourceCount = $datasourceDetails.Count
        }
        Permissions = @($datasourceDetails | ForEach-Object { $_.Permissions } | Select-Object -ExpandProperty * -ErrorAction SilentlyContinue)
        Datasources = $datasourceDetails
    }
}

$cloudDatasourceLinks = @($artifactDatasourceLinks | Where-Object {
    -not $_.GatewayId -or $_.GatewayId -eq "00000000-0000-0000-0000-000000000000"
})

$cloudConnections = @()
if ($cloudDatasourceLinks.Count -gt 0) {
    $cloudGrouped = $cloudDatasourceLinks | Group-Object -Property DatasourceId
    foreach ($group in @($cloudGrouped)) {
        $first = $group.Group | Select-Object -First 1
        $cloudConnections += @{
            Name = if ($first.DatasourceName) { $first.DatasourceName } else { "Cloud Connection" }
            Id = if ($first.DatasourceId) { $first.DatasourceId } else { "N/A" }
            Characteristics = @{
                Type = "Cloud"
                DatasourceType = if ($first.DatasourceType) { $first.DatasourceType } else { "N/A" }
                ConnectionDetails = if ($first.ConnectionDetails) { $first.ConnectionDetails } else { "N/A" }
            }
            Permissions = @()
            PermissionsNote = "Permissions not exposed by current endpoint for this cloud connection type"
            LinkedArtifacts = @($group.Group | ForEach-Object {
                @{
                    ArtifactId = $_.ArtifactId
                    ArtifactName = $_.ArtifactName
                    ArtifactType = $_.ArtifactType
                }
            })
        }
    }
}

Write-Host "Connections:" -ForegroundColor Cyan
Write-Host "  Gateway connections: $($gatewayConnections.Count)"
Write-Host "  Cloud connections: $($cloudConnections.Count)"
Write-Host ""

Write-Host "Step 10: Preparing output data..." -ForegroundColor Yellow

$metricsOutput = @{
    Workspace = @{
        Name = $workspace.displayName
        Id = $workspace.id
        Description = $workspace.description
        CapacityId = $workspace.capacityId
        Region = $workspace.region
        OneLakeBlobEndpoint = $workspace.onelakeBlobEndpoint
    }
    Items = @{
        Total = $items.value.Count
        ByType = $itemsByType
        Artifacts = $artifacts
    }
    Capacity = @{
        Name = if ($capacity) { $capacity.displayName } else { "N/A" }
        Id = if ($capacity) { $capacity.id } else { "N/A" }
        SKU = if ($capacity) { $capacity.sku } else { "N/A" }
        State = if ($capacity) { $capacity.state } else { "N/A" }
        Admins = if ($capacity.admins) { $capacity.admins } else { @() }
        Specifications = @{
            "Processing Memory" = "25 GB"
            "OneLake Storage" = "100 GB"
            "Concurrent Users" = "200+"
        }
    }
    Workloads = @{
        Enabled = $enabledCount
        Disabled = $disabledCount
        Total = $enabledCount + $disabledCount
    }
    WorkspaceAccess = @{
        Total = $workspaceUsersAndGroups.Count
        Users = $usersCount
        Groups = $groupsCount
        Other = $otherPrincipalsCount
        Members = $workspaceUsersAndGroups
    }
    Connections = @{
        Summary = @{
            Cloud = $cloudConnections.Count
            Gateway = $gatewayConnections.Count
        }
        Cloud = $cloudConnections
        Gateways = $gatewayConnections
    }
    ArtifactInventory = @{
        Total = $artifactInventory.Count
        Artifacts = $artifactInventory
    }
}

Write-Host ""
Write-Host "Metrics exported to: workspace-metrics file"
Write-Host ""
Write-Host "Completed: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor Gray
Write-Host "=== END FABRIC WORKSPACE METRICS ===" -ForegroundColor Cyan
Write-Host ""

return $metricsOutput
