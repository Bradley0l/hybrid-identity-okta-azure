<#
    01-Install-ADDS.ps1
    Phase 2a - Promotion du premier controleur de domaine de la foret andre.lab.
    A executer sur vm-dc01 (PowerShell admin). La VM redemarre a la fin.
#>

Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

Install-ADDSForest -DomainName "andre.lab" -DomainNetbiosName "ANDRE" `
    -InstallDns `
    -SafeModeAdministratorPassword (Read-Host -AsSecureString "Mot de passe DSRM") `
    -Force
