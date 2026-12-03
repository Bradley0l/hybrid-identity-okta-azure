<#  03b-Mover.ps1 - Phase 5 / Mover : Emma passe a l'IT (gagne l'acces a l'app).  #>
Import-Module ActiveDirectory

Remove-ADGroupMember GG_Ventes emma.sow -Confirm:$false
Add-ADGroupMember    GG_IT     emma.sow
Set-ADUser emma.sow -Department IT -Title "Admin systeme"
Write-Host "MOVER : Emma deplacee de Ventes vers IT (GG_IT)." -ForegroundColor Green
