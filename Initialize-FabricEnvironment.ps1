<#
.SYNOPSIS
    Initialize Fabric environment, authenticate to tenant, and list available resources.

.DESCRIPTION
    Interactive script to:
    1. Authenticate to Azure tenant
    2. List available Fabric capacities
    3. List available workspaces
    4. Allow user to select workspace for diagnostics

.PARAMETER TenantId
    Optional: Specify tenant ID to authenticate to. If omitted, user is prompted.

.EXAMPLE
    .\Initialize-FabricEnvironment.ps1
    .\Initialize-FabricEnvironment.ps1 -TenantId "3ab8e5de-72c5-4188-b830-182a67aaed43"

.NOTES
    Author: Fabric Diagnostics Toolkit
    Version: 1.0
    Requires: PowerShell 5.0+, Azure CLI
#>

param(
    [Parameter(Mandatory = $false)]
    [string]$TenantId
)

function Invoke-AzRestWithAuthRecovery {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [string]$Resource,

        [Parameter(Mandatory = $true)]
        [string]$OperationName,

        [Parameter(Mandatory = $false)]
        [string]$TenantIdForLogin
    )

    $response = az rest --method get --url $Url --resource $Resource 2>&1
    $responseText = [string]$response

    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($responseText)) {
        return @{
            Success = $true
            Response = $responseText
        }
    }

    $tokenExpired = $responseText -match "token_expired|invalid_grant|AADSTS70043|Status_InteractionRequired|InteractionRequired"
    if ($tokenExpired) {
        Write-Host "[WARNING] Session token expired while retrieving $OperationName." -ForegroundColor Yellow
        Write-Host "[INFO] Re-authenticating interactively and retrying..." -ForegroundColor Yellow

        & az logout | Out-Null

        $scope = "$Resource/.default"
        $loginArgs = @("login", "--allow-no-subscriptions", "--scope", $scope)
        if ($TenantIdForLogin) {
            $loginArgs += "--tenant"
            $loginArgs += $TenantIdForLogin
        }

        & az @loginArgs | Out-Null

        if ($LASTEXITCODE -ne 0) {
            return @{
                Success = $false
                Response = $responseText
                ErrorType = "ReauthenticationFailed"
            }
        }

        $response = az rest --method get --url $Url --resource $Resource 2>&1
        $responseText = [string]$response

        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($responseText)) {
            return @{
                Success = $true
                Response = $responseText
            }
        }
    }

    return @{
        Success = $false
        Response = $responseText
        ErrorType = "ApiError"
    }
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  FABRIC ENVIRONMENT INITIALIZATION" -ForegroundColor Cyan
Write-Host "  Tenant Authentication & Resource Discovery" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Check Azure CLI
Write-Host "Step 1: Checking Azure CLI..." -ForegroundColor Yellow
$cliCheck = az version 2>$null
if (-not $cliCheck) {
    Write-Host "[ERROR] Azure CLI not found. Please install it." -ForegroundColor Red
    Write-Host "  https://docs.microsoft.com/en-us/cli/azure/install-azure-cli"
    exit 1
}
Write-Host "[SUCCESS] Azure CLI is installed" -ForegroundColor Green
Write-Host ""

# Step 2: Authenticate
Write-Host "Step 2: Authenticating to Azure..." -ForegroundColor Yellow

$loginParams = @("login", "--allow-no-subscriptions")
if ($TenantId) {
    $loginParams += "--tenant"
    $loginParams += $TenantId
}

& az @loginParams | Out-Null

if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] Authentication failed" -ForegroundColor Red
    exit 1
}

$currentAccount = az account show --query "user.name" -o tsv
$resolvedTenantId = if ($TenantId) { $TenantId } else { (az account show --query "tenantId" -o tsv) }
Write-Host "[SUCCESS] Authenticated as: $currentAccount" -ForegroundColor Green
Write-Host ""

# Step 3: List Available Capacities
Write-Host "Step 3: Retrieving available Fabric capacities..." -ForegroundColor Yellow

$capacitiesCall = Invoke-AzRestWithAuthRecovery `
    -Url "https://api.powerbi.com/v1.0/myorg/admin/capacities" `
    -Resource "https://analysis.windows.net/powerbi/api" `
    -OperationName "Fabric capacities" `
    -TenantIdForLogin $resolvedTenantId

if (-not $capacitiesCall.Success) {
    Write-Host "[WARNING] Unable to retrieve capacity information (may require elevated permissions)" -ForegroundColor Yellow
    if ($capacitiesCall.Response) {
        Write-Host "[DEBUG] Capacity API response:" -ForegroundColor DarkGray
        Write-Host $capacitiesCall.Response -ForegroundColor DarkGray
    }
    $capacities = @()
} else {
    try {
        $capacitiesResponse = $capacitiesCall.Response
        $capacitiesData = $capacitiesResponse | ConvertFrom-Json
        $capacities = $capacitiesData.value
        Write-Host "[SUCCESS] Found $($capacities.Count) capacities" -ForegroundColor Green
        Write-Host ""
        Write-Host "Available Capacities:" -ForegroundColor Cyan
        
        for ($i = 0; $i -lt $capacities.Count; $i++) {
            $cap = $capacities[$i]
            Write-Host "  [$($i + 1)] $($cap.displayName) (SKU: $($cap.sku))" -ForegroundColor Green
        }
    }
    catch {
        Write-Host "[WARNING] Error parsing capacity data" -ForegroundColor Yellow
        $capacities = @()
    }
}
Write-Host ""

# Step 4: List Available Workspaces
Write-Host "Step 4: Retrieving available Fabric workspaces..." -ForegroundColor Yellow

$workspacesCall = Invoke-AzRestWithAuthRecovery `
    -Url "https://api.fabric.microsoft.com/v1/workspaces" `
    -Resource "https://api.fabric.microsoft.com" `
    -OperationName "Fabric workspaces" `
    -TenantIdForLogin $resolvedTenantId

if (-not $workspacesCall.Success -and [string]::IsNullOrWhiteSpace([string]$workspacesCall.Response)) {
    Write-Host "[ERROR] Unable to retrieve workspaces - no response from API" -ForegroundColor Red
    Write-Host "[INFO] Debugging tips:" -ForegroundColor Yellow
    Write-Host "  1. Verify your account has Fabric access in this tenant" -ForegroundColor Gray
    Write-Host "  2. Try with a different subscription: az account set --subscription <SUBSCRIPTION_ID>" -ForegroundColor Gray
    Write-Host "  3. List available accounts: az account list --output table" -ForegroundColor Gray
    Write-Host "  4. Your current account: $currentAccount" -ForegroundColor Gray
    exit 1
}

$workspacesResponse = [string]$workspacesCall.Response

# Check if response contains error
if ((-not $workspacesCall.Success) -or $workspacesResponse -match "error|Error|ERROR" -or $workspacesResponse -like "*unauthorized*") {
    Write-Host "[ERROR] API returned an error:" -ForegroundColor Red
    Write-Host $workspacesResponse -ForegroundColor Red
    Write-Host ""
    Write-Host "[INFO] Possible causes:" -ForegroundColor Yellow
    Write-Host "  - Insufficient permissions for Fabric API" -ForegroundColor Gray
    Write-Host "  - Account not licensed for Fabric" -ForegroundColor Gray
    Write-Host "  - Tenant doesn't have Fabric enabled" -ForegroundColor Gray
    exit 1
}

try {
    $workspacesData = $workspacesResponse | ConvertFrom-Json
    $workspaces = $workspacesData.value
    Write-Host "[SUCCESS] Found $($workspaces.Count) workspaces" -ForegroundColor Green
}
catch {
    Write-Host "[ERROR] Error parsing workspace data: $_" -ForegroundColor Red
    Write-Host "[DEBUG] Response was: $workspacesResponse" -ForegroundColor Gray
    exit 1
}

Write-Host ""
Write-Host "Available Workspaces:" -ForegroundColor Cyan

for ($i = 0; $i -lt $workspaces.Count; $i++) {
    $ws = $workspaces[$i]
    $capacityInfo = if ($ws.capacityId) { " [Capacity: $($ws.capacityId)]" } else { " [No Capacity]" }
    Write-Host "  [$($i + 1)] $($ws.displayName)$capacityInfo" -ForegroundColor Green
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "SELECTION MENU" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "OPTIONS:" -ForegroundColor Cyan
Write-Host "  - Single workspace: Enter number (e.g., '1')" -ForegroundColor Gray
Write-Host "  - Multiple workspaces: Enter comma-separated numbers (e.g., '1,3,5')" -ForegroundColor Gray
Write-Host "  - All workspaces: Enter 'all' or '*'" -ForegroundColor Gray
Write-Host "  - Quit: Enter 'q'" -ForegroundColor Gray
Write-Host ""

# Step 5: Interactive Selection
$selection = Read-Host "Enter workspace number(s) to analyze"

if ($selection -eq 'q' -or $selection -eq 'Q') {
    Write-Host "Exiting..." -ForegroundColor Yellow
    exit 0
}

# Parse selection to build array of selected workspaces
$selectedWorkspaces = @()

if ($selection -eq 'all' -or $selection -eq '*') {
    # Select all workspaces
    $selectedWorkspaces = $workspaces
    Write-Host "[INFO] Selected: All $($workspaces.Count) workspaces" -ForegroundColor Cyan
} elseif ($selection -match ',') {
    # Multiple workspaces selected (comma-separated)
    $indices = $selection -split ',' | ForEach-Object { $_.Trim() }
    
    foreach ($idx in $indices) {
        [int]$selectedIndex = 0
        if ([int]::TryParse($idx, [ref]$selectedIndex)) {
            if ($selectedIndex -ge 1 -and $selectedIndex -le $workspaces.Count) {
                $selectedWorkspaces += $workspaces[$selectedIndex - 1]
            } else {
                Write-Host "[ERROR] Invalid workspace number: $selectedIndex. Must be between 1 and $($workspaces.Count)." -ForegroundColor Red
                exit 1
            }
        } else {
            Write-Host "[ERROR] Invalid input: $idx. Please enter valid numbers." -ForegroundColor Red
            exit 1
        }
    }
    Write-Host "[INFO] Selected: $($selectedWorkspaces.Count) workspace(s)" -ForegroundColor Cyan
} else {
    # Single workspace selected
    [int]$selectedIndex = 0
    if (-not [int]::TryParse($selection, [ref]$selectedIndex)) {
        Write-Host "[ERROR] Invalid input. Please enter a number." -ForegroundColor Red
        exit 1
    }
    
    if ($selectedIndex -lt 1 -or $selectedIndex -gt $workspaces.Count) {
        Write-Host "[ERROR] Invalid selection. Please choose a workspace between 1 and $($workspaces.Count)." -ForegroundColor Red
        exit 1
    }
    
    $selectedWorkspaces = @($workspaces[$selectedIndex - 1])
    Write-Host "[INFO] Selected: 1 workspace" -ForegroundColor Cyan
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "SELECTED WORKSPACES" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host ""

for ($i = 0; $i -lt $selectedWorkspaces.Count; $i++) {
    $ws = $selectedWorkspaces[$i]
    Write-Host "[$($i + 1)] Workspace Name: $($ws.displayName)" -ForegroundColor Cyan
    Write-Host "    Workspace ID: $($ws.id)" -ForegroundColor Cyan
    Write-Host "    Description: $($ws.description)" -ForegroundColor Cyan
    if ($ws.capacityId) {
        Write-Host "    Capacity ID: $($ws.capacityId)" -ForegroundColor Cyan
    } else {
        Write-Host "    Capacity ID: Not assigned" -ForegroundColor Yellow
    }
    Write-Host ""
}

# Step 6: Confirm and run diagnostics
$confirm = Read-Host "Run diagnostics on these workspace(s)? (Y/n)"

if ($confirm -eq 'n' -or $confirm -eq 'N') {
    Write-Host "Cancelled." -ForegroundColor Yellow
    exit 0
}

# Return selected workspaces and run diagnostics on each
Write-Host ""
Write-Host "[INFO] Starting diagnostics on $($selectedWorkspaces.Count) workspace(s)..." -ForegroundColor Yellow
Write-Host ""

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$diagnosticsScript = Join-Path $scriptDir "Run-FabricDiagnostics.ps1"

if (-not (Test-Path $diagnosticsScript)) {
    Write-Host "[ERROR] Diagnostics script not found: $diagnosticsScript" -ForegroundColor Red
    exit 1
}

# Loop through each selected workspace and run diagnostics
$successCount = 0
$errorCount = 0

for ($i = 0; $i -lt $selectedWorkspaces.Count; $i++) {
    $workspace = $selectedWorkspaces[$i]
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Magenta
    Write-Host "ANALYZING: [$($i + 1)/$($selectedWorkspaces.Count)] $($workspace.displayName)" -ForegroundColor Magenta
    Write-Host "============================================================" -ForegroundColor Magenta
    Write-Host ""
    
    # Call the diagnostics script with the workspace ID
    & $diagnosticsScript -WorkspaceId $workspace.id -ExportMetrics
    
    if ($LASTEXITCODE -eq 0) {
        $successCount++
    } else {
        $errorCount++
    }
}

# Summary
Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "BATCH DIAGNOSTICS SUMMARY" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "Total Workspaces Analyzed: $($selectedWorkspaces.Count)" -ForegroundColor Yellow
Write-Host "Successful: $successCount" -ForegroundColor Green
Write-Host "Failed: $errorCount" -ForegroundColor $(if ($errorCount -gt 0) { "Red" } else { "Green" })
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""
