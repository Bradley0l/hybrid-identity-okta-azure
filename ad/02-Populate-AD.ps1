<#
    02-Populate-AD.ps1
    Phase 2b - Arborescence d'OU, groupes RBAC, utilisateurs de test, audit avance.
    A executer sur le DC apres promotion (PowerShell admin).
    Idempotent sur les OU et les groupes : relancable sans erreur.
#>

Import-Module ActiveDirectory
$base = (Get-ADDomain).DistinguishedName
$root = "OU=ANDRE,$base"

# --- OU racine + sous-OU ---
if (-not (Get-ADOrganizationalUnit -Filter "Name -eq 'ANDRE'")) {
    New-ADOrganizationalUnit -Name ANDRE -Path $base -ProtectedFromAccidentalDeletion $true
}
foreach ($ou in 'Users','Groups','ServiceAccounts','Disabled') {
    if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$ou'" -SearchBase $root)) {
        New-ADOrganizationalUnit -Name $ou -Path $root
    }
}

# --- Groupes de securite par departement + perimetre de synchro Okta ---
foreach ($g in 'GG_IT','GG_Finance','GG_RH','GG_Ventes','GG_Okta_Sync') {
    if (-not (Get-ADGroup -Filter "Name -eq '$g'")) {
        New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path "OU=Groups,$root"
    }
}

# --- Utilisateurs de test ---
$pwd = Read-Host -AsSecureString "Mot de passe initial des utilisateurs"
$users = @(
    @{ Prenom='Alice'; Nom='Martin'; Sam='alice.martin'; Dept='IT';      Titre='Admin systeme' }
    @{ Prenom='Bob';   Nom='Diallo'; Sam='bob.diallo';   Dept='Finance'; Titre='Comptable' }
    @{ Prenom='Carla'; Nom='Mensah'; Sam='carla.mensah'; Dept='RH';      Titre='Chargee RH' }
    @{ Prenom='David'; Nom='Kone';   Sam='david.kone';   Dept='Ventes';  Titre='Commercial' }
)
foreach ($u in $users) {
    if (-not (Get-ADUser -Filter "SamAccountName -eq '$($u.Sam)'")) {
        New-ADUser -Name "$($u.Prenom) $($u.Nom)" -GivenName $u.Prenom -Surname $u.Nom `
            -SamAccountName $u.Sam -UserPrincipalName "$($u.Sam)@andre.lab" `
            -Department $u.Dept -Title $u.Titre `
            -Path "OU=Users,$root" -AccountPassword $pwd -Enabled $true
    }
    Add-ADGroupMember "GG_$($u.Dept)" $u.Sam -ErrorAction SilentlyContinue
    Add-ADGroupMember GG_Okta_Sync   $u.Sam -ErrorAction SilentlyContinue
}

# --- Audit avance (prepare la detection en phase 6) ---
auditpol /set /subcategory:"Logon"                             /success:enable /failure:enable
auditpol /set /subcategory:"User Account Management"           /success:enable /failure:enable
auditpol /set /subcategory:"Security Group Management"         /success:enable /failure:enable
auditpol /set /subcategory:"Kerberos Service Ticket Operations" /success:enable /failure:enable

Write-Host "`nTermine. Verification du groupe de synchro Okta :" -ForegroundColor Green
Get-ADGroupMember GG_Okta_Sync | Measure-Object | Select-Object Count
