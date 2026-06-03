# Fabric Workspace Diagnostics Toolkit

**ENCAMINA - Fabric Capacity Monitoring & Reporting**

---

## Quick Start

### Method 1: Interactive Mode (Recommended)

Start with automated tenant login and workspace selection:

```powershell
cd C:\Fabric-Workspace-Diagnostics

# Run interactive initialization and diagnostics
.\Initialize-FabricEnvironment.ps1
```

The script will:
1. Authenticate to your Azure tenant
2. List all available Fabric capacities
3. List all available workspaces
4. Let you select a workspace
5. Run diagnostics automatically

### Method 2: Direct Mode

Run diagnostics on a specific workspace with its ID:

```powershell
.\Run-FabricDiagnostics.ps1 -WorkspaceId "8eaf858a-82a5-4403-ab49-41808dd844b2"
```

### Method 3: Specify Tenant

If you have multiple tenants, specify the tenant ID:

```powershell
.\Initialize-FabricEnvironment.ps1 -TenantId "3ab8e5de-72c5-4188-b830-182a67aaed43"
```

---

## Prerequisites

1. **Azure CLI** installed and updated
   ```powershell
   # Install via WinGet
   winget install Microsoft.AzureCLI
   
   # Update
   az upgrade
   ```

2. **Azure Authentication**
   - You will be prompted to authenticate during the first run
   - No need to manually run `az login`

3. **Fabric MCP Server** (optional, for advanced features)
   - VS Code extension: `fabric.vscode-fabric-mcp-server`

---

## Files in This Toolkit

| File | Purpose | Usage |
|------|---------|-------|
| **Initialize-FabricEnvironment.ps1** | Interactive tenant setup & resource discovery | `.\Initialize-FabricEnvironment.ps1` |
| **Run-FabricDiagnostics.ps1** | Master diagnostics orchestrator | Called by Initialize or directly |
| **Get-FabricWorkspaceMetrics.ps1** | Metrics collector | Called by Run-FabricDiagnostics |
| **README.md** | This documentation | Reference |
| **README_ES.md** | Spanish documentation | Reference |
| **QUICKREF.md** | Quick reference guide | Reference |

---

## Workflow Overview

### 1. Initialize Environment (First Time)
```powershell
.\Initialize-FabricEnvironment.ps1
```

This step:
- Authenticates to your Azure tenant
- Discovers all available Fabric capacities
- Lists all available workspaces
- **Provides flexible selection options:**
  - **Single workspace:** Enter a single number (e.g., `1`)
  - **Multiple workspaces:** Enter comma-separated numbers (e.g., `1,3,5`)
  - **All workspaces:** Enter `all` or `*`
  - **Quit:** Enter `q`
- Automatically runs diagnostics on selected workspace(s)

### 2. View Results
- Console output with workspace summaries
- JSON metrics files and markdown inventory reports (timestamped, one per workspace)
- Batch diagnostics summary report

Output path is generated automatically per run:

```text
results/yyyy/MM/ddHH-mm/
```

Each run folder includes:
- `workspace-metrics-yyyyMMdd-HHmmss.json`
- `Workspace-Inventory-Report.md`

### 3. Repeat for Other Workspaces
Simply run `.\Initialize-FabricEnvironment.ps1` again to select different workspace(s).

---

## Authentication Details

### Single Tenant
The script will automatically prompt you to authenticate:
```powershell
.\Initialize-FabricEnvironment.ps1
```

### Multi-Tenant Environment
If you have access to multiple tenants, specify the tenant ID:
```powershell
.\Initialize-FabricEnvironment.ps1 -TenantId "your-tenant-id"
```

### Check Current Authentication
```powershell
az account show
```

### Switch Accounts
```powershell
az logout
.\Initialize-FabricEnvironment.ps1
```

---

## Understanding the Output

### Results Folder Structure

```text
results/
   2026/
      05/
         1513-27/
            workspace-metrics-20260515-132742.json
            Workspace-Inventory-Report.md
```

Note: The script uses `ddHH-mm` for the run folder because `:` is not valid in Windows folder names.

### Metrics File (JSON)
```json
{
  "Workspace": {
    "Name": "WS-DataDriven-TEST",
    "Id": "808abe2c-6f0c-4c40-9979-2faa7316bfbe",
    "CapacityId": "60063d7a-f918-4bd1-84e0-eb3f36693161"
  },
  "Items": {
    "Total": 32,
    "ByType": [
      { "Type": "Notebook", "Count": 16 },
      { "Type": "Lakehouse", "Count": 3 }
    ]
  }
}
```

Use this for:
- Capacity planning
- Historical tracking
- Trend analysis
- Automated reporting

### Workspace Inventory Report (Markdown)

`Workspace-Inventory-Report.md` is generated automatically for each run and includes:
- Workspace summary (name, id, region, capacity, workloads)
- Inventory by artifact type
- Artifact-level details (type, name, size in MB, permissions count)

### Console Output
Shows real-time metrics:
- Workspace details
- Item counts by type
- Capacity information
- Memory and storage specs
- Admin assignments

---

## Key Metrics to Track

### Weekly (Every 7 Days)
1. **Memory Usage % by Capacity**
   - Target: DEV <70%, TEST <60%
   - Action: Optimize if >75% sustained
   
2. **Storage Usage GB**
   - Target: <50% of capacity (0-50 GB for 100 GB capacity)
   - Action: Archive data if >70%

3. **Active Workloads Count**
   - Target: Stable ±10% week-over-week
   - Action: Consolidate if increasing rapidly

4. **Concurrent Users**
   - Target: Stable, <10% of quota
   - Headroom: Currently 350+ available users

### Monthly (Every 30 Days)
1. Growth trend analysis
2. Scaling recommendation review
3. Administrator access audit
4. Cost optimization opportunities

---

## Troubleshooting

### "Script cannot be loaded - operation not permitted"
```powershell
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope CurrentUser
```

### "Error: Required script not found"
Ensure all files are in the same directory:
```powershell
Get-ChildItem -Path C:\Fabric-Workspace-Diagnostics\*.ps1
```

### "API call failed - authentication"
```powershell
# Re-authenticate
az logout
az login

# Or clear credentials
az account clear
az login
```

### "Unable to connect to Fabric API"
- Verify internet connection
- Check if capacities exist: `az rest --method get --url "https://api.powerbi.com/v1.0/myorg/admin/capacities" --resource "https://analysis.windows.net/powerbi/api"`
- Ensure user has appropriate permissions (Capacity Admin role)

---

## Next Steps from Here

1. **Schedule Weekly Runs**
   ```powershell
   # Create Windows Task Scheduler task
   $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At 06:00AM
   $action = New-ScheduledTaskAction -Execute "powershell.exe" `
       -Argument "-ExecutionPolicy Bypass -File C:\Fabric-Workspace-Diagnostics\Run-FabricDiagnostics.ps1"
   Register-ScheduledTask -TaskName "FabricDiagnosticsWeekly" -Trigger $trigger -Action $action
   ```

2. **Create Shared Report Location**
   - Copy `Workspace-Inventory-Report.md` to shared drive
   - Update after each diagnostic run
   - Share with stakeholders monthly

3. **Set Up Alerts**
   - Memory >70% DEV, >60% TEST
   - Storage >70% combined
   - New workspaces exceeding development quota

4. **Plan Capacity Upgrade**
   - Timeline: April 2026 (if DEV reaches 78% as projected)
   - Cost: F4 = $2,800/month
   - Plan: Migrate DEV heavy workloads or split into new capacity

---

## Support & Documentation

- **Per-run Inventory Report:** `results/yyyy/MM/ddHH-mm/Workspace-Inventory-Report.md`
- **Raw Metrics JSON:** `results/yyyy/MM/ddHH-mm/workspace-metrics-yyyyMMdd-HHmmss.json`
- **Fabric Admin Portal:** https://app.fabric.microsoft.com/admin
- **API Documentation:** https://learn.microsoft.com/en-us/fabric/rest-api/

---

**Last Update:** May 15, 2026  
**Toolkit Version:** 1.0  
**Organization:** TribuData Encamina
