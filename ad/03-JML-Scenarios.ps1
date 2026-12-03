<#
    03-JML-Scenarios.ps1
    Phase 5 - Cycle de vie Joiner / Mover / Leaver sur andre.lab.
    A executer SECTION PAR SECTION sur le DC (en SSH). Entre chaque section,
    relancer un import dans Okta (Full import) et verifier le resultat.
#>

Import-Module ActiveDirectory
$root = "OU=ANDRE,$((Get-ADDomain).DistinguishedName)"

# ============================================================
# 1) JOINER - Emma Sow arrive aux Ventes
# ============================================================
New-ADUser -Name "Emma Sow" -GivenName Emma -Surname Sow `
    -SamAccountName emma.sow -UserPrincipalName emma.sow@andre.lab `
    -Department Ventes -Title Commerciale `
    -Path "OU=Users,$root" `
    -AccountPassword (ConvertTo-SecureString "Andre.lab2026" -AsPlainText -Force) `
    -Enabled $true -ChangePasswordAtLogon $false
Add-ADGroupMember GG_Ventes    emma.sow
Add-ADGroupMember GG_Okta_Sync emma.sow
Write-Host "JOINER : Emma creee aux Ventes." -ForegroundColor Green

# ============================================================
# 2) MOVER - Emma passe a l'IT (gagne l'acces a l'app)
# ============================================================
Remove-ADGroupMember GG_Ventes emma.sow -Confirm:$false
Add-ADGroupMember    GG_IT     emma.sow
Set-ADUser emma.sow -Department IT -Title "Admin systeme"
Write-Host "MOVER : Emma deplacee vers l'IT (GG_IT)." -ForegroundColor Green

# ============================================================
# 3) LEAVER - Emma quitte l'entreprise (perd tout acces)
# ============================================================
Disable-ADAccount emma.sow
Get-ADUser emma.sow | Move-ADObject -TargetPath "OU=Disabled,$root"
Write-Host "LEAVER : Emma desactivee et deplacee dans Disabled." -ForegroundColor Green
