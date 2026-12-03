# ============================================================
# Phase 7 - Durcissement AD : remediation des attaques detectees
# ============================================================
Import-Module ActiveDirectory

# --- 1. Anti brute-force : verrouillage de compte ---
# 5 echecs en 15 min -> compte verrouille 15 min
Write-Host "[1/3] Politique de verrouillage de compte..." -ForegroundColor Cyan
Set-ADDefaultDomainPasswordPolicy -Identity andre.lab `
  -LockoutThreshold 5 `
  -LockoutDuration (New-TimeSpan -Minutes 15) `
  -LockoutObservationWindow (New-TimeSpan -Minutes 15)

# --- 2. Anti Kerberoasting : AES au lieu de RC4 + mot de passe long ---
Write-Host "[2/3] Durcissement du compte de service svc-sql (AES + mot de passe long)..." -ForegroundColor Cyan
# 24 = AES128 (8) + AES256 (16), sans RC4
Set-ADUser svc-sql -Replace @{"msDS-SupportedEncryptionTypes"=24}
# Mot de passe aleatoire de 30 caracteres -> resiste au crack offline
$chars = (33..126) | ForEach-Object {[char]$_}
$pwd = -join (1..30 | ForEach-Object { $chars | Get-Random })
Set-ADAccountPassword svc-sql -Reset -NewPassword (ConvertTo-SecureString $pwd -AsPlainText -Force)

# --- 3. Retrait de l'acces a privilege de test ---
Write-Host "[3/3] Retrait de bob.diallo de Domain Admins..." -ForegroundColor Cyan
Remove-ADGroupMember -Identity "Domain Admins" -Members bob.diallo -Confirm:$false -ErrorAction SilentlyContinue

Write-Host "`nOK - Durcissement applique." -ForegroundColor Green
Write-Host "Verif verrouillage :" -ForegroundColor DarkGray
(Get-ADDefaultDomainPasswordPolicy).LockoutThreshold
Write-Host "Verif chiffrement svc-sql (doit valoir 24) :" -ForegroundColor DarkGray
(Get-ADUser svc-sql -Properties msDS-SupportedEncryptionTypes).'msDS-SupportedEncryptionTypes'
Write-Host "Membres de Domain Admins :" -ForegroundColor DarkGray
Get-ADGroupMember "Domain Admins" | Select-Object -ExpandProperty SamAccountName
