# Quick Reference - Fabric Diagnostics Toolkit

## Essential Commands

### 🚀 Start Here (Recommended)
```powershell
# Interactive mode: authenticate, select workspace(s), run diagnostics
cd C:\Fabric-Workspace-Diagnostics
.\Initialize-FabricEnvironment.ps1
```

---

## Selection Options

When prompted to enter workspace number(s):

### Single Workspace
```
Enter workspace number(s) to analyze: 1
```
Analyzes: WS-DataDriven-DEV

### Multiple Workspaces
```
Enter workspace number(s) to analyze: 1,3,5
```
Analyzes: workspaces 1, 3, and 5 (comma-separated, no spaces)

### All Workspaces
```
Enter workspace number(s) to analyze: all
```
or
```
Enter workspace number(s) to analyze: *
```
Analyzes: All available workspaces in your tenant

### Quit
```
Enter workspace number(s) to analyze: q
```
Exits without running diagnostics

---

## Advanced Options

### With Specific Tenant
```powershell
.\Initialize-FabricEnvironment.ps1 -TenantId "your-tenant-id"
```
Useful if you have multiple tenants and want to target a specific one.

### Direct Diagnostics (If You Know Workspace ID)
```powershell
# Skip initialization, run diagnostics directly
.\Run-FabricDiagnostics.ps1 -WorkspaceId "workspace-id"
```
Use when you already know the workspace ID and don't need interactive selection.

---

### Check Current Account
```powershell
az account show
```

### Logout & Re-authenticate
```powershell
az logout
.\Initialize-FabricEnvironment.ps1
```

### List Tenants You Have Access To
```powershell
az account list --output table
```

---

## Manual Fabric API Queries

### List All Workspaces
```powershell
az rest --method get --url "https://api.fabric.microsoft.com/v1/workspaces" `
    --resource "https://api.fabric.microsoft.com" | ConvertFrom-Json | Select-Object -ExpandProperty value
```

### List All Capacities
```powershell
az rest --method get --url "https://api.powerbi.com/v1.0/myorg/admin/capacities" `
    --resource "https://analysis.windows.net/powerbi/api" | ConvertFrom-Json | Select-Object -ExpandProperty value
```

### Get Workspace Details
```powershell
$workspaceId = "8eaf858a-82a5-4403-ab49-41808dd844b2"
az rest --method get `
    --url "https://api.fabric.microsoft.com/v1/workspaces/$workspaceId" `
    --resource "https://api.fabric.microsoft.com"
```

### List Workspace Items
```powershell
$workspaceId = "8eaf858a-82a5-4403-ab49-41808dd844b2"
az rest --method get `
    --url "https://api.fabric.microsoft.com/v1/workspaces/$workspaceId/items" `
    --resource "https://api.fabric.microsoft.com"
```
---

## Output Files

Generated after running diagnostics:

Output folder structure per run:

```text
results/yyyy/MM/ddHH-mm/
```

Note: `ddHH-mm` is used because `:` is not valid in Windows folder names.

| File Pattern | Contains |
|---|---|
| results/yyyy/MM/ddHH-mm/workspace-metrics-YYYYMMDD-HHMMSS.json | Raw metrics data |
| results/yyyy/MM/ddHH-mm/Workspace-Inventory-Report.md | Workspace inventory summary and artifact details |

---

## Workspace & Capacity Discovery

Instead of memorizing IDs, use the interactive mode which automatically discovers and lists all available resources:

```powershell
# Displays all capacities and workspaces available in your tenant
.\Initialize-FabricEnvironment.ps1
```

---

## Key Metrics Guide

### Memory Utilization Status
- 🟢 **<60%**: Healthy, optimal headroom
- 🟡 **60-75%**: Caution, monitor growth
- 🔴 **>75%**: Alert, plan optimization/upgrade

### Storage Utilization Status
- 🟢 **<50%**: Healthy, optimal
- 🟡 **50-70%**: Monitor, plan archival
- 🔴 **>70%**: Alert, implement archival

### User Load Status
- 🟢 **<10% of quota**: Healthy
- 🟡 **10-25% of quota**: Monitor
- 🔴 **>25% of quota**: Plan scaling

---

## Common Workflows

### Weekly Diagnostics
```powershell
# 1. Run diagnostics on both capacities
.\Run-FabricDiagnostics.ps1 -WorkspaceId "ecbaa340-d038-4f47-be64-7d67d320661a"
.\Run-FabricDiagnostics.ps1 -WorkspaceId "808abe2c-6f0c-4c40-9979-2faa7316bfbe"

# 2. Review latest run folders
Get-ChildItem .\results -Recurse -Directory | Sort-Object LastWriteTime -Descending | Select-Object -First 2 FullName

# 3. Review the generated inventory report per run
Get-ChildItem .\results -Recurse -Filter Workspace-Inventory-Report.md |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1 FullName

# 4. Share report with stakeholders
Copy-Item (Get-ChildItem .\results -Recurse -Filter Workspace-Inventory-Report.md |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1).FullName "\\shared-drive\Fabric-Reports\"
```

### Monitor for Growth Issues
```powershell
# Step 1: Get latest metrics
$latestMetrics = Get-ChildItem .\results -Recurse -Filter workspace-metrics-*.json |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1
$metrics = Get-Content $latestMetrics.FullName | ConvertFrom-Json

# Step 2: Check DEV capacity memory (if >70%, escalate)
$workspaceName = $metrics.Workspace.Name
if ($workspaceName -like "*DEV*") {
    Write-Host "DEV workspace detected: $workspaceName" -ForegroundColor Yellow
}

# Capacity.MemoryUsedPercent is not available in current output schema.
# Keep manual tracking from the generated reports or extend collector if needed.
if ($null -ne $metrics.Capacity -and $workspaceName -like "*DEV*") {
    Write-Host "ALERT: DEV capacity approaching limit!" -ForegroundColor Red
}

# Step 3: Check storage growth
$storageGB = $metrics.Items.Total / 1000  # Rough estimate
if ($storageGB -gt 70) {
    Write-Host "ACTION: Archive old workspaces to reduce storage" -ForegroundColor Yellow
}
```

### Archive Old Workspaces
```powershell
# List workspaces to archive (manual step - identify inactive ones)
# Then disable/delete via Fabric Admin Portal:
# https://app.fabric.microsoft.com/admin/capacities

# After archival, re-run diagnostics to confirm impact
.\Run-FabricDiagnostics.ps1 -WorkspaceId "ecbaa340-d038-4f47-be64-7d67d320661a"
```

---

## Troubleshooting Checklist

- [ ] Azure CLI installed (`az --version`)
- [ ] Authenticated (`az account show`)
- [ ] Fabric API accessible (`az rest --method get --url "https://api.fabric.microsoft.com/v1/admin/capacities"`)
- [ ] Scripts in C:\Fabric-Workspace-Diagnostics\
- [ ] ExecutionPolicy allows scripts (`Get-ExecutionPolicy`)
- [ ] Workspace ID is valid (copy-paste from Fabric Admin)

---

**Last Updated:** May 15, 2026  
**Version:** 1.0  
