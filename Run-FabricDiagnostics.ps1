<#
.SYNOPSIS
    Master orchestration script for Fabric workspace diagnostics and reporting.

.DESCRIPTION
    Runs the complete diagnostic pipeline, exports metrics, and generates a workspace inventory report.

.PARAMETER WorkspaceId
    The Fabric workspace ID to analyze. Required.

.PARAMETER ExportMetrics
    Deprecated parameter retained for backward compatibility.

.EXAMPLE
    .\Run-FabricDiagnostics.ps1 -WorkspaceId "808abe2c-6f0c-4c40-9979-2faa7316bfbe" -ExportMetrics

.NOTES
    Author: Fabric Diagnostics Toolkit
    Version: 1.0
    Requires: PowerShell 5.0+, Azure CLI, Fabric License
#>

param(
    [Parameter(Mandatory = $true, HelpMessage = "Fabric Workspace ID")]
    [string]$WorkspaceId,
    
    [Parameter(Mandatory = $false)]
    [switch]$ExportMetrics
)

function New-WorkspaceInventoryReportContent {
    param(
        [hashtable]$Metrics,
        [datetime]$GeneratedAt
    )

    function Convert-ToMarkdownSafeText {
        param([object]$Value)

        if ($null -eq $Value) {
            return "N/A"
        }

        return ([string]$Value).Replace("|", "\\|")
    }

    $itemTypeRows = @()
    foreach ($itemType in @($Metrics.Items.ByType | Sort-Object Type)) {
        $itemTypeRows += "| $(Convert-ToMarkdownSafeText $itemType.Type) | $($itemType.Count) |"
    }

    if ($itemTypeRows.Count -eq 0) {
        $itemTypeRows = @("| N/A | 0 |")
    }

    $artifactRows = @()
    foreach ($artifact in @($Metrics.ArtifactInventory.Artifacts | Sort-Object Type, Name)) {
        $artifactSizeMb = if ($null -ne $artifact.SizeMB) { [string]$artifact.SizeMB } else { "N/A" }
        $artifactRows += "| $(Convert-ToMarkdownSafeText $artifact.Type) | $(Convert-ToMarkdownSafeText $artifact.Name) | $artifactSizeMb | $($artifact.PermissionsTotal) |"
    }

    if ($artifactRows.Count -eq 0) {
        $artifactRows = @("| N/A | N/A | N/A | 0 |")
    }

    $lines = @(
        "# Workspace-Inventory-Report",
        "",
        "Generated: $($GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss'))",
        "",
        "## Workspace Summary",
        "",
        "- Workspace Name: $(Convert-ToMarkdownSafeText $Metrics.Workspace.Name)",
        "- Workspace ID: $(Convert-ToMarkdownSafeText $Metrics.Workspace.Id)",
        "- Region: $(Convert-ToMarkdownSafeText $Metrics.Workspace.Region)",
        "- Capacity Name: $(Convert-ToMarkdownSafeText $Metrics.Capacity.Name)",
        "- Capacity SKU: $(Convert-ToMarkdownSafeText $Metrics.Capacity.SKU)",
        "- Total Items: $($Metrics.Items.Total)",
        "- Total Artifacts: $($Metrics.ArtifactInventory.Total)",
        "- Workloads Enabled: $($Metrics.Workloads.Enabled)",
        "- Workloads Disabled: $($Metrics.Workloads.Disabled)",
        "- Workloads Total: $($Metrics.Workloads.Total)",
        "",
        "## Inventory by Type",
        "",
        "| Type | Count |",
        "|---|---:|"
    )

    $lines += $itemTypeRows

    $lines += @(
        "",
        "## Artifact Details",
        "",
        "| Type | Name | Size (MB) | Permissions |",
        "|---|---|---:|---:|"
    )

    $lines += $artifactRows

    return ($lines -join [Environment]::NewLine)
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  FABRIC WORKSPACE DIAGNOSTICS" -ForegroundColor Cyan
Write-Host "  Master Orchestration Script" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Verify required scripts exist
$requiredScripts = @(
    "Get-FabricWorkspaceMetrics.ps1"
)

foreach ($script in $requiredScripts) {
    $scriptPath = Join-Path $scriptDir $script
    if (-not (Test-Path $scriptPath)) {
        Write-Host "[ERROR] Required script not found: $script" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[SUCCESS] All required scripts found" -ForegroundColor Green
Write-Host ""

# Step 1: Collect Metrics
Write-Host "================================================" -ForegroundColor Yellow
Write-Host "Step 1: Collecting Workspace Metrics" -ForegroundColor Yellow
Write-Host "================================================" -ForegroundColor Yellow
Write-Host ""

$metricsScript = Join-Path $scriptDir "Get-FabricWorkspaceMetrics.ps1"
$metrics = & $metricsScript -WorkspaceId $WorkspaceId

if (-not $metrics) {
    Write-Host "[ERROR] Failed to collect metrics" -ForegroundColor Red
    exit 1
}

Write-Host "[SUCCESS] Metrics collected successfully" -ForegroundColor Green
Write-Host ""

# Step 2: Export results to timestamped folder
Write-Host "================================================" -ForegroundColor Yellow
Write-Host "Step 2: Exporting Results" -ForegroundColor Yellow
Write-Host "================================================" -ForegroundColor Yellow
Write-Host ""

$runTimestamp = Get-Date
$resultsFolder = Join-Path $scriptDir "results"
$resultsYearFolder = Join-Path $resultsFolder ($runTimestamp.ToString('yyyy'))
$resultsMonthFolder = Join-Path $resultsYearFolder ($runTimestamp.ToString('MM'))
$resultsRunFolder = Join-Path $resultsMonthFolder ($runTimestamp.ToString('ddHH-mm'))

if (-not (Test-Path $resultsRunFolder)) {
    New-Item -ItemType Directory -Path $resultsRunFolder -Force | Out-Null
}

$metricsFile = Join-Path $resultsRunFolder "workspace-metrics-$($runTimestamp.ToString('yyyyMMdd-HHmmss')).json"
$reportFile = Join-Path $resultsRunFolder "Workspace-Inventory-Report.md"

$metrics | ConvertTo-Json -Depth 10 | Out-File -FilePath $metricsFile -Encoding UTF8

$reportContent = New-WorkspaceInventoryReportContent -Metrics $metrics -GeneratedAt $runTimestamp
$reportContent | Out-File -FilePath $reportFile -Encoding UTF8

Write-Host "[SUCCESS] Metrics exported to: $metricsFile" -ForegroundColor Green
Write-Host "[SUCCESS] Markdown report generated: $reportFile" -ForegroundColor Green
Write-Host ""

# Step 3: Display Summary
Write-Host "============================================================" -ForegroundColor Green
Write-Host "Diagnostics Complete!" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host ""
Write-Host "[SUMMARY] Workspace Diagnostics Results:" -ForegroundColor Cyan
Write-Host "  Workspace: $($metrics.Workspace.Name)"
Write-Host "  Total Items: $($metrics.Items.Total)"
Write-Host "  Capacity: $($metrics.Capacity.Name)"
Write-Host "  SKU: $($metrics.Capacity.SKU)"
Write-Host ""

Write-Host "[INFO] Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Review the Workspace-Inventory-Report.md file"
Write-Host "  2. Use metrics for analysis and planning"
Write-Host "  3. Track capacity utilization trends"
Write-Host ""

Write-Host "============================================================" -ForegroundColor Cyan
