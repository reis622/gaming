#Requires -Version 5.1
<#
.SYNOPSIS
    gaming komutunu %USERPROFILE%\bin altına kurar veya kaldırır.
#>
[CmdletBinding()]
param(
    [switch]$Uninstall,
    [switch]$Purge,
    [switch]$NoTray
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$BinDir = Join-Path $env:USERPROFILE 'bin'
$AppDataDir = Join-Path $env:APPDATA 'gaming'
$IconName = 'gaming-icon.ico'
$TrayRunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$TrayRunName = 'gaming-tray'
$Here = $PSScriptRoot
if (-not $Here) { $Here = Split-Path -Parent $MyInvocation.MyCommand.Path }

function Write-Info([string]$m) { Write-Host $m -ForegroundColor Cyan }
function Write-Ok([string]$m)   { Write-Host $m -ForegroundColor Green }
function Write-WarnMsg([string]$m) { Write-Host $m -ForegroundColor Yellow }
function Write-ErrMsg([string]$m)  { Write-Host $m -ForegroundColor Red }

function Broadcast-Environment {
    try {
        if (-not ('Win32.GamingNative' -as [type])) {
            Add-Type -Namespace Win32 -Name GamingNative -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(
    IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam,
    uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
        }
        $HWND_BROADCAST = [IntPtr]0xffff
        $WM_SETTINGCHANGE = [uint32]0x1A
        $SMTO_ABORTIFHUNG = [uint32]0x0002
        $result = [UIntPtr]::Zero
        [void][Win32.GamingNative]::SendMessageTimeout(
            $HWND_BROADCAST, $WM_SETTINGCHANGE, [UIntPtr]::Zero,
            'Environment', $SMTO_ABORTIFHUNG, 5000, [ref]$result)
    } catch { }
}

function Get-UserPathParts {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ([string]::IsNullOrWhiteSpace($userPath)) { return @() }
    return @($userPath -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
}

function Test-PathContainsBin([string[]]$Parts, [string]$Bin) {
    $norm = $Bin.TrimEnd('\')
    foreach ($part in $Parts) {
        if ($part.TrimEnd('\') -ieq $norm) { return $true }
    }
    return $false
}

function Add-UserBinToPath([string]$Bin) {
    $parts = Get-UserPathParts
    if (Test-PathContainsBin $parts $Bin) { return $false }
    $new = (@($parts + $Bin) -join ';')
    [Environment]::SetEnvironmentVariable('Path', $new, 'User')
    return $true
}

function Remove-UserBinFromPath([string]$Bin) {
    $parts = Get-UserPathParts
    if (-not (Test-PathContainsBin $parts $Bin)) { return $false }
    $norm = $Bin.TrimEnd('\')
    $kept = @($parts | Where-Object { $_.TrimEnd('\') -ine $norm })
    [Environment]::SetEnvironmentVariable('Path', ($kept -join ';'), 'User')
    return $true
}

function Get-CmdWrapperText {
    return @"
@echo off
setlocal
set "SCRIPT=%~dp0gaming.ps1"
where pwsh >nul 2>&1
if %ERRORLEVEL%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
  exit /b %ERRORLEVEL%
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
exit /b %ERRORLEVEL%
"@
}

# --- Tepsi (tray) kurulum yardımcıları ----------------------------------------
# Not: Get-TrayVbsText / Get-TrayAutoStartCommand, gaming.ps1 içindekilerle birebir aynı olmalı (testle denetlenir).

function Get-TrayAutoStartCommand([string]$Dir) {
    $vbs = $Dir.TrimEnd('\', '/') + '\gaming-tray.vbs'
    return ('wscript.exe //B //Nologo "{0}"' -f $vbs)
}

function Get-TrayVbsText([string]$Dir) {
    $ps1 = $Dir.TrimEnd('\', '/') + '\gaming.ps1'
    $lines = @(
        "' gaming tepsi uygulamasi: konsol penceresi acmadan baslatir (pencere stili 0 = gizli).",
        'Set sh = CreateObject("WScript.Shell")',
        ('sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File ""{0}"" --tray", 0, False' -f $ps1)
    )
    return (($lines -join "`r`n") + "`r`n")
}

# UTF-16 LE + BOM: wscript ANSI okuduğu için Türkçe harfli kullanıcı yolları bozulmasın.
function Write-TrayVbsFile([string]$Dir) {
    $path = $Dir.TrimEnd('\', '/') + '\gaming-tray.vbs'
    $enc = New-Object System.Text.UnicodeEncoding($false, $true)
    [System.IO.File]::WriteAllText($path, (Get-TrayVbsText $Dir), $enc)
    return $path
}

function Enable-TrayAutoStart([string]$Dir) {
    [void](Write-TrayVbsFile $Dir)
    Set-ItemProperty -LiteralPath $TrayRunKey -Name $TrayRunName -Value (Get-TrayAutoStartCommand $Dir) -Type String
}

function Disable-TrayAutoStart {
    try { Remove-ItemProperty -LiteralPath $TrayRunKey -Name $TrayRunName -ErrorAction SilentlyContinue } catch { }
}

function Get-TrayProcesses {
    try {
        return @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' OR Name = 'pwsh.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -and ($_.CommandLine -match 'gaming\.ps1"?\s+--tray(\s|$)') -and ($_.ProcessId -ne $PID) })
    } catch { return @() }
}

# Önce nazikçe kapat (NotifyIcon temiz silinsin), 4 sn içinde kapanmazsa sonlandır.
function Stop-TrayApp {
    if (@(Get-TrayProcesses).Count -eq 0) { return }
    try {
        $h = [System.Threading.EventWaitHandle]::OpenExisting('Local\GamingTrayExit')
        [void]$h.Set()
        $h.Dispose()
    } catch { }
    $deadline = (Get-Date).AddSeconds(4)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 200
        if (@(Get-TrayProcesses).Count -eq 0) { return }
    }
    foreach ($p in @(Get-TrayProcesses)) {
        try { Stop-Process -Id $p.ProcessId -Force -ErrorAction Stop } catch { }
    }
}

function Start-TrayApp([string]$Dir) {
    $vbs = $Dir.TrimEnd('\', '/') + '\gaming-tray.vbs'
    if (-not (Test-Path -LiteralPath $vbs)) { return $false }
    Start-Process -FilePath 'wscript.exe' -ArgumentList @('//B', '//Nologo', ('"{0}"' -f $vbs)) -WindowStyle Hidden | Out-Null
    return $true
}

function Install-Gaming {
    $src = Join-Path $Here 'gaming.ps1'
    if (-not (Test-Path -LiteralPath $src)) {
        throw "gaming.ps1 bulunamadı: $src"
    }

    if (-not (Test-Path -LiteralPath $BinDir)) {
        New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
        Write-Info "Klasör oluşturuldu: $BinDir"
    }

    Copy-Item -LiteralPath $src -Destination (Join-Path $BinDir 'gaming.ps1') -Force
    $cmdPath = Join-Path $BinDir 'gaming.cmd'
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($cmdPath, (Get-CmdWrapperText).Trim() + "`r`n", $utf8NoBom)

    Copy-Item -LiteralPath (Join-Path $Here 'install.ps1') -Destination (Join-Path $BinDir 'install-gaming.ps1') -Force

    $unSrc = Join-Path $Here 'uninstall.ps1'
    if (Test-Path -LiteralPath $unSrc) {
        Copy-Item -LiteralPath $unSrc -Destination (Join-Path $BinDir 'uninstall-gaming.ps1') -Force
    }

    $iconSrc = Join-Path $Here $IconName
    $iconCopied = $false
    if (Test-Path -LiteralPath $iconSrc) {
        Copy-Item -LiteralPath $iconSrc -Destination (Join-Path $BinDir $IconName) -Force
        $iconCopied = $true
    } else {
        Write-WarnMsg "$IconName bulunamadı; tepsi simgesi varsayılan olacak."
    }

    $trayStarted = $false
    if (-not $NoTray) {
        # Eski sürümün tepsisi açıksa kapat; yeni dosyalarla yeniden başlat.
        Stop-TrayApp
        Enable-TrayAutoStart $BinDir
        $trayStarted = Start-TrayApp $BinDir
    }

    $added = Add-UserBinToPath $BinDir
    if ($env:Path -notmatch [regex]::Escape($BinDir)) {
        $env:Path = "$BinDir;$env:Path"
    }
    Broadcast-Environment

    Write-Ok "Kurulum tamam."
    Write-Host ""
    Write-Host "  Komut:       gaming"
    Write-Host "  Script:      $BinDir\gaming.ps1"
    Write-Host "  Sarmalayıcı: $BinDir\gaming.cmd"
    Write-Host "  Veriler:     $AppDataDir"
    Write-Host "               (config.json, playtime.json, cache.json, tray.log)"
    if ($iconCopied) { Write-Host "  Simge:       $BinDir\$IconName" }
    if ($NoTray) {
        Write-Host "  Tepsi:       kurulmadı (-NoTray)"
    } else {
        Write-Host "  Tepsi:       Windows ile otomatik açılır (HKCU Run: $TrayRunName)"
        if ($trayStarted) { Write-Host "               Şimdi başlatıldı: sağ alttaki simgeye tıklayın." }
    }
    if ($added) {
        Write-Host ""
        Write-WarnMsg "Kullanıcı PATH'ine $BinDir eklendi (yönetici gerekmez)."
        Write-WarnMsg "Yeni bir terminal açın (Hyper, CMD veya PowerShell). Açık pencerelerde 'gaming' görünmeyebilir."
    } else {
        Write-Host ""
        Write-Host "PATH zaten $BinDir içeriyor." -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "Denemek için yeni bir terminalde:"
    Write-Host "  gaming" -ForegroundColor Cyan
}

function Uninstall-Gaming {
    # Tepsiyi kapat, Windows ile başlatma kaydını sil.
    Stop-TrayApp
    Disable-TrayAutoStart
    Write-Info "Tepsi kapatıldı ve Windows ile başlatma kaydı silindi."

    $ourFiles = @(
        (Join-Path $BinDir 'gaming-tray.vbs'),
        (Join-Path $BinDir $IconName),
        (Join-Path $BinDir 'gaming.ps1'),
        (Join-Path $BinDir 'gaming.cmd'),
        (Join-Path $BinDir 'uninstall-gaming.ps1'),
        (Join-Path $BinDir 'install-gaming.ps1')
    )
    foreach ($f in $ourFiles) {
        if (Test-Path -LiteralPath $f) {
            Remove-Item -LiteralPath $f -Force
            Write-Info "Silindi: $f"
        }
    }

    $left = @()
    if (Test-Path -LiteralPath $BinDir) {
        $left = @(Get-ChildItem -LiteralPath $BinDir -Force -ErrorAction SilentlyContinue)
    }
    if ($left.Count -eq 0) {
        if (Remove-UserBinFromPath $BinDir) {
            Write-Info "PATH'ten kaldırıldı: $BinDir (klasör boştu)."
        }
        if (Test-Path -LiteralPath $BinDir) {
            Remove-Item -LiteralPath $BinDir -Force -ErrorAction SilentlyContinue
        }
    } else {
        Write-WarnMsg "$BinDir içinde başka dosyalar var; PATH olduğu gibi bırakıldı."
    }

    if ($Purge) {
        if (Test-Path -LiteralPath $AppDataDir) {
            Remove-Item -LiteralPath $AppDataDir -Recurse -Force
            Write-Info "Veriler silindi: $AppDataDir"
        }
    } else {
        if (Test-Path -LiteralPath $AppDataDir) {
            Write-Host "Oyun listesi ve süre kayıtları duruyor: $AppDataDir" -ForegroundColor DarkGray
            Write-Host "Onları da silmek için:  uninstall.ps1 -Purge" -ForegroundColor DarkGray
        }
    }

    Broadcast-Environment
    Write-Ok "Kaldırma tamam."
    Write-WarnMsg "Açık terminalleri kapatıp yeniden açın."
}

if ($env:GAMING_INSTALL_NO_MAIN -ne '1') {
    try {
        if ($Uninstall) { Uninstall-Gaming }
        else { Install-Gaming }
    } catch {
        Write-ErrMsg $_.Exception.Message
        exit 1
    }
}
