<#
.SYNOPSIS
    Master orchestration script for Fabric workspace diagnostics and reporting.

.DESCRIPTION
    Runs the complete diagnostic pipeline and generates integrated report.

.PARAMETER WorkspaceId
    The Fabric workspace ID to analyze. Required.

.PARAMETER ExportMetrics
    If set, exports raw metrics as JSON alongside the HTML report.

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

# Step 2: Export Metrics (optional)
if ($ExportMetrics) {
    Write-Host "================================================" -ForegroundColor Yellow
    Write-Host "Step 2: Exporting Raw Metrics" -ForegroundColor Yellow
    Write-Host "================================================" -ForegroundColor Yellow
    Write-Host ""
    
    $metricsFile = Join-Path $scriptDir "workspace-metrics-$(Get-Date -Format 'yyyyMMdd-HHmmss').json"
    $metrics | ConvertTo-Json -Depth 10 | Out-File $metricsFile
    
    Write-Host "[SUCCESS] Metrics exported to: $metricsFile" -ForegroundColor Green
    Write-Host ""
}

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
Write-Host "  1. Review the Integrated-Capacity-Report.md"
Write-Host "  2. Use metrics for analysis and planning"
Write-Host "  3. Track capacity utilization trends"
Write-Host ""

Write-Host "============================================================" -ForegroundColor Cyan
