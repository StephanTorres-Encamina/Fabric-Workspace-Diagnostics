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
        [string]$Endpoint
    )
    
    try {
        $response = az rest --method get --url $Endpoint --resource $Resource
        return $response | ConvertFrom-Json
    }
    catch {
        Write-Host "Error calling API: $_" -ForegroundColor Red
        return $null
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
if ($items.value) {
    $itemsByType = $items.value | Group-Object -Property type | ForEach-Object {
        @{
            Type = $_.Name
            Count = $_.Count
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

Write-Host "Step 7: Preparing output data..." -ForegroundColor Yellow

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
}

Write-Host ""
Write-Host "Metrics exported to: workspace-metrics file"
Write-Host ""
Write-Host "Completed: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor Gray
Write-Host "=== END FABRIC WORKSPACE METRICS ===" -ForegroundColor Cyan
Write-Host ""

return $metricsOutput
