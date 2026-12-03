<#  03c-Leaver.ps1 - Phase 5 / Leaver : Emma quitte l'entreprise (perd tout acces).  #>
Import-Module ActiveDirectory
$root = "OU=ANDRE,$((Get-ADDomain).DistinguishedName)"

Disable-ADAccount emma.sow
Get-ADUser emma.sow | Move-ADObject -TargetPath "OU=Disabled,$root"
Write-Host "LEAVER : Emma desactivee et deplacee dans OU=Disabled." -ForegroundColor Green
