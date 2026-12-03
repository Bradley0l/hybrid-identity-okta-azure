<#
    01-azure-foundation.ps1
    Phase 6a - Fondations Azure pour Microsoft Sentinel.
    A executer sur le PC (Azure CLI connecte a Azure for Students).
    Cree : groupe de ressources + espace Log Analytics.
    Sentinel et l'alerte de budget s'activent ensuite dans le portail.
#>

$rg       = "rg-hybrid-siem"
$location = "francecentral"
$workspace = "law-andre-siem"

# Groupe de ressources
az group create -n $rg -l $location

# Espace Log Analytics (le coeur de Sentinel)
az monitor log-analytics workspace create `
    -g $rg -n $workspace -l $location `
    --retention-time 30

Write-Host "`nFondations creees." -ForegroundColor Green
Write-Host "Prochaine etape : activer Microsoft Sentinel sur l'espace '$workspace' dans le portail." -ForegroundColor Yellow
