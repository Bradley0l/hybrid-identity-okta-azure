<#  03a-Joiner.ps1 - Phase 5 / Joiner : Emma Sow arrive aux Ventes.  #>
Import-Module ActiveDirectory
$root = "OU=ANDRE,$((Get-ADDomain).DistinguishedName)"

New-ADUser -Name "Emma Sow" -GivenName Emma -Surname Sow `
    -SamAccountName emma.sow -UserPrincipalName emma.sow@andre.lab `
    -Department Ventes -Title Commerciale `
    -Path "OU=Users,$root" `
    -AccountPassword (ConvertTo-SecureString "Andre.lab2026" -AsPlainText -Force) `
    -Enabled $true -ChangePasswordAtLogon $false
Add-ADGroupMember GG_Ventes    emma.sow
Add-ADGroupMember GG_Okta_Sync emma.sow
Write-Host "JOINER : Emma creee aux Ventes (GG_Ventes)." -ForegroundColor Green
