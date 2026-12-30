#Requires -Version 5.1
<#
.SYNOPSIS
    gaming komutunu kaldırır; tepsi uygulamasını kapatır, Windows ile başlatma kaydını,
    gaming-tray.vbs ve gaming-icon.ico dosyalarını siler.
.EXAMPLE
    .\uninstall.ps1
    .\uninstall.ps1 -Purge
#>
[CmdletBinding()]
param([switch]$Purge)

$here = $PSScriptRoot
if (-not $here) { $here = Split-Path -Parent $MyInvocation.MyCommand.Path }

$candidates = @(
    (Join-Path $here 'install.ps1'),
    (Join-Path $here 'install-gaming.ps1')
)
$install = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

if (-not $install) {
    Write-Error "install.ps1 bulunamadı / not found. Bu dosyayı proje klasöründen veya %USERPROFILE%\bin içinden çalıştırın / Run this file from the project folder or %USERPROFILE%\bin."
    exit 1
}

if ($Purge) {
    & $install -Uninstall -Purge
} else {
    & $install -Uninstall
}
exit $LASTEXITCODE
