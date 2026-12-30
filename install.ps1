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

# Metinler: Türkçe => English. Dil gaming ayarından, yoksa Windows'tan alınır.
$script:EnglishText = @'
gaming.ps1 bulunamadı: {0} => gaming.ps1 not found: {0}
Klasör oluşturuldu: {0} => Folder created: {0}
{0} bulunamadı; tepsi simgesi varsayılan olacak. => {0} not found; the default tray icon will be used.
Kurulum tamam. => Installed.
Komut:       gaming => Command:     gaming
Veriler:     {0} => Data:        {0}
Simge:       {0} => Icon:        {0}
Sarmalayıcı: {0}\gaming.cmd => Wrapper:     {0}\gaming.cmd
Tepsi:       kurulmadı (-NoTray) => Tray:        not installed (-NoTray)
Tepsi:       Windows ile otomatik açılır (HKCU Run: {0}) => Tray:        starts with Windows (HKCU Run: {0})
Şimdi başlatıldı: sağ alttaki simgeye tıklayın. => Started now: click the icon at the bottom right.
Kullanıcı PATH'ine {0} eklendi (yönetici gerekmez). => {0} added to the user PATH (no administrator needed).
Yeni bir terminal açın (Hyper, CMD veya PowerShell). Açık pencerelerde 'gaming' görünmeyebilir. => Open a new terminal (Hyper, CMD or PowerShell). 'gaming' may be missing in windows that are already open.
PATH zaten {0} içeriyor. => PATH already contains {0}.
Denemek için yeni bir terminalde: => To try it, in a new terminal:
Tepsi kapatıldı ve Windows ile başlatma kaydı silindi. => The tray was closed and its start-with-Windows entry removed.
Silindi: {0} => Removed: {0}
PATH'ten kaldırıldı: {0} (klasör boştu). => Removed from PATH: {0} (the folder was empty).
{0} içinde başka dosyalar var; PATH olduğu gibi bırakıldı. => {0} holds other files; PATH was left as it is.
Veriler silindi: {0} => Data deleted: {0}
Oyun listesi ve süre kayıtları duruyor: {0} => The game list and play times are kept: {0}
Onları da silmek için:  uninstall.ps1 -Purge => To delete them too:  uninstall.ps1 -Purge
Kaldırma tamam. => Uninstalled.
Açık terminalleri kapatıp yeniden açın. => Close and reopen your terminals.
'@
$script:English = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::Ordinal)
foreach ($line in ($script:EnglishText -split "\r?\n")) {
    $cut = $line.IndexOf(' => ')
    if ($cut -gt 0) { $script:English[$line.Substring(0, $cut).Replace('\n', "`n")] = $line.Substring($cut + 4).Replace('\n', "`n") }
}

function L([string]$Text) {
    if ($script:Lang -ne 'en') { return $Text }
    $key = $Text.Trim()
    $en = ''
    if (-not $key -or -not $script:English.TryGetValue($key, [ref]$en)) { return $Text }
    return $Text.Replace($key, $en)
}

function Get-InstallLang {
    try {
        $s = Get-Content -LiteralPath (Join-Path $AppDataDir 'settings.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        if ($s.lang -eq 'tr' -or $s.lang -eq 'en') { return $s.lang }
    } catch { }
    if ((Get-UICulture).TwoLetterISOLanguageName -eq 'tr' -or (Get-Culture).TwoLetterISOLanguageName -eq 'tr') { return 'tr' }
    return 'en'
}
$script:Lang = Get-InstallLang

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
        throw ((L 'gaming.ps1 bulunamadı: {0}') -f $src)
    }

    if (-not (Test-Path -LiteralPath $BinDir)) {
        New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
        Write-Info ((L 'Klasör oluşturuldu: {0}') -f $BinDir)
    }

    # Eski sürümün tepsisi açıksa önce kapat: açık dosyaları (simge) kilitli tutabilir.
    if (-not $NoTray) { Stop-TrayApp }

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
        Write-WarnMsg ((L '{0} bulunamadı; tepsi simgesi varsayılan olacak.') -f $IconName)
    }

    $trayStarted = $false
    if (-not $NoTray) {
        Enable-TrayAutoStart $BinDir
        $trayStarted = Start-TrayApp $BinDir
    }

    $added = Add-UserBinToPath $BinDir
    if ($env:Path -notmatch [regex]::Escape($BinDir)) {
        $env:Path = "$BinDir;$env:Path"
    }
    Broadcast-Environment

    Write-Ok (L "Kurulum tamam.")
    Write-Host ""
    Write-Host (L "  Komut:       gaming")
    Write-Host ((L '  Script:      {0}\gaming.ps1') -f $BinDir)
    Write-Host ((L '  Sarmalayıcı: {0}\gaming.cmd') -f $BinDir)
    Write-Host ((L '  Veriler:     {0}') -f $AppDataDir)
    Write-Host "               (config.json, playtime.json, cache.json, tray.log)"
    if ($iconCopied) { Write-Host ((L '  Simge:       {0}') -f "$BinDir\$IconName") }
    if ($NoTray) {
        Write-Host (L "  Tepsi:       kurulmadı (-NoTray)")
    } else {
        Write-Host ((L '  Tepsi:       Windows ile otomatik açılır (HKCU Run: {0})') -f $TrayRunName)
        if ($trayStarted) { Write-Host (L "               Şimdi başlatıldı: sağ alttaki simgeye tıklayın.") }
    }
    if ($added) {
        Write-Host ""
        Write-WarnMsg ((L 'Kullanıcı PATH''ine {0} eklendi (yönetici gerekmez).') -f $BinDir)
        Write-WarnMsg (L "Yeni bir terminal açın (Hyper, CMD veya PowerShell). Açık pencerelerde 'gaming' görünmeyebilir.")
    } else {
        Write-Host ""
        Write-Host ((L 'PATH zaten {0} içeriyor.') -f $BinDir) -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host (L "Denemek için yeni bir terminalde:")
    Write-Host "  gaming" -ForegroundColor Cyan
}

function Uninstall-Gaming {
    # Tepsiyi kapat, Windows ile başlatma kaydını sil.
    Stop-TrayApp
    Disable-TrayAutoStart
    Write-Info (L "Tepsi kapatıldı ve Windows ile başlatma kaydı silindi.")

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
            Write-Info ((L 'Silindi: {0}') -f $f)
        }
    }

    $left = @()
    if (Test-Path -LiteralPath $BinDir) {
        $left = @(Get-ChildItem -LiteralPath $BinDir -Force -ErrorAction SilentlyContinue)
    }
    if ($left.Count -eq 0) {
        if (Remove-UserBinFromPath $BinDir) {
            Write-Info ((L 'PATH''ten kaldırıldı: {0} (klasör boştu).') -f $BinDir)
        }
        if (Test-Path -LiteralPath $BinDir) {
            Remove-Item -LiteralPath $BinDir -Force -ErrorAction SilentlyContinue
        }
    } else {
        Write-WarnMsg ((L '{0} içinde başka dosyalar var; PATH olduğu gibi bırakıldı.') -f $BinDir)
    }

    if ($Purge) {
        if (Test-Path -LiteralPath $AppDataDir) {
            Remove-Item -LiteralPath $AppDataDir -Recurse -Force
            Write-Info ((L 'Veriler silindi: {0}') -f $AppDataDir)
        }
    } else {
        if (Test-Path -LiteralPath $AppDataDir) {
            Write-Host ((L 'Oyun listesi ve süre kayıtları duruyor: {0}') -f $AppDataDir) -ForegroundColor DarkGray
            Write-Host (L "Onları da silmek için:  uninstall.ps1 -Purge") -ForegroundColor DarkGray
        }
    }

    Broadcast-Environment
    Write-Ok (L "Kaldırma tamam.")
    Write-WarnMsg (L "Açık terminalleri kapatıp yeniden açın.")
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
