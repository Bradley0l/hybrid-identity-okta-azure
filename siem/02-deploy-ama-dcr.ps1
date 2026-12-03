# ============================================================
# Phase 6b - Collecte des logs de securite AD vers Sentinel
# Deploie : agent AMA (Arc) + DCR SecurityEvent + association
# Les connecteurs AMA par tuile etant deprecies, on passe en CLI.
# ============================================================
$ErrorActionPreference = "Stop"

# --- Variables ---
$sub       = "88f0ebe7-259e-4e59-8896-31048256e815"
$rg        = "rg-hybrid-siem"
$loc       = "francecentral"
$machine   = "WIN-L0345LJLQK2"
$workspace = "law-andre-siem"
$dcrName   = "dcr-win-security-events"

$wsId      = "/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.OperationalInsights/workspaces/$workspace"
$machineId = "/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.HybridCompute/machines/$machine"

az account set --subscription $sub

# --- Extensions az requises ---
Write-Host "`n[1/4] Verification des extensions az..." -ForegroundColor Cyan
az extension add --name monitor-control-service --only-show-errors
az extension add --name connectedmachine        --only-show-errors

# --- Agent Azure Monitor (AMA) sur la machine Arc ---
Write-Host "`n[2/4] Installation de l'agent AMA sur $machine (peut prendre 3-5 min)..." -ForegroundColor Cyan
az connectedmachine extension create `
  --resource-group $rg `
  --machine-name $machine `
  --name "AzureMonitorWindowsAgent" `
  --publisher "Microsoft.Azure.Monitor" `
  --type "AzureMonitorWindowsAgent" `
  --location $loc `
  --enable-auto-upgrade true

# --- Regle de collecte (DCR) : toutes les events du journal Security ---
Write-Host "`n[3/4] Creation de la DCR $dcrName..." -ForegroundColor Cyan
$dcrJson = @"
{
  "dataSources": {
    "windowsEventLogs": [
      {
        "name": "securityEvents",
        "streams": ["Microsoft-SecurityEvent"],
        "xPathQueries": ["Security!*"]
      }
    ]
  },
  "destinations": {
    "logAnalytics": [
      {
        "name": "laDest",
        "workspaceResourceId": "$wsId"
      }
    ]
  },
  "dataFlows": [
    {
      "streams": ["Microsoft-SecurityEvent"],
      "destinations": ["laDest"]
    }
  ]
}
"@
$dcrFile = Join-Path $env:TEMP "dcr-win-sec.json"
$dcrJson | Out-File -FilePath $dcrFile -Encoding ascii

az monitor data-collection rule create `
  --resource-group $rg `
  --name $dcrName `
  --location $loc `
  --rule-file $dcrFile

# --- Association DCR <-> machine Arc ---
Write-Host "`n[4/4] Association de la DCR au controleur de domaine..." -ForegroundColor Cyan
$dcrId = az monitor data-collection rule show --resource-group $rg --name $dcrName --query id -o tsv
az monitor data-collection rule association create `
  --name "dcra-win-sec" `
  --rule-id $dcrId `
  --resource $machineId

Write-Host "`nOK - Deploiement termine. Les events Security vont remonter dans la table SecurityEvent sous ~10-15 min." -ForegroundColor Green
