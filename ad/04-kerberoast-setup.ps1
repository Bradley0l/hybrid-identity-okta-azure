# ============================================================
# Cree un compte de service "kerberoastable" pour la demo SIEM
#  - un SPN -> le compte peut faire l'objet d'une demande TGS
#  - chiffrement force en RC4 -> les tickets sortent en 0x17
# ============================================================
Import-Module ActiveDirectory
$pw = ConvertTo-SecureString "Andre.lab2026" -AsPlainText -Force
New-ADUser -Name "svc-sql" -SamAccountName "svc-sql" `
  -AccountPassword $pw -Enabled $true `
  -Path "OU=ServiceAccounts,OU=ANDRE,DC=andre,DC=lab" `
  -ChangePasswordAtLogon $false -PasswordNeverExpires $true
# SPN
setspn -S "MSSQLSvc/sql.andre.lab:1433" svc-sql
# Force RC4 uniquement (msDS-SupportedEncryptionTypes = 4)
Set-ADUser -Identity "svc-sql" -Replace @{"msDS-SupportedEncryptionTypes"=4}
Write-Host "OK - svc-sql cree et kerberoastable (SPN + RC4)." -ForegroundColor Green
