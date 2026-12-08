#Requires -Version 5.1
<#
.SYNOPSIS
    gaming — PC oyun listesi ve başlatıcı.
.DESCRIPTION
    Steam, Epic, Riot ve elle eklenen oyunları listeler; en çok oynanan en üstte.
    Veriler: %APPDATA%\gaming
#>
[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ArgsRest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# --- Constants ---------------------------------------------------------------

$script:AppDataDir = Join-Path $env:APPDATA 'gaming'
$script:ConfigPath = Join-Path $script:AppDataDir 'config.json'
$script:PlaytimePath = Join-Path $script:AppDataDir 'playtime.json'
$script:CachePath = Join-Path $script:AppDataDir 'cache.json'
$script:MutexName = 'Local\GamingCmdPlaytimeLock'

$script:GenericExeNames = @(
    'game', 'games', 'launcher', 'start', 'startgame', 'play', 'client',
    'app', 'bin', 'runner', 'application'
)

$script:IgnoreProcessNames = @(
    'steam', 'steamwebhelper', 'steamservice', 'steamerrorreporter',
    'epicgameslauncher', 'epicwebhelper', 'epicgamesupdater',
    'unitycrashhandler', 'unitycrashhandler64', 'unitycrashhandler32',
    'crashreportclient', 'crashpad_handler', 'werfault',
    'easyanticheat', 'easyanticheat_eos', 'eac_launcher',
    'battleye', 'beagentservice',
    'riotclientservices', 'riotclient', 'riotclientux', 'riotclientcrashhandler'
)

# --- Console ----------------------------------------------------------------

function Initialize-Console {
    try {
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
        $script:OutputEncoding = [System.Text.Encoding]::UTF8
        if ($env:OS -match 'Windows') {
            try { chcp 65001 > $null } catch { }
        }
    } catch { }
}

function Write-Info([string]$Message) { Write-Host $Message -ForegroundColor Cyan }
function Write-Ok([string]$Message)   { Write-Host $Message -ForegroundColor Green }
function Write-WarnMsg([string]$Message) { Write-Host $Message -ForegroundColor Yellow }
function Write-ErrMsg([string]$Message)  { Write-Host $Message -ForegroundColor Red }

function Ensure-AppDataDir {
    if (-not (Test-Path -LiteralPath $script:AppDataDir)) {
        New-Item -ItemType Directory -Path $script:AppDataDir -Force | Out-Null
    }
}

# --- JSON / config ----------------------------------------------------------

function ConvertFrom-JsonSafe([string]$Text) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    return ($Text | ConvertFrom-Json)
}


function Get-NoteProperty($Object, [string]$Name, $Default = $null) {
    if ($null -eq $Object) { return $Default }
    if ($Object.PSObject.Properties.Name -contains $Name) {
        $value = $Object.$Name
        if ($null -eq $value) { return $Default }
        return $value
    }
    return $Default
}

function Read-JsonFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
        return ConvertFrom-JsonSafe $raw
    } catch {
        return $null
    }
}

function Write-JsonFile([string]$Path, $Object) {
    Ensure-AppDataDir
    $json = $Object | ConvertTo-Json -Depth 8
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($Path, $json, $utf8NoBom)
}

function Get-DefaultConfig {
    return [pscustomobject]@{
        manual     = @()
        directExes = [pscustomobject]@{}
    }
}

function Get-Config {
    $cfg = Read-JsonFile $script:ConfigPath
    if ($null -eq $cfg) { return Get-DefaultConfig }
    if (-not ($cfg.PSObject.Properties.Name -contains 'manual')) {
        $cfg | Add-Member -NotePropertyName manual -NotePropertyValue @()
    }
    if (-not ($cfg.PSObject.Properties.Name -contains 'directExes')) {
        $cfg | Add-Member -NotePropertyName directExes -NotePropertyValue ([pscustomobject]@{})
    }
    if ($null -eq $cfg.manual) { $cfg.manual = @() }
    if ($cfg.manual -isnot [System.Array] -and $null -ne $cfg.manual) {
        $cfg.manual = @($cfg.manual)
    }
    return $cfg
}

function Save-Config($Config) {
    Write-JsonFile $script:ConfigPath $Config
}

function Get-DirectExeMap($Config) {
    $map = @{}
    if ($null -eq $Config.directExes) { return $map }
    $Config.directExes.PSObject.Properties | ForEach-Object {
        $map[$_.Name] = [string]$_.Value
    }
    return $map
}

function Set-DirectExe($Config, [string]$Key, [string]$Path) {
    $map = Get-DirectExeMap $Config
    $map[$Key] = $Path
    $obj = [pscustomobject]@{}
    foreach ($k in ($map.Keys | Sort-Object)) {
        $obj | Add-Member -NotePropertyName $k -NotePropertyValue $map[$k]
    }
    $Config.directExes = $obj
    Save-Config $Config
}

# --- Playtime file (locked) -------------------------------------------------

function Get-DefaultPlaytime {
    return [pscustomobject]@{ games = [pscustomobject]@{} }
}

function Convert-PlaytimeToMap($Data) {
    $map = @{}
    if ($null -eq $Data -or $null -eq $Data.games) { return $map }
    $Data.games.PSObject.Properties | ForEach-Object {
        $map[$_.Name] = $_.Value
    }
    return $map
}

function Invoke-WithPlaytimeLock([scriptblock]$Action) {
    $createdNew = $false
    $mutex = New-Object System.Threading.Mutex($false, $script:MutexName, [ref]$createdNew)
    $got = $false
    try {
        $got = $mutex.WaitOne(10000)
        if (-not $got) { throw "playtime.json kilitlenemedi (zaman aşımı)." }
        return & $Action
    } finally {
        if ($got) { $mutex.ReleaseMutex() | Out-Null }
        $mutex.Dispose()
    }
}

function Get-TrackedPlaytimeMap {
    $data = Read-JsonFile $script:PlaytimePath
    return Convert-PlaytimeToMap $data
}

function Add-TrackedPlaytime {
    param(
        [Parameter(Mandatory = $true)][string]$Key,
        [Parameter(Mandatory = $true)][double]$Minutes,
        [string]$Name
    )
    if ($Minutes -le 0) { return }
    Invoke-WithPlaytimeLock {
        $data = Read-JsonFile $script:PlaytimePath
        if ($null -eq $data) { $data = Get-DefaultPlaytime }
        if ($null -eq $data.games) { $data.games = [pscustomobject]@{} }
        $entry = $null
        if ($data.games.PSObject.Properties.Name -contains $Key) {
            $entry = $data.games.$Key
        }
        if ($null -eq $entry) {
            $entry = [pscustomobject]@{
                minutes    = [math]::Round($Minutes, 2)
                lastPlayed = (Get-Date).ToString('o')
                name       = $Name
            }
            $data.games | Add-Member -NotePropertyName $Key -NotePropertyValue $entry -Force
        } else {
            $current = 0.0
            if ($entry.PSObject.Properties.Name -contains 'minutes') {
                $current = [double]$entry.minutes
            }
            $entry.minutes = [math]::Round($current + $Minutes, 2)
            $entry.lastPlayed = (Get-Date).ToString('o')
            if ($Name -and -not (Get-NoteProperty $entry 'name' $null)) { $entry | Add-Member -NotePropertyName name -NotePropertyValue $Name -Force }
        }
        Write-JsonFile $script:PlaytimePath $data
    } | Out-Null
}

# --- Name formatting --------------------------------------------------------

function ConvertTo-NiceName([string]$Raw) {
    if ([string]::IsNullOrWhiteSpace($Raw)) { return $Raw }
    $s = $Raw
    $s = $s -replace '(?i)[_\-\.]+', ' '
    $s = $s -replace '(?i)\s*(Win64|Win32)\s*Shipping\s*$', ''
    $s = $s -replace '(?i)\s+Shipping\s*$', ''
    $s = $s -replace '\s+', ' '
    $s = $s.Trim()
    $textInfo = [cultureinfo]::GetCultureInfo('en-US').TextInfo
    $s = $textInfo.ToTitleCase($s.ToLower())
    $s = [regex]::Replace($s, '(?i)\b(Iv|Iii|Ii|Viii|Vii|Vi|Ix|Xi|Xii|Xiii|Xiv|Xv)\b', {
        param($m) $m.Value.ToUpper()
    })
    return $s
}

function Test-GenericExeName([string]$BaseName) {
    $n = $BaseName.Trim()
    if ([string]::IsNullOrWhiteSpace($n)) { return $true }
    if ($n.Length -le 2) { return $true }
    $lower = $n.ToLowerInvariant()
    if ($script:GenericExeNames -contains $lower) { return $true }
    if ($lower -match '(?i)(win(64|32)[-_ ]?shipping)$') { return $true }
    if ($lower -match '(?i)(launcher|crashhandler)$') { return $true }
    return $false
}

function Get-DefaultGameNameFromPath([string]$Path) {
    $ext = [System.IO.Path]::GetExtension($Path)
    if (Test-PspExtension $Path) { return (Get-PspDisplayName $Path) }
    $base = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $folder = [System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($Path))

    if ($ext -match '^\.lnk$') {
        if (-not (Test-GenericExeName $base)) {
            return ConvertTo-NiceName $base
        }
    }

    if (-not (Test-GenericExeName $base)) {
        return ConvertTo-NiceName $base
    }
    if (-not [string]::IsNullOrWhiteSpace($folder)) {
        return ConvertTo-NiceName $folder
    }
    return ConvertTo-NiceName $base
}

function Resolve-ShortcutTarget([string]$Path) {
    if ([System.IO.Path]::GetExtension($Path) -notmatch '^\.lnk$') { return $Path }
    try {
        $sh = New-Object -ComObject WScript.Shell
        $sc = $sh.CreateShortcut($Path)
        if ($sc.TargetPath) { return $sc.TargetPath }
    } catch { }
    return $Path
}

function Test-SupportedLaunchPath([string]$Path, [ref]$ErrorMessage) {
    if (-not (Test-Path -LiteralPath $Path)) {
        $ErrorMessage.Value = "Yol bulunamadı: $Path"
        return $false
    }
    $item = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($item.PSIsContainer) {
        $ErrorMessage.Value = "Bir klasör değil, bir .exe / .lnk / .bat / .iso / .cso dosyası verin: $Path"
        return $false
    }
    $ext = $item.Extension.ToLowerInvariant()
    if (@('.exe', '.lnk', '.bat', '.iso', '.cso', '.chd') -notcontains $ext) {
        $ErrorMessage.Value = "Desteklenen uzantılar: .exe, .lnk, .bat, .iso, .cso, .chd (gelen: $ext)"
        return $false
    }
    $ErrorMessage.Value = $null
    return $true
}

# --- Steam / Epic discovery -------------------------------------------------

function Get-SteamRoot {
    $candidates = @(
        'HKCU:\Software\Valve\Steam',
        'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam',
        'HKLM:\SOFTWARE\Valve\Steam'
    )
    foreach ($key in $candidates) {
        if (-not (Test-Path $key)) { continue }
        $props = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
        if ($null -eq $props) { continue }
        if ($props.PSObject.Properties.Name -contains 'SteamExe' -and $props.SteamExe) {
            $exe = [string]$props.SteamExe
            if (Test-Path -LiteralPath $exe) {
                return [pscustomobject]@{
                    Exe  = $exe
                    Root = [System.IO.Path]::GetDirectoryName($exe)
                }
            }
        }
        if ($props.PSObject.Properties.Name -contains 'SteamPath' -and $props.SteamPath) {
            $root = [string]$props.SteamPath
            $exe = Join-Path $root 'steam.exe'
            if (Test-Path -LiteralPath $exe) {
                return [pscustomobject]@{ Exe = $exe; Root = $root }
            }
        }
        if ($props.PSObject.Properties.Name -contains 'InstallPath' -and $props.InstallPath) {
            $root = [string]$props.InstallPath
            $exe = Join-Path $root 'steam.exe'
            if (Test-Path -LiteralPath $exe) {
                return [pscustomobject]@{ Exe = $exe; Root = $root }
            }
        }
    }
    return $null
}

function Get-VdfValue([string]$Text, [string]$Key) {
    $m = [regex]::Match($Text, ('"{0}"\s+"([^"]*)"' -f [regex]::Escape($Key)))
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}

function Get-SteamLibraryPaths([string]$SteamRoot) {
    $paths = New-Object System.Collections.Generic.List[string]
    $steamapps = Join-Path $SteamRoot 'steamapps'
    if (Test-Path -LiteralPath $steamapps) { $paths.Add($steamapps) | Out-Null }

    $vdf = Join-Path $steamapps 'libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        $text = [System.IO.File]::ReadAllText($vdf)
        foreach ($m in [regex]::Matches($text, '"path"\s+"([^"]+)"')) {
            $lib = $m.Groups[1].Value -replace '\\\\', '\'
            $sa = Join-Path $lib 'steamapps'
            if ((Test-Path -LiteralPath $sa) -and -not $paths.Contains($sa)) {
                $paths.Add($sa) | Out-Null
            }
        }
        foreach ($m in [regex]::Matches($text, '"\d+"\s+"([A-Za-z]:[^"]+)"')) {
            $lib = $m.Groups[1].Value -replace '\\\\', '\'
            $sa = Join-Path $lib 'steamapps'
            if ((Test-Path -LiteralPath $sa) -and -not $paths.Contains($sa)) {
                $paths.Add($sa) | Out-Null
            }
        }
    }
    return $paths
}

function Test-SteamNonGame([string]$Name, [string]$AppId) {
    if ([string]::IsNullOrWhiteSpace($Name)) { return $true }
    $skipIds = @('228980', '1070560', '1391110', '1493710', '1628350', '2180100', '2805730')
    if ($skipIds -contains $AppId) { return $true }
    if ($Name -match '(?i)(Steamworks Common Redistributables|Proton |Steam Linux Runtime|SteamVR|DirectX|VC\+\+ |Visual C\+\+|Dedicated Server|Server Dedicated|SDK|Soundtrack|Playtest)') {
        return $true
    }
    return $false
}

function Get-SteamGames {
    $list = @()
    $steam = Get-SteamRoot
    if ($null -eq $steam) { return $list }
    $libs = Get-SteamLibraryPaths $steam.Root
    foreach ($sa in $libs) {
        $manifests = Get-ChildItem -LiteralPath $sa -Filter 'appmanifest_*.acf' -ErrorAction SilentlyContinue
        foreach ($mf in @($manifests)) {
            try {
                $text = [System.IO.File]::ReadAllText($mf.FullName)
            } catch { continue }
            $appId = Get-VdfValue $text 'appid'
            $name  = Get-VdfValue $text 'name'
            $state = Get-VdfValue $text 'StateFlags'
            $dir   = Get-VdfValue $text 'installdir'
            if ([string]::IsNullOrWhiteSpace($appId)) {
                $appId = [regex]::Match($mf.Name, 'appmanifest_(\d+)\.acf').Groups[1].Value
            }
            if (Test-SteamNonGame $name $appId) { continue }
            $stateNum = 0
            if ($state) { [void][int]::TryParse($state, [ref]$stateNum) }
            if ($stateNum -ne 0 -and ($stateNum -band 4) -eq 0 -and ($stateNum -band 1) -eq 0) {
                continue
            }
            $installDir = $null
            if ($dir) {
                $candidate = Join-Path (Join-Path $sa 'common') $dir
                if (Test-Path -LiteralPath $candidate) { $installDir = $candidate }
            }
            $key = "steam:$appId"
            $list += [pscustomobject]@{
                Key        = $key
                Name       = $name
                Source     = 'Steam'
                AppId      = $appId
                Exe        = $null
                InstallDir = $installDir
                Path       = $installDir
            }
        }
    }
    return $list
}

function Get-EpicManifestDir {
    $pdir = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests'
    if (Test-Path -LiteralPath $pdir) { return $pdir }
    return $null
}

function Get-EpicGames {
    $list = @()
    $dir = Get-EpicManifestDir
    if (-not $dir) { return $list }
    $items = Get-ChildItem -LiteralPath $dir -Filter '*.item' -ErrorAction SilentlyContinue
    foreach ($f in @($items)) {
        try { $m = Read-JsonFile $f.FullName } catch { continue }
        if ($null -eq $m) { continue }
        $display = $null
        foreach ($prop in @('DisplayName', 'AppName')) {
            if ($m.PSObject.Properties.Name -contains $prop -and $m.$prop) {
                $display = [string]$m.$prop
                break
            }
        }
        if ([string]::IsNullOrWhiteSpace($display)) { continue }
        $incomplete = $false
        if ($m.PSObject.Properties.Name -contains 'bIsIncompleteInstall') {
            $incomplete = [bool]$m.bIsIncompleteInstall
        }
        if ($incomplete) { continue }
        if ($display -match '(?i)(Unreal Engine|Epic Online Services|Epic Games Launcher)') { continue }

        $ns = [string](Get-NoteProperty $m 'CatalogNamespace' '')
        $cat = [string](Get-NoteProperty $m 'CatalogItemId' '')
        $app = [string](Get-NoteProperty $m 'AppName' '')
        if ([string]::IsNullOrWhiteSpace($app)) { $app = [string](Get-NoteProperty $m 'MainGameAppName' '') }
        $key = "epic:$ns`:$cat`:$app"

        $install = $null
        if ($m.PSObject.Properties.Name -contains 'InstallLocation') { $install = [string]$m.InstallLocation }
        $exeRel = $null
        if ($m.PSObject.Properties.Name -contains 'LaunchExecutable') { $exeRel = [string]$m.LaunchExecutable }
        $exe = $null
        if ($install -and $exeRel) {
            $combined = Join-Path $install $exeRel
            if (Test-Path -LiteralPath $combined) { $exe = $combined }
        }

        $list += [pscustomobject]@{
            Key        = $key
            Name       = $display
            Source     = 'Epic'
            AppId      = $app
            Namespace  = $ns
            CatalogId  = $cat
            AppName    = $app
            Exe        = $exe
            InstallDir = $install
            Path       = $(if ($exe) { $exe } else { $install })
        }
    }
    return $list
}


function Get-RiotDataRoot {
    if ($env:GAMING_RIOT_ROOT -and -not [string]::IsNullOrWhiteSpace($env:GAMING_RIOT_ROOT)) {
        return $env:GAMING_RIOT_ROOT
    }
    $pd = $env:ProgramData
    if ([string]::IsNullOrWhiteSpace($pd)) { $pd = 'C:\ProgramData' }
    return (Join-Path $pd 'Riot Games')
}

function ConvertTo-ExistingFilePath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $norm = $Path.Trim().Trim('"').Replace('/', '\')
    try {
        if (Test-Path -LiteralPath $norm) { return [System.IO.Path]::GetFullPath($norm) }
    } catch { }
    return $null
}

function Get-RiotClientExe {
    $root = Get-RiotDataRoot
    $jsonPath = Join-Path $root 'RiotClientInstalls.json'
    if (-not (Test-Path -LiteralPath $jsonPath)) { return $null }
    try {
        $data = Read-JsonFile $jsonPath
    } catch { return $null }
    if ($null -eq $data) { return $null }
    foreach ($prop in @('rc_live', 'rc_default', 'rc_beta')) {
        $cand = [string](Get-NoteProperty $data $prop '')
        $full = ConvertTo-ExistingFilePath $cand
        if ($full) { return $full }
    }
    return $null
}

function Get-YamlScalar([string]$Text, [string]$Key) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $rx = '(?m)^\s*{0}\s*:\s*(.+?)\s*$' -f [regex]::Escape($Key)
    $m = [regex]::Match($Text, $rx)
    if (-not $m.Success) { return $null }
    $v = $m.Groups[1].Value.Trim()
    if (($v.StartsWith('"') -and $v.EndsWith('"')) -or ($v.StartsWith("'") -and $v.EndsWith("'"))) {
        if ($v.Length -ge 2) { $v = $v.Substring(1, $v.Length - 2) }
    }
    return $v
}

function Get-RiotProductMap {
    return @{
        'league_of_legends' = [pscustomobject]@{ Display = 'League of Legends'; Watch = @('LeagueClient.exe', 'League of Legends.exe', 'Game\League of Legends.exe') }
        'valorant'          = [pscustomobject]@{ Display = 'VALORANT'; Watch = @('VALORANT.exe', 'live\VALORANT.exe', 'ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe') }
        'bacon'             = [pscustomobject]@{ Display = 'Legends of Runeterra'; Watch = @('LoR.exe', 'live\LoR.exe', 'Legends of Runeterra.exe') }
        'lion'              = [pscustomobject]@{ Display = '2XKO'; Watch = @('2XKO.exe', '2XKO-Win64-Shipping.exe') }
        '2xko'              = [pscustomobject]@{ Display = '2XKO'; Watch = @('2XKO.exe', '2XKO-Win64-Shipping.exe') }
    }
}

function Find-RiotWatchExe([string]$InstallDir, [string[]]$Relatives) {
    if ([string]::IsNullOrWhiteSpace($InstallDir) -or -not (Test-Path -LiteralPath $InstallDir)) { return $null }
    foreach ($rel in @($Relatives)) {
        if ([string]::IsNullOrWhiteSpace($rel)) { continue }
        $cand = Join-Path $InstallDir $rel
        if (Test-Path -LiteralPath $cand) { return $cand }
    }
    # Cheap fallback: well-known client names in the install root only (no deep scan here).
    foreach ($name in @('LeagueClient.exe', 'VALORANT.exe', 'LoR.exe', '2XKO.exe')) {
        $cand = Join-Path $InstallDir $name
        if (Test-Path -LiteralPath $cand) { return $cand }
    }
    return $null
}

function Get-RiotGames {
    $list = @()
    try {
        $root = Get-RiotDataRoot
        $client = Get-RiotClientExe
        $metaRoot = Join-Path $root 'Metadata'
        if (-not (Test-Path -LiteralPath $metaRoot)) { return $list }

        $wanted = Get-RiotProductMap
        # Prefer live over other patchlines if both exist.
        $byProduct = @{}
        $dirs = @(Get-ChildItem -LiteralPath $metaRoot -Directory -ErrorAction SilentlyContinue)
        foreach ($dir in $dirs) {
            $folder = $dir.Name
            $dot = $folder.LastIndexOf('.')
            if ($dot -le 0) { continue }
            $product = $folder.Substring(0, $dot).ToLowerInvariant()
            $patchline = $folder.Substring($dot + 1)
            if (-not $wanted.ContainsKey($product)) { continue }
            if ($product -match '^(riot_client|value)$') { continue }

            $yaml = Join-Path $dir.FullName ($folder + '.product_settings.yaml')
            if (-not (Test-Path -LiteralPath $yaml)) {
                $alt = Get-ChildItem -LiteralPath $dir.FullName -Filter '*.product_settings.yaml' -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($alt) { $yaml = $alt.FullName } else { continue }
            }
            try {
                $text = [System.IO.File]::ReadAllText($yaml)
            } catch { continue }
            $install = Get-YamlScalar $text 'product_install_full_path'
            $installFull = ConvertTo-ExistingFilePath $install
            if (-not $installFull) { continue }

            $entry = [pscustomobject]@{
                Product   = $product
                Patchline = $patchline
                Install   = $installFull
                YamlMtime = (Get-Item -LiteralPath $yaml).LastWriteTimeUtc.Ticks
            }
            if (-not $byProduct.ContainsKey($product)) {
                $byProduct[$product] = $entry
            } else {
                $existing = $byProduct[$product]
                if ($existing.Patchline -ne 'live' -and $patchline -eq 'live') {
                    $byProduct[$product] = $entry
                }
            }
        }

        if (-not $client) {
            # Installed products but no client exe: skip launchable entries rather than crash.
            return $list
        }

        foreach ($product in ($byProduct.Keys | Sort-Object)) {
            $info = $wanted[$product]
            $row = $byProduct[$product]
            $watch = Find-RiotWatchExe $row.Install @($info.Watch)
            $patch = $row.Patchline
            if ([string]::IsNullOrWhiteSpace($patch)) { $patch = 'live' }
            $display = $info.Display
            $key = "riot:${product}:${patch}"
            $list += [pscustomobject]@{
                Key         = $key
                Name        = $display
                Source      = 'Riot'
                AppId       = $product
                Namespace   = $null
                CatalogId   = $null
                AppName     = $product
                Exe         = $watch
                InstallDir  = $row.Install
                Path        = $client
                Product     = $product
                Patchline   = $patch
                RiotClient  = $client
                WatchExe    = $watch
            }
            if ($product -eq 'league_of_legends') {
                $list += [pscustomobject]@{
                    Key         = "riot:${product}:${patch}:tft"
                    Name        = 'Teamfight Tactics'
                    Source      = 'Riot'
                    AppId       = $product
                    Namespace   = $null
                    CatalogId   = $null
                    AppName     = $product
                    Exe         = $watch
                    InstallDir  = $row.Install
                    Path        = $client
                    Product     = $product
                    Patchline   = $patch
                    RiotClient  = $client
                    WatchExe    = $watch
                }
            }
        }
    } catch {
        # Missing or unreadable Riot install must not crash the list.
        return @()
    }
    return $list
}

function Get-RiotSignaturePart {
    $parts = New-Object System.Collections.Generic.List[string]
    try {
        $root = Get-RiotDataRoot
        $jsonPath = Join-Path $root 'RiotClientInstalls.json'
        if (Test-Path -LiteralPath $jsonPath) {
            $parts.Add("riotjson|$((Get-Item -LiteralPath $jsonPath).LastWriteTimeUtc.Ticks)") | Out-Null
        } else {
            $parts.Add('riotjson|0') | Out-Null
        }
        $meta = Join-Path $root 'Metadata'
        if (Test-Path -LiteralPath $meta) {
            $parts.Add("riotmeta|$((Get-Item -LiteralPath $meta).LastWriteTimeUtc.Ticks)") | Out-Null
            $dirs = @(Get-ChildItem -LiteralPath $meta -Directory -ErrorAction SilentlyContinue)
            foreach ($d in $dirs) {
                $parts.Add("riotdir|$($d.Name)|$($d.LastWriteTimeUtc.Ticks)") | Out-Null
            }
        } else {
            $parts.Add('riotmeta|0') | Out-Null
        }
    } catch {
        $parts.Add('riot|err') | Out-Null
    }
    return ($parts -join ';')
}
function Get-ManualGames($Config) {
    $list = @()
    foreach ($item in @($Config.manual)) {
        if ($null -eq $item) { continue }
        $name = [string]$item.name
        $path = [string]$item.path
        if ([string]::IsNullOrWhiteSpace($name) -or [string]::IsNullOrWhiteSpace($path)) { continue }
        $key = "manual:$name"
        $exe = $path
        try { $exe = Resolve-ShortcutTarget $path } catch { }
        $install = $null
        if ($exe) { $install = [System.IO.Path]::GetDirectoryName($exe) }
        $list += [pscustomobject]@{
            Key        = $key
            Name       = $name
            Source     = 'Manual'
            AppId      = $null
            Exe        = $exe
            InstallDir = $install
            Path       = $path
        }
    }
    return $list
}

# --- PSP (PPSSPP) ------------------------------------------------------------

function Test-PspExtension([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    return (@('.iso', '.cso', '.chd') -contains $ext)
}

function Test-PspGame($Game) {
    if ($null -eq $Game) { return $false }
    $src = [string](Get-NoteProperty $Game 'Source' '')
    if ($src -eq 'PSP') { return $true }
    if ($src -eq 'Manual') { return (Test-PspExtension ([string](Get-NoteProperty $Game 'Path' ''))) }
    return $false
}

function Get-PspDisplayName([string]$Path) {
    $base = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $n = ($base -replace '_', ' ') -replace '\s+', ' '
    $n = $n.Trim()
    if ([string]::IsNullOrWhiteSpace($n)) { $n = [System.IO.Path]::GetFileName($Path) }
    return $n
}

function Get-PspGameKey([string]$Path) {
    $full = $Path
    try { $full = [System.IO.Path]::GetFullPath($Path) } catch { }
    return ('psp:' + $full.ToLowerInvariant())
}

# Reads [Recent] FileNameN (N=0 is newest) and [General] CurrentDirectory from ppsspp.ini text.
function ConvertFrom-PpssppIni([string]$Text) {
    $recent = @()
    $dir = ''
    if (-not [string]::IsNullOrWhiteSpace($Text)) {
        $section = ''
        $clean = $Text.TrimStart([char]0xFEFF)
        foreach ($line in ($clean -split "`r?`n")) {
            $l = $line.Trim()
            if ($l -eq '' -or $l.StartsWith(';') -or $l.StartsWith('#')) { continue }
            if ($l -match '^\[(.+)\]$') { $section = $Matches[1].Trim().ToLowerInvariant(); continue }
            $eq = $l.IndexOf('=')
            if ($eq -lt 1) { continue }
            $k = $l.Substring(0, $eq).Trim()
            $v = $l.Substring($eq + 1).Trim()
            if ($v -eq '') { continue }
            if ($section -eq 'recent' -and $k -match '^(?i)FileName(\d+)$') {
                $recent += [pscustomobject]@{ Idx = [int]$Matches[1]; Path = $v }
            } elseif ($section -eq 'general' -and $k -ieq 'CurrentDirectory') {
                $dir = $v
            }
        }
    }
    $ordered = @($recent | Sort-Object Idx | ForEach-Object { [string]$_.Path })
    return [pscustomobject]@{ Recent = $ordered; CurrentDirectory = $dir }
}

function Get-PspImageFilesInDir([string]$Dir, [int]$Max = 500) {
    if ([string]::IsNullOrWhiteSpace($Dir)) { return @() }
    try {
        if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return @() }
        $files = @(Get-ChildItem -LiteralPath $Dir -File -ErrorAction SilentlyContinue |
            Where-Object { Test-PspExtension $_.Name } |
            Sort-Object Name |
            Select-Object -First $Max)
        return @($files | ForEach-Object { [string]$_.FullName })
    } catch { return @() }
}

function Get-PpssppExeCandidates {
    $list = New-Object System.Collections.Generic.List[string]
    $add = {
        param($p)
        if (-not [string]::IsNullOrWhiteSpace($p) -and -not $list.Contains($p)) { $list.Add($p) }
    }
    $addDir = {
        param($d)
        if ([string]::IsNullOrWhiteSpace($d)) { return }
        & $add ([System.IO.Path]::Combine($d, 'PPSSPPWindows64.exe'))
        & $add ([System.IO.Path]::Combine($d, 'PPSSPPWindows.exe'))
    }
    # Registry (best effort; keys differ between installers).
    try {
        foreach ($rk in @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\PPSSPPWindows64.exe',
            'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\PPSSPPWindows64.exe',
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\PPSSPPWindows.exe')) {
            if (Test-Path -LiteralPath $rk) {
                $item = Get-ItemProperty -LiteralPath $rk -ErrorAction SilentlyContinue
                if ($item) { & $add ([string](Get-NoteProperty $item '(default)' '')) }
            }
        }
        foreach ($uk in @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\PPSSPP',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\PPSSPP',
            'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\PPSSPP')) {
            if (Test-Path -LiteralPath $uk) {
                $item = Get-ItemProperty -LiteralPath $uk -ErrorAction SilentlyContinue
                if ($item) {
                    & $addDir ([string](Get-NoteProperty $item 'InstallLocation' ''))
                    $icon = [string](Get-NoteProperty $item 'DisplayIcon' '')
                    if ($icon) { & $addDir ([System.IO.Path]::GetDirectoryName($icon.Trim('"').Split(',')[0])) }
                }
            }
        }
    } catch { }
    # PATH
    foreach ($n in @('PPSSPPWindows64.exe', 'PPSSPPWindows.exe')) {
        try {
            $cmd = Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($cmd) { & $add ([string]$cmd.Source) }
        } catch { }
    }
    # Common install folders
    foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($root) { & $addDir ([System.IO.Path]::Combine($root, 'PPSSPP')) }
    }
    if ($env:LOCALAPPDATA) { & $addDir ([System.IO.Path]::Combine($env:LOCALAPPDATA, 'Programs\PPSSPP')) }
    if ($env:USERPROFILE) { & $addDir ([System.IO.Path]::Combine($env:USERPROFILE, 'PPSSPP')) }
    & $addDir 'C:\PPSSPP'
    & $addDir 'D:\PPSSPP'
    return [string[]]@($list)
}

function Find-PpssppExe([string[]]$Candidates = $null) {
    if ($null -eq $Candidates) { $Candidates = Get-PpssppExeCandidates }
    foreach ($c in @($Candidates)) {
        if ([string]::IsNullOrWhiteSpace($c)) { continue }
        try {
            if (Test-Path -LiteralPath $c -PathType Leaf) { return [System.IO.Path]::GetFullPath($c) }
        } catch { }
    }
    return $null
}

function Get-PpssppIniPaths([string]$ExeDir) {
    $list = New-Object System.Collections.Generic.List[string]
    $add = {
        param($p)
        if ([string]::IsNullOrWhiteSpace($p)) { return }
        foreach ($x in $list) { if ($x -ieq $p) { return } }
        $list.Add($p)
    }
    $tail = 'PPSSPP\PSP\SYSTEM\ppsspp.ini'
    if (-not [string]::IsNullOrWhiteSpace($ExeDir)) {
        & $add ([System.IO.Path]::Combine($ExeDir, 'memstick\PSP\SYSTEM\ppsspp.ini'))
    }
    $docs = ''
    try { $docs = [Environment]::GetFolderPath('MyDocuments') } catch { }
    if (-not [string]::IsNullOrWhiteSpace($docs)) { & $add ([System.IO.Path]::Combine($docs, $tail)) }
    if ($env:USERPROFILE) { & $add ([System.IO.Path]::Combine($env:USERPROFILE, 'Documents', $tail)) }
    if ($env:OneDrive) { & $add ([System.IO.Path]::Combine($env:OneDrive, 'Documents', $tail)) }
    if ($HOME) { & $add ([System.IO.Path]::Combine($HOME, 'Documents', $tail)) }
    return [string[]]@($list)
}

function Get-PspGamesFromSources([string]$PpssppExe, [string[]]$IniPaths) {
    $out = @()
    if ([string]::IsNullOrWhiteSpace($PpssppExe) -or -not (Test-Path -LiteralPath $PpssppExe)) { return $out }
    $seen = @{}
    $images = New-Object System.Collections.Generic.List[string]
    $dirs = New-Object System.Collections.Generic.List[string]
    foreach ($ini in @($IniPaths)) {
        if ([string]::IsNullOrWhiteSpace($ini) -or -not (Test-Path -LiteralPath $ini)) { continue }
        $parsed = $null
        try { $parsed = ConvertFrom-PpssppIni ([System.IO.File]::ReadAllText($ini)) } catch { continue }
        foreach ($r in @($parsed.Recent)) {
            try {
                if ($r -and (Test-Path -LiteralPath $r -PathType Leaf)) { $images.Add([string]$r) }
            } catch { }
        }
        if ($parsed.CurrentDirectory) { $dirs.Add([string]$parsed.CurrentDirectory) }
    }
    foreach ($d in $dirs) {
        foreach ($f in @(Get-PspImageFilesInDir $d 500)) { $images.Add($f) }
    }
    foreach ($img in $images) {
        if ($out.Count -ge 500) { break }
        $key = Get-PspGameKey $img
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $full = $img
        try { $full = [System.IO.Path]::GetFullPath($img) } catch { }
        $out += [pscustomobject]@{
            Key        = $key
            Name       = (Get-PspDisplayName $full)
            Source     = 'PSP'
            AppId      = $null
            Namespace  = $null
            CatalogId  = $null
            AppName    = $null
            Exe        = $PpssppExe
            InstallDir = $null
            Path       = $full
            Product    = $null
            Patchline  = $null
            RiotClient = $null
            WatchExe   = $PpssppExe
        }
    }
    return $out
}

function Get-PspGames {
    try {
        $exe = Find-PpssppExe
        if (-not $exe) { return @() }
        $iniPaths = Get-PpssppIniPaths ([System.IO.Path]::GetDirectoryName($exe))
        return @(Get-PspGamesFromSources $exe $iniPaths)
    } catch {
        return @()
    }
}

function Get-PspSignaturePart {
    $parts = New-Object System.Collections.Generic.List[string]
    try {
        $exe = Find-PpssppExe
        if (-not $exe) { return 'psp|none' }
        $parts.Add("psp|exe|$exe") | Out-Null
        foreach ($ini in @(Get-PpssppIniPaths ([System.IO.Path]::GetDirectoryName($exe)))) {
            if (-not (Test-Path -LiteralPath $ini)) { continue }
            $parts.Add("psp|ini|$ini|$((Get-Item -LiteralPath $ini).LastWriteTimeUtc.Ticks)") | Out-Null
            $parsed = $null
            try { $parsed = ConvertFrom-PpssppIni ([System.IO.File]::ReadAllText($ini)) } catch { continue }
            if ($parsed.CurrentDirectory -and (Test-Path -LiteralPath $parsed.CurrentDirectory -PathType Container)) {
                $parts.Add("psp|dir|$($parsed.CurrentDirectory)|$((Get-Item -LiteralPath $parsed.CurrentDirectory).LastWriteTimeUtc.Ticks)") | Out-Null
            }
        }
    } catch {
        $parts.Add('psp|err') | Out-Null
    }
    return ($parts -join ';')
}

function Get-PspLaunchArguments([string]$Iso) {
    return ('--fullscreen "{0}"' -f $Iso)
}

# PPSSPP shows which image it runs on its command line; match on that so one running
# PPSSPP does not mark every PSP game as open.
function Test-PspGameRunningIn($Game, [string[]]$CommandLines) {
    $iso = [string](Get-NoteProperty $Game 'Path' '')
    if ([string]::IsNullOrWhiteSpace($iso)) { return $false }
    foreach ($c in @($CommandLines)) {
        if (-not [string]::IsNullOrWhiteSpace($c) -and $c.IndexOf($iso, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }
    return $false
}

function Get-PpssppCommandLines {
    $lines = @()
    if (-not $env:OS -or $env:OS -notmatch 'Windows') { return $lines }
    try {
        $procs = @(Get-CimInstance -ClassName Win32_Process -Filter "Name LIKE 'PPSSPP%'" -ErrorAction SilentlyContinue)
        foreach ($p in $procs) { if ($p.CommandLine) { $lines += [string]$p.CommandLine } }
    } catch { }
    return $lines
}

function Resolve-PpssppForGame($Game) {
    $exe = [string](Get-NoteProperty $Game 'Exe' '')
    if ((Get-NoteProperty $Game 'Source' '') -eq 'PSP' -and $exe -and ([System.IO.Path]::GetFileName($exe) -match '^(?i)PPSSPP') -and (Test-Path -LiteralPath $exe -PathType Leaf)) {
        return $exe
    }
    return (Find-PpssppExe)
}

# Unique by key; a PSP entry whose image was also added with --add is dropped (manual wins).
function Select-UniqueGames($All) {
    $manualPaths = @{}
    foreach ($g in @($All)) {
        if ((Get-NoteProperty $g 'Source' '') -eq 'Manual') {
            $mp = [string](Get-NoteProperty $g 'Path' '')
            if ($mp) { $manualPaths[$mp.ToLowerInvariant()] = $true }
        }
    }
    $seen = @{}
    $unique = @()
    foreach ($g in @($All)) {
        if ($seen.ContainsKey($g.Key)) { continue }
        if ((Get-NoteProperty $g 'Source' '') -eq 'PSP') {
            $pp = [string](Get-NoteProperty $g 'Path' '')
            if ($pp -and $manualPaths.ContainsKey($pp.ToLowerInvariant())) { continue }
        }
        $seen[$g.Key] = $true
        $unique += $g
    }
    return $unique
}

function Get-DiscoverySignature($Config) {
    $parts = New-Object System.Collections.Generic.List[string]
    $steam = Get-SteamRoot
    if ($steam) {
        foreach ($sa in (Get-SteamLibraryPaths $steam.Root)) {
            if (Test-Path -LiteralPath $sa) {
                $dirItem = Get-Item -LiteralPath $sa
                $parts.Add("$sa|$($dirItem.LastWriteTimeUtc.Ticks)") | Out-Null
                $vdf = Join-Path $sa 'libraryfolders.vdf'
                if (Test-Path -LiteralPath $vdf) {
                    $parts.Add("vdf|$((Get-Item -LiteralPath $vdf).LastWriteTimeUtc.Ticks)") | Out-Null
                }
            }
        }
    }
    $epicDir = Get-EpicManifestDir
    if ($epicDir) {
        $parts.Add("epic|$((Get-Item -LiteralPath $epicDir).LastWriteTimeUtc.Ticks)") | Out-Null
    } else {
        $parts.Add('epic|0') | Out-Null
    }
    $parts.Add((Get-RiotSignaturePart)) | Out-Null
    $parts.Add((Get-PspSignaturePart)) | Out-Null
    if (Test-Path -LiteralPath $script:ConfigPath) {
        $parts.Add("cfg|$((Get-Item -LiteralPath $script:ConfigPath).LastWriteTimeUtc.Ticks)") | Out-Null
    } else {
        $parts.Add('cfg|0') | Out-Null
    }
    return ($parts -join ';')
}

function Get-AllGames {
    $config = Get-Config
    $signature = Get-DiscoverySignature $config
    $cached = Read-JsonFile $script:CachePath
    $useCache = $false
    if ($cached -and $cached.PSObject.Properties.Name -contains 'signature' -and $cached.signature -eq $signature -and $cached.games) {
        $useCache = $true
    }

    $steamEpic = @()
    if ($useCache) {
        foreach ($g in @($cached.games)) {
            $steamEpic += [pscustomobject]@{
                Key        = [string]$g.Key
                Name       = [string]$g.Name
                Source     = [string]$g.Source
                AppId      = (Get-NoteProperty $g 'AppId' $null)
                Namespace  = (Get-NoteProperty $g 'Namespace' $null)
                CatalogId  = (Get-NoteProperty $g 'CatalogId' $null)
                AppName    = (Get-NoteProperty $g 'AppName' $null)
                Exe        = (Get-NoteProperty $g 'Exe' $null)
                InstallDir = (Get-NoteProperty $g 'InstallDir' $null)
                Path       = (Get-NoteProperty $g 'Path' $null)
                Product    = (Get-NoteProperty $g 'Product' $null)
                Patchline  = (Get-NoteProperty $g 'Patchline' $null)
                RiotClient = (Get-NoteProperty $g 'RiotClient' $null)
                WatchExe   = (Get-NoteProperty $g 'WatchExe' $null)
            }
        }
    } else {
        $steamEpic = @()
        $steamEpic += Get-SteamGames
        $steamEpic += Get-EpicGames
        $steamEpic += Get-RiotGames
        $steamEpic += Get-PspGames
        $toStore = @()
        foreach ($g in $steamEpic) {
            $toStore += [pscustomobject]@{
                Key        = $g.Key
                Name       = $g.Name
                Source     = $g.Source
                AppId      = (Get-NoteProperty $g 'AppId' $null)
                Namespace  = (Get-NoteProperty $g 'Namespace' $null)
                CatalogId  = (Get-NoteProperty $g 'CatalogId' $null)
                AppName    = (Get-NoteProperty $g 'AppName' $null)
                Exe        = (Get-NoteProperty $g 'Exe' $null)
                InstallDir = (Get-NoteProperty $g 'InstallDir' $null)
                Path       = (Get-NoteProperty $g 'Path' $null)
                Product    = (Get-NoteProperty $g 'Product' $null)
                Patchline  = (Get-NoteProperty $g 'Patchline' $null)
                RiotClient = (Get-NoteProperty $g 'RiotClient' $null)
                WatchExe   = (Get-NoteProperty $g 'WatchExe' $null)
            }
        }
        Write-JsonFile $script:CachePath ([pscustomobject]@{
            created   = (Get-Date).ToString('o')
            signature = $signature
            games     = $toStore
        })
    }

    $all = @()
    $all += $steamEpic
    $all += Get-ManualGames $config

    $direct = Get-DirectExeMap $config
    foreach ($g in $all) {
        $override = $null
        if ($direct.ContainsKey($g.Key)) { $override = $direct[$g.Key] }
        $g | Add-Member -NotePropertyName DirectExe -NotePropertyValue $override
    }

    return (Select-UniqueGames $all)
}

# --- Steam playtime from localconfig.vdf ------------------------------------

function Get-SteamPlaytimeMinutesMap {
    $map = @{}
    $steam = Get-SteamRoot
    if ($null -eq $steam) { return $map }
    $userData = Join-Path $steam.Root 'userdata'
    if (-not (Test-Path -LiteralPath $userData)) { return $map }

    $configs = @(Get-ChildItem -LiteralPath $userData -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $cfgPath = Join-Path $_.FullName 'config\localconfig.vdf'
        if (Test-Path -LiteralPath $cfgPath) { Get-Item -LiteralPath $cfgPath }
    })
    if ($configs.Count -eq 0) { return $map }

    # Most recently written localconfig.vdf = most recent user
    $latest = $configs | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    try {
        $text = [System.IO.File]::ReadAllText($latest.FullName)
    } catch {
        return $map
    }

    # "Playtime" is minutes; do not match Playtime2weeks.
    $rx = [regex]'"Playtime"\s+"(\d+)"'
    foreach ($m in $rx.Matches($text)) {
        $minutes = 0
        if (-not [int]::TryParse($m.Groups[1].Value, [ref]$minutes)) { continue }
        if ($minutes -le 0) { continue }
        $start = [Math]::Max(0, $m.Index - 800)
        $prefix = $text.Substring($start, $m.Index - $start)
        $idMatch = [regex]::Matches($prefix, '"(\d+)"\s*\{')
        if ($idMatch.Count -eq 0) { continue }
        $appId = $idMatch[$idMatch.Count - 1].Groups[1].Value
        $map["steam:$appId"] = $minutes
    }
    return $map
}

function Get-DisplayHours([double]$Minutes) {
    if ($Minutes -le 0) { return '' }
    if ($Minutes -lt 60) {
        $mins = [int][Math]::Round($Minutes)
        if ($mins -lt 1) { $mins = 1 }
        return "$mins dk"
    }
    $hours = $Minutes / 60.0
    $roundedInt = [Math]::Round($hours)
    if ([Math]::Abs($hours - $roundedInt) -lt 0.05) {
        return "$roundedInt sa"
    }
    $one = [Math]::Round($hours, 1)
    if ($one -eq [Math]::Floor($one)) {
        return "$([int]$one) sa"
    }
    $s = $one.ToString('0.0', [cultureinfo]::InvariantCulture)
    return "$s sa"
}

function Add-PlaytimeToGames($Games) {
    $steamMin = Get-SteamPlaytimeMinutesMap
    $tracked = Get-TrackedPlaytimeMap

    foreach ($g in $Games) {
        $steam = 0.0
        if ($g.Source -eq 'Steam' -and $steamMin.ContainsKey($g.Key)) {
            $steam = [double]$steamMin[$g.Key]
        }
        $ours = 0.0
        if ($tracked.ContainsKey($g.Key)) {
            $entry = $tracked[$g.Key]
            if ($entry -and $entry.PSObject.Properties.Name -contains 'minutes') {
                $ours = [double]$entry.minutes
            }
        }

        # Steam's official minutes already include sessions launched through Steam.
        # Use our tracker for Epic/manual, and as a fallback when Steam has no record
        # (for example a direct-exe launch that Steam did not write).
        # Do not add both for a Steam game that already has Steam playtime (would double-count).
        $total = 0.0
        if ($g.Source -eq 'Steam' -and $steam -gt 0) {
            $total = $steam
            if ($ours -gt $steam) { $total = $ours }
        } else {
            $total = $steam + $ours
        }

        $g | Add-Member -NotePropertyName PlayMinutes -NotePropertyValue $total
        $g | Add-Member -NotePropertyName PlayLabel -NotePropertyValue (Get-DisplayHours $total)
    }
    return $Games
}

function Sort-GamesByPlaytime($Games) {
    return @(
        $Games | Sort-Object @{
            Expression = {
                if ($_.PlayMinutes -gt 0) { -$_.PlayMinutes } else { 0 }
            }
        }, @{
            Expression = { $_.Name }
            Ascending  = $true
        }
    )
}

# --- Launch -----------------------------------------------------------------

function Test-SteamRunning {
    return $null -ne (Get-Process -Name 'steam' -ErrorAction SilentlyContinue)
}

function Start-SteamSilent {
    $steam = Get-SteamRoot
    if ($null -eq $steam -or -not (Test-Path -LiteralPath $steam.Exe)) {
        throw "Steam bulunamadı (kayıt defteri yolu yok). Steam kurulu mu?"
    }
    if (Test-SteamRunning) { return }
    Write-Info "Steam sessiz başlatılıyor..."
    Start-Process -FilePath $steam.Exe -ArgumentList '-silent' | Out-Null
    $deadline = (Get-Date).AddSeconds(30)
    while (-not (Test-SteamRunning)) {
        if ((Get-Date) -gt $deadline) {
            throw "Steam 30 saniye içinde başlamadı."
        }
        Start-Sleep -Milliseconds 300
    }
    # Short settle so steam:// URIs are accepted without opening a second client.
    $settleUntil = (Get-Date).AddSeconds(3)
    while ((Get-Date) -lt $settleUntil) {
        $helper = Get-Process -Name 'steamwebhelper' -ErrorAction SilentlyContinue
        if ($helper) { break }
        Start-Sleep -Milliseconds 200
    }
    if (-not (Get-Process -Name 'steamwebhelper' -ErrorAction SilentlyContinue)) {
        Start-Sleep -Seconds 1
    }
}

function Get-PowerShellExe {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwsh) { return $pwsh.Source }
    $win = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path -LiteralPath $win) { return $win }
    $ps = Get-Command powershell -ErrorAction SilentlyContinue
    if ($ps) { return $ps.Source }
    return 'powershell'
}

function Start-PlaytimeTracker($Game) {
    $exeToWatch = $null
    $override = Get-NoteProperty $Game 'DirectExe' $null
    $watch = Get-NoteProperty $Game 'WatchExe' $null
    if ($override -and (Test-Path -LiteralPath $override)) { $exeToWatch = $override }
    elseif ($watch) { $exeToWatch = $watch }
    elseif ($Game.Source -eq 'Manual' -and $Game.Exe) { $exeToWatch = $Game.Exe }
    elseif ($Game.Exe) { $exeToWatch = $Game.Exe }

    $psExe = Get-PowerShellExe
    $self = $PSCommandPath
    if (-not $self) { $self = $MyInvocation.MyCommand.Path }
    if (-not $self) { $self = $script:SelfPath }

    $argList = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-WindowStyle', 'Hidden',
        '-File', $self,
        '--internal-track',
        '--key', $Game.Key,
        '--name', $Game.Name
    )
    if ($exeToWatch) { $argList += @('--exe', $exeToWatch) }
    if ($Game.InstallDir) { $argList += @('--installdir', $Game.InstallDir) }

    Start-Process -FilePath $psExe -ArgumentList $argList -WindowStyle Hidden -WorkingDirectory $script:AppDataDir | Out-Null
}

function Start-GameProcess([string]$Path) {
    $wd = [System.IO.Path]::GetDirectoryName($Path)
    $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    if ($ext -eq '.bat') {
        Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', '""{0}""' -f $Path) -WorkingDirectory $wd | Out-Null
    } else {
        Start-Process -FilePath $Path -WorkingDirectory $wd | Out-Null
    }
}


# --- Shortest legitimate launch path (no DRM bypass) ------------------------

function Get-KnownDirectExeTable {
    return @(
        [pscustomobject]@{ Hints = @('Arkham Asylum', 'Batman Arkham Asylum'); Rel = @('Binaries\Win32\Shipping.exe', 'BmGame\Binaries\Win32\Shipping.exe') }
        [pscustomobject]@{ Hints = @('Arkham City', 'Batman Arkham City'); Rel = @('Binaries\Win32\BatmanAC.exe', 'BatmanAC.exe') }
        [pscustomobject]@{ Hints = @('Arkham Knight', 'Batman Arkham Knight'); Rel = @('Binaries\Win64\BatmanAK.exe', 'BatmanAK.exe') }
        [pscustomobject]@{ Hints = @('Arkham Origins', 'Batman Arkham Origins'); Rel = @('Binaries\Win32\BatmanOrigins.exe') }
        [pscustomobject]@{ Hints = @('Skyrim Special Edition', 'SkyrimSE', 'Skyrim Anniversary'); Rel = @('SkyrimSE.exe') }
        [pscustomobject]@{ Hints = @('Skyrim'); Rel = @('TESV.exe', 'Skyrim.exe') }
        [pscustomobject]@{ Hints = @('Fallout 4'); Rel = @('Fallout4.exe') }
        [pscustomobject]@{ Hints = @('Fallout New Vegas', 'FalloutNV'); Rel = @('FalloutNV.exe') }
        [pscustomobject]@{ Hints = @('Fallout 3'); Rel = @('Fallout3.exe') }
        [pscustomobject]@{ Hints = @('Oblivion Remastered'); Rel = @() }
        [pscustomobject]@{ Hints = @('Oblivion'); Rel = @('Oblivion.exe') }
        [pscustomobject]@{ Hints = @('Borderlands 2'); Rel = @('Binaries\Win32\Borderlands2.exe', 'Borderlands2.exe') }
        [pscustomobject]@{ Hints = @('Borderlands Pre-Sequel', 'BorderlandsThePreSequel'); Rel = @('Binaries\Win32\BorderlandsPreSequel.exe', 'BorderlandsPreSequel.exe') }
        [pscustomobject]@{ Hints = @('Sleeping Dogs'); Rel = @('SleepingDogs.exe', 'SDHDShip.exe', 'hk64.exe') }
        [pscustomobject]@{ Hints = @('The Witcher 2'); Rel = @('bin\Release\witcher2.exe', 'bin\witcher2.exe', 'witcher2.exe') }
        [pscustomobject]@{ Hints = @('The Witcher 3', 'witcher3'); Rel = @('bin\x64\witcher3.exe', 'bin\x64_dx12\witcher3.exe', 'witcher3.exe') }
        [pscustomobject]@{ Hints = @('DOOM Eternal'); Rel = @('DOOMEternalx64vk.exe') }
        [pscustomobject]@{ Hints = @('DOOM'); Rel = @('DOOMx64vk.exe', 'DOOMx64.exe') }
        [pscustomobject]@{ Hints = @('Dishonored 2'); Rel = @('Dishonored2.exe') }
        [pscustomobject]@{ Hints = @('Dishonored'); Rel = @('Binaries\Win32\Dishonored.exe', 'Dishonored.exe') }
        [pscustomobject]@{ Hints = @('BioShock Infinite'); Rel = @('Binaries\Win32\BioShockInfinite.exe', 'BioShockInfinite.exe') }
        [pscustomobject]@{ Hints = @('BioShock 2'); Rel = @('Build\Final\Bioshock2.exe', 'Bioshock2.exe') }
        [pscustomobject]@{ Hints = @('BioShock'); Rel = @('Builds\Release\Bioshock.exe', 'Bioshock.exe') }
        [pscustomobject]@{ Hints = @('Metro Exodus'); Rel = @('MetroExodus.exe') }
        [pscustomobject]@{ Hints = @('Just Cause 2'); Rel = @('JustCause2.exe') }
        [pscustomobject]@{ Hints = @('Saints Row IV', 'Saints Row 4'); Rel = @('SaintsRowIV.exe', 'SRIV.exe') }
        [pscustomobject]@{ Hints = @('Saints Row The Third'); Rel = @('SaintsRowTheThird.exe', 'SRTTOD.exe') }
        [pscustomobject]@{ Hints = @('L.A. Noire', 'LA Noire', 'LANOIRE'); Rel = @('LANoire.exe', 'LANoire_DX11.exe') }
        [pscustomobject]@{ Hints = @('Max Payne 3'); Rel = @('MaxPayne3.exe') }
    )
}

function Test-HintMatch([string]$Haystack, [string[]]$Hints) {
    if ([string]::IsNullOrWhiteSpace($Haystack)) { return $false }
    foreach ($h in @($Hints)) {
        if ([string]::IsNullOrWhiteSpace($h)) { continue }
        if ($Haystack -like "*$h*") { return $true }
    }
    return $false
}

function Test-IgnoredScanDir([string]$Name) {
    $n = $Name.ToLowerInvariant()
    $skip = @(
        '_commonredist', 'redist', 'vcredist', 'directx', 'dotnet', '__installer',
        'easyanticheat', 'battleye', 'shadercache', 'shadercached3d', 'support',
        'crashreporter', 'node_modules', '.git', '<webengine', 'thirdparty'
    )
    return ($skip -contains $n)
}

function Test-NonGameExeName([string]$NameNoExt) {
    $n = $NameNoExt.ToLowerInvariant()
    if ($n -match '(crash|unins|setup|install|redist|vcredist|dxsetup|patcher|updater|eac|battleye|beservice|crashpad|werfault|notification_helper|unitycrash|prereq|vc_redist|dotnet)') { return $true }
    if ($n -match '(^|[^a-z])launcher([^a-z]|$)') { return $true }
    if ($n -match '^(bmlauncher|sdlauncher|fallout4launcher|falloutnvlauncher|falloutlauncher|skyrimlauncher|skyrimselauncher|oblivionlauncher|launch)$') { return $true }
    return $false
}

function Test-LauncherishExeName([string]$NameNoExt) {
    $n = $NameNoExt.ToLowerInvariant()
    if ($n -match 'launcher') { return $true }
    if ($n -match '^(launch|start|play)([a-z0-9]*)$') { return $true }
    return $false
}

function Get-KnownDirectExe([string]$InstallDir, [string]$GameName) {
    if ([string]::IsNullOrWhiteSpace($InstallDir) -or -not (Test-Path -LiteralPath $InstallDir)) { return $null }
    $folder = [System.IO.Path]::GetFileName($InstallDir.TrimEnd('\', '/'))
    $hay = "$GameName $folder $InstallDir"
    foreach ($row in (Get-KnownDirectExeTable)) {
        $hints = @($row.Hints)
            if (-not (Test-HintMatch $hay $hints)) { continue }
        foreach ($rel in @($row.Rel)) {
            if ([string]::IsNullOrWhiteSpace($rel)) { continue }
            $cand = Join-Path $InstallDir $rel
            if (Test-Path -LiteralPath $cand) { return $cand }
        }
    }
    return $null
}

function Get-InstallExeCandidates([string]$InstallDir) {
    $list = @()
    if ([string]::IsNullOrWhiteSpace($InstallDir) -or -not (Test-Path -LiteralPath $InstallDir)) { return $list }
    $root = $InstallDir
    $maxFiles = 80
    $maxDepth = 4
    $stack = New-Object System.Collections.Generic.Queue[object]
    $stack.Enqueue(@($root, 0))
    $seen = 0
    while ($stack.Count -gt 0 -and $seen -lt $maxFiles) {
        $item = $stack.Dequeue()
        $dir = $item[0]
        $depth = [int]$item[1]
        $files = @()
        try {
            $files = @(Get-ChildItem -LiteralPath $dir -File -Filter '*.exe' -ErrorAction SilentlyContinue)
        } catch { $files = @() }
        foreach ($f in $files) {
            $seen++
            $base = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
            if (Test-NonGameExeName $base) { continue }
            $rel = $f.FullName
            try {
                $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/')
            } catch { }
            $list += [pscustomobject]@{
                Path     = $f.FullName
                Rel      = $rel
                Name     = $f.Name
                Length   = $f.Length
                Base     = $base
                Launcher = [bool](Test-LauncherishExeName $base)
            }
            if ($seen -ge $maxFiles) { break }
        }
        if ($depth -ge $maxDepth) { continue }
        $subs = @()
        try {
            $subs = @(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue)
        } catch { $subs = @() }
        foreach ($s in $subs) {
            if (Test-IgnoredScanDir $s.Name) { continue }
            $stack.Enqueue(@($s.FullName, ($depth + 1)))
        }
    }
    return $list
}

function Find-HeuristicMainExe([string]$InstallDir, [string]$GameName) {
    $cands = @(Get-InstallExeCandidates $InstallDir)
    if ($cands.Count -eq 0) { return $null }
    $launchers = @($cands | Where-Object { $_.Launcher })
    $games = @($cands | Where-Object { -not $_.Launcher })
    if ($games.Count -eq 0) { return $null }

    $folder = ''
    if ($InstallDir) { $folder = [System.IO.Path]::GetFileName($InstallDir.TrimEnd('\', '/')) }
    $norm = { param($s) if (-not $s) { return '' }; return (($s.ToLowerInvariant() -replace '[^a-z0-9]', '')) }
    $nameKey = & $norm $GameName
    $folderKey = & $norm $folder

    $named = @($games | Where-Object {
        $k = & $norm $_.Base
        if ([string]::IsNullOrWhiteSpace($k)) { return $false }
        return (($nameKey.Length -ge 4 -and ($nameKey -like "*$k*" -or $k -like "*$nameKey*")) -or
                ($folderKey.Length -ge 4 -and ($folderKey -like "*$k*" -or $k -like "*$folderKey*")))
    })

    # Strong: a launcher exists and exactly one clearly-named main exe.
    if ($launchers.Count -ge 1 -and $named.Count -eq 1) { return $named[0].Path }

    # Strong: unique exe in Binaries\Win32 or Win64 that is not a launcher.
    $bin = @($games | Where-Object { $_.Rel -match '(?i)(^|\\)Binaries\\Win(32|64)\\[^\\]+\.exe$' })
    if ($bin.Count -eq 1) { return $bin[0].Path }

    # Strong: launcher present and one much larger remaining exe.
    if ($launchers.Count -ge 1 -and $games.Count -ge 1) {
        $sorted = @($games | Sort-Object Length -Descending)
        $top = $sorted[0]
        $second = 0L
        if ($sorted.Count -gt 1) { $second = [int64]$sorted[1].Length }
        $launchMax = ($launchers | Measure-Object -Property Length -Maximum).Maximum
        if ($top.Length -ge 1MB -and $top.Length -ge (5 * [Math]::Max(1, $launchMax)) -and ($second -eq 0 -or $top.Length -ge (3 * $second))) {
            return $top.Path
        }
    }

    # Manual-only weak fallback is decided by the caller; here only confident hits.
    if ($launchers.Count -ge 1 -and $games.Count -eq 1) { return $games[0].Path }

    return $null
}

function Get-BestDirectExe($Game) {
    # PSP images always go through PPSSPP; never scan a ROM folder for a "main exe".
    if (Test-PspGame $Game) { return $null }
    # Rockstar titles on Epic must go through the official launcher (min-mode).
    # Never start RDR2.exe / GTA5.exe alone, even if a --direct path was saved.
    $src = ''
    try { $src = [string]$Game.Source } catch { $src = '' }
    if ($src -eq 'Epic' -and (Get-RockstarMinmodeId $Game)) { return $null }

    # User override always wins if the file is still there (non-Epic Rockstar excepted above).
    $override = Get-NoteProperty $Game 'DirectExe' $null
    if ($override -and (Test-Path -LiteralPath ([string]$override))) { return [string]$override }

    # Do not auto-guess RDR2.exe / GTA5.exe; those games need their official launcher.
    if (Get-RockstarMinmodeId $Game) { return $null }

    $install = Get-NoteProperty $Game 'InstallDir' $null
    if (-not $install) { $install = Get-NoteProperty $Game 'Path' $null }
    if ($install -and (Test-Path -LiteralPath $install) -and -not (Get-Item -LiteralPath $install).PSIsContainer) {
        $install = [System.IO.Path]::GetDirectoryName($install)
    }
    $known = Get-KnownDirectExe $install $Game.Name
    if ($known) { return $known }

    # Riot: official client args are the legitimate short path; don't guess LeagueClient.exe.
    if ($Game.Source -eq 'Riot') { return $null }

    $heuristic = Find-HeuristicMainExe $install $Game.Name
    if ($heuristic) { return $heuristic }

    # Manual entry pointing at a launcher-ish file: try sibling/main exe from its folder.
    if ($Game.Source -eq 'Manual') {
        $manualPath = Get-NoteProperty $Game 'Exe' $null
        if (-not $manualPath) { $manualPath = Get-NoteProperty $Game 'Path' $null }
        if ($manualPath -and (Test-Path -LiteralPath $manualPath)) {
            $base = [System.IO.Path]::GetFileNameWithoutExtension($manualPath)
            if (Test-LauncherishExeName $base) {
                $dir = [System.IO.Path]::GetDirectoryName($manualPath)
                $h = Find-HeuristicMainExe $dir $Game.Name
                if ($h) { return $h }
            }
        }
    }
    return $null
}

function Resolve-LaunchTarget($Game) {
    $direct = Get-BestDirectExe $Game
    if ($direct) {
        return [pscustomobject]@{ Mode = 'direct'; Exe = $direct; Args = @(); Reason = 'direct' }
    }
    return [pscustomobject]@{ Mode = 'platform'; Exe = $null; Args = @(); Reason = 'platform' }
}

function Get-CheapLaunchHint($Game) {
    $override = Get-NoteProperty $Game 'DirectExe' $null
    if ($override -and (Test-Path -LiteralPath ([string]$override))) {
        return [System.IO.Path]::GetFileName($override)
    }
    $install = Get-NoteProperty $Game 'InstallDir' $null
    if ($install) {
        $known = Get-KnownDirectExe $install $Game.Name
        if ($known) { return [System.IO.Path]::GetFileName($known) }
    }
    return $null
}

# --- Hide store/publisher launchers (never hide the game) -------------------

$script:Esc = [char]27
$script:AltScreenActive = $false
$script:Win32Ready = $false
$script:ProtectedGameProcessNames = @()
$script:HideOnlyFamily = ''

function Initialize-GamingWin32 {
    if ($script:Win32Ready) { return $true }
    if (-not $env:OS -or $env:OS -notmatch 'Windows') { return $false }
    try {
        if (-not ('GamingWin32' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class GamingWin32 {
    public const int SW_HIDE = 0;
    public const int SW_MINIMIZE = 6;
    public const int SW_SHOWMINNOACTIVE = 7;
    public const uint GW_OWNER = 4;
    public const uint TH32CS_SNAPPROCESS = 2;
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr hWnd, uint uCmd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, System.Text.StringBuilder lpClassName, int nMaxCount);
    [DllImport("kernel32.dll", SetLastError = true)] public static extern IntPtr CreateToolhelp32Snapshot(uint dwFlags, uint th32ProcessID);
    [DllImport("kernel32.dll", CharSet = CharSet.Auto)] public static extern bool Process32First(IntPtr hSnapshot, ref PROCESSENTRY32 lppe);
    [DllImport("kernel32.dll", CharSet = CharSet.Auto)] public static extern bool Process32Next(IntPtr hSnapshot, ref PROCESSENTRY32 lppe);
    [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr hObject);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    public struct PROCESSENTRY32 {
        public uint dwSize;
        public uint cntUsage;
        public uint th32ProcessID;
        public IntPtr th32DefaultHeapID;
        public uint th32ModuleID;
        public uint cntThreads;
        public uint th32ParentProcessID;
        public int pcPriClassBase;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]
        public string szExeFile;
    }
    public static string WindowClass(IntPtr hWnd) {
        var sb = new System.Text.StringBuilder(256);
        GetClassName(hWnd, sb, sb.Capacity);
        return sb.ToString();
    }
    public static bool IsCefClass(string cls) {
        if (string.IsNullOrEmpty(cls)) return false;
        return cls.StartsWith("Chrome_WidgetWin", StringComparison.OrdinalIgnoreCase)
            || cls.Equals("CefBrowserWindow", StringComparison.OrdinalIgnoreCase);
    }
    public static List<IntPtr> GetTopLevelWindows(int[] pids) {
        var set = new HashSet<int>(pids);
        var list = new List<IntPtr>();
        EnumWindows((h, l) => {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (!set.Contains((int)pid)) return true;
            bool top = (GetWindow(h, GW_OWNER) == IntPtr.Zero);
            bool cef = IsCefClass(WindowClass(h));
            if (top || cef) list.Add(h);
            return true;
        }, IntPtr.Zero);
        return list;
    }
    public static int[] GetProcessTree(int[] roots) {
        var set = new HashSet<int>(roots ?? new int[0]);
        if (set.Count == 0) return new int[0];
        var children = new Dictionary<int, List<int>>();
        IntPtr snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if (snap == IntPtr.Zero || snap == new IntPtr(-1)) return set.ToArray();
        try {
            var pe = new PROCESSENTRY32();
            pe.dwSize = (uint)Marshal.SizeOf(typeof(PROCESSENTRY32));
            if (!Process32First(snap, ref pe)) return set.ToArray();
            do {
                int pid = (int)pe.th32ProcessID;
                int parent = (int)pe.th32ParentProcessID;
                if (!children.ContainsKey(parent)) children[parent] = new List<int>();
                children[parent].Add(pid);
            } while (Process32Next(snap, ref pe));
        } finally {
            CloseHandle(snap);
        }
        var q = new Queue<int>(set);
        while (q.Count > 0) {
            int cur = q.Dequeue();
            List<int> kids;
            if (!children.TryGetValue(cur, out kids)) continue;
            foreach (int kid in kids) {
                if (set.Add(kid)) q.Enqueue(kid);
            }
        }
        var arr = new int[set.Count];
        set.CopyTo(arr);
        return arr;
    }
}
"@
        }
        $script:Win32Ready = $true
        return $true
    } catch {
        $script:Win32Ready = $false
        return $false
    }
}

function Get-LauncherProcessNameSet {
    return @(
        'steam', 'steamwebhelper', 'steamservice',
        'epicgameslauncher', 'epicwebhelper',
        'riotclientservices', 'riotclient', 'riotclientux', 'riotclientcrashhandler',
        'eadesktop', 'ealauncher', 'origin', 'originwebhelperservice', 'originthinsetupinternal',
        'upc', 'ubisoftconnect', 'ubisoftgamelauncher', 'ubisoftgamelauncher64',
        'socialclubhelper', 'launcherpatcher', 'rockstarservice', 'rockstarerrorhandler',
        'rockstarsteamhelper', 'rgsc'
    )
}

function Test-GenericLauncherPath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    return ($Path -match '(?i)(Rockstar|Social Club|Epic Games|Riot Games|Electronic Arts|EA Desktop|Ubisoft|Steam)')
}

function Get-KnownGameProcessNames($Game) {
    $names = New-Object System.Collections.Generic.List[string]
    $add = {
        param($n)
        if ([string]::IsNullOrWhiteSpace($n)) { return }
        $base = [System.IO.Path]::GetFileNameWithoutExtension($n)
        if ([string]::IsNullOrWhiteSpace($base)) { return }
        $l = $base.ToLowerInvariant()
        if (-not $names.Contains($l)) { $names.Add($l) }
    }
    foreach ($prop in @('WatchExe', 'Exe', 'DirectExe')) {
        $v = Get-NoteProperty $Game $prop $null
        if ($v) { & $add $v }
    }
    $nm = ''
    if ($Game -and $Game.Name) { $nm = [string]$Game.Name }
    $src = ''
    if ($Game -and $Game.Source) { $src = [string]$Game.Source }
    $product = [string](Get-NoteProperty $Game 'Product' '')
    $key = [string](Get-NoteProperty $Game 'Key' '')

    if ($src -eq 'Riot' -or $product -eq 'league_of_legends' -or $key -like 'riot:league_of_legends*') {
        & $add 'LeagueClient'
        & $add 'LeagueClientUx'
        & $add 'LeagueClientUxRender'
        & $add 'League of Legends'
    }
    if ($product -eq 'valorant' -or $nm -like '*VALORANT*') {
        & $add 'VALORANT'
        & $add 'VALORANT-Win64-Shipping'
    }
    if ($product -eq 'bacon' -or $nm -like '*Runeterra*') {
        & $add 'LoR'
        & $add 'Legends of Runeterra'
    }
    if ($product -eq 'lion' -or $product -eq '2xko' -or $nm -like '*2XKO*') {
        & $add '2XKO'
        & $add '2XKO-Win64-Shipping'
    }
    if ($nm -match '(?i)Red Dead|RDR2') { & $add 'RDR2' }
    if ($nm -match '(?i)Grand Theft Auto V|\bGTA V\b|GTAV') { & $add 'GTA5' }
    if ($nm -match '(?i)Arkham City') { & $add 'BatmanAC' }
    if ($nm -match '(?i)Arkham Asylum') { & $add 'Shipping' }
    if ($nm -match '(?i)Arkham Knight') { & $add 'BatmanAK' }
    if ($nm -match '(?i)Arkham Origins') { & $add 'BatmanOrigins' }
    $install = Get-NoteProperty $Game 'InstallDir' $null
    if ($install -and $nm) {
        $hint = Get-KnownDirectExe $install $nm
        if ($hint) { & $add $hint }
    }
    return @($names)
}

function Test-IsGameProcess($Proc, $Game) {
    $procName = ''
    try { $procName = $Proc.ProcessName.ToLowerInvariant() } catch { return $false }
    if ($script:ProtectedGameProcessNames -and ($script:ProtectedGameProcessNames -contains $procName)) {
        return $true
    }
    $gameNames = @()
    if ($Game) { $gameNames = @(Get-KnownGameProcessNames $Game) }
    if ($gameNames -contains $procName) { return $true }

    $path = $null
    try { $path = $Proc.Path } catch { }
    if (-not $path) {
        try { $path = $Proc.ExecutablePath } catch { }
    }
    $install = $null
    if ($Game) { $install = Get-NoteProperty $Game 'InstallDir' $null }
    if ($path -and $install) {
        try {
            $full = [System.IO.Path]::GetFullPath($path)
            $root = [System.IO.Path]::GetFullPath($install).TrimEnd('\', '/') + '\'
            if ($full.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
                $launchers = Get-LauncherProcessNameSet
                if ($launchers -notcontains $procName -and $procName -ne 'launcher') { return $true }
            }
        } catch { }
    }
    return $false
}

function Test-GameProcessRunning($Game) {
    if (Test-PspGame $Game) { return (Test-PspGameRunningIn $Game @(Get-PpssppCommandLines)) }
    $names = @(Get-KnownGameProcessNames $Game)
    foreach ($n in $names) {
        if (Get-Process -Name $n -ErrorAction SilentlyContinue) { return $true }
    }
    $install = Get-NoteProperty $Game 'InstallDir' $null
    $exe = Get-NoteProperty $Game 'WatchExe' $null
    if (-not $exe) { $exe = Get-NoteProperty $Game 'DirectExe' $null }
    if (-not $exe) { $exe = Get-NoteProperty $Game 'Exe' $null }
    if ($exe -or $install) {
        $found = @(Get-MatchingGameProcesses -Exe $exe -InstallDir $install)
        if ($found.Count -gt 0) { return $true }
    }
    return $false
}

function Test-IsHidableLauncherProcess($Proc, $Game) {
    $name = ''
    try { $name = $Proc.ProcessName } catch { return $false }
    if ([string]::IsNullOrWhiteSpace($name)) { return $false }
    $base = $name.ToLowerInvariant()
    if (Test-IsGameProcess $Proc $Game) { return $false }

    $path = $null
    try { $path = $Proc.Path } catch { }
    if (-not $path) {
        try {
            $cim = Get-CimInstance Win32_Process -Filter ("ProcessId={0}" -f $Proc.Id) -ErrorAction SilentlyContinue
            if ($cim) { $path = $cim.ExecutablePath }
        } catch { }
    }

    $launchers = Get-LauncherProcessNameSet
    if ($launchers -contains $base) { return $true }
    if ($base -eq 'launcher' -or $base -eq 'launcher_full') {
        return (Test-GenericLauncherPath $path)
    }
    return $false
}

function Get-LauncherTreePids($Game) {
    $roots = @()
    $procs = @()
    try { $procs = @(Get-Process -ErrorAction SilentlyContinue) } catch { return @() }
    foreach ($p in $procs) {
        try {
            if ($script:HideOnlyFamily -eq 'riot' -and -not (Test-RiotFamilyProcessName $p.ProcessName)) { continue }
            if (Test-IsHidableLauncherProcess $p $Game) { $roots += [int]$p.Id }
        } catch { }
    }
    if ($roots.Count -eq 0) { return @() }
    $tree = $roots
    if ($script:Win32Ready) {
        try { $tree = @([GamingWin32]::GetProcessTree([int[]]$roots)) } catch { $tree = $roots }
    }
    $safe = @()
    foreach ($id in $tree) {
        if ($id -le 0) { continue }
        $proc = $null
        try { $proc = Get-Process -Id $id -ErrorAction SilentlyContinue } catch { }
        if ($script:HideOnlyFamily -eq 'riot') {
            if (-not $proc -or -not (Test-RiotFamilyProcessName $proc.ProcessName)) { continue }
        }
        if ($proc -and (Test-IsGameProcess $proc $Game)) { continue }
        $safe += [int]$id
    }
    return @($safe)
}

function Hide-LauncherWindows($Game) {
    if (-not (Initialize-GamingWin32)) { return 0 }
    $hidden = 0
    $pids = @(Get-LauncherTreePids $Game)
    if ($pids.Count -eq 0) { return 0 }
    try {
        $hwnds = [GamingWin32]::GetTopLevelWindows([int[]]$pids)
        foreach ($h in $hwnds) {
            if ($h -eq [IntPtr]::Zero) { continue }
            try {
                [void][GamingWin32]::ShowWindow($h, [GamingWin32]::SW_HIDE)
                $hidden++
            } catch { }
        }
    } catch { }
    return $hidden
}

function Get-LauncherHideJobArguments($Game, [int]$Seconds, [string]$Only, [string]$Self) {
    if ($Seconds -lt 5) { $Seconds = 60 }
    $argList = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
        '-File', $Self, '--internal-hide-launchers',
        '--seconds', [string]$Seconds
    )
    if (-not [string]::IsNullOrWhiteSpace($Only)) { $argList += @('--only', $Only) }
    if ($null -ne $Game) {
        $install = Get-NoteProperty $Game 'InstallDir' $null
        if ($install) { $argList += @('--installdir', $install) }
        foreach ($n in @(Get-KnownGameProcessNames $Game)) {
            $argList += @('--game-process', $n)
        }
    }
    return $argList
}

function Start-LauncherHideJob($Game, [int]$Seconds = 60, [string]$Only = '') {
    $psExe = Get-PowerShellExe
    $self = $PSCommandPath
    if (-not $self) { $self = $MyInvocation.MyCommand.Path }
    if (-not $self) { $self = $script:SelfPath }
    if (-not $self) { return }
    $argList = Get-LauncherHideJobArguments $Game $Seconds $Only $self
    try {
        Start-Process -FilePath $psExe -ArgumentList $argList -WindowStyle Hidden | Out-Null
    } catch { }
}

function Invoke-InternalHideLaunchers {
    param(
        [int]$Seconds = 60,
        [string]$InstallDir,
        [string[]]$GameProcess,
        [string]$Only = ''
    )
    if (-not (Initialize-GamingWin32)) { return }
    $script:HideOnlyFamily = $Only
    $script:ProtectedGameProcessNames = @($GameProcess | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() })
    $fake = [pscustomobject]@{
        Name       = ''
        Source     = ''
        InstallDir = $InstallDir
        WatchExe   = $null
        Exe        = $null
        DirectExe  = $null
        Product    = ''
        Key        = ''
    }
    $gameCheck = {
        foreach ($n in @($GameProcess)) {
            if ([string]::IsNullOrWhiteSpace($n)) { continue }
            if (Get-Process -Name $n -ErrorAction SilentlyContinue) { return $true }
        }
        if ($InstallDir) {
            $found = @(Get-MatchingGameProcesses -Exe $null -InstallDir $InstallDir)
            if ($found.Count -gt 0) { return $true }
        }
        return $false
    }

    $deadline = (Get-Date).AddSeconds([Math]::Max(5, $Seconds))
    $seenGame = $false
    $seenAt = $null
    while ((Get-Date) -lt $deadline) {
        $gameUp = [bool](& $gameCheck)
        [void](Hide-LauncherWindows $fake)
        if ($gameUp) {
            if (-not $seenGame) { $seenGame = $true; $seenAt = Get-Date }
            # Keep hiding launcher popups briefly after the game appears.
            if (((Get-Date) - $seenAt).TotalSeconds -ge 8) { break }
        }
        Start-Sleep -Milliseconds 250
    }

    if (-not $seenGame) { return }

    # Stay in the background until the game exits, then hide Epic/Rockstar if they reappear.
    $exitDeadline = (Get-Date).AddHours(12)
    while ((Get-Date) -lt $exitDeadline) {
        if (-not (& $gameCheck)) { break }
        Start-Sleep -Seconds 2
    }
    $postUntil = (Get-Date).AddSeconds(20)
    while ((Get-Date) -lt $postUntil) {
        [void](Hide-LauncherWindows $fake)
        Start-Sleep -Milliseconds 250
    }
}

function Test-RiotClientRunning {
    return $null -ne (Get-Process -Name 'RiotClientServices','RiotClientUx','Riot Client' -ErrorAction SilentlyContinue)
}

function Get-RiotLaunchArgumentList([string]$Product, [string]$Patch) {
    if ([string]::IsNullOrWhiteSpace($Patch)) { $Patch = 'live' }
    # Official Riot Client args only. Do not add --headless or --allow-multiple-clients.
    return @(
        ("--launch-product={0}" -f $Product),
        ("--launch-patchline={0}" -f $Patch),
        '--allow-direct-launch'
    )
}

function Start-RiotProduct([string]$Client, [string]$Product, [string]$Patch) {
    $argList = @(Get-RiotLaunchArgumentList $Product $Patch)
    $wd = [System.IO.Path]::GetDirectoryName($Client)
    Start-Process -FilePath $Client -ArgumentList $argList -WorkingDirectory $wd | Out-Null
}

function Get-RiotTimings {
    return [pscustomobject]@{ ReadyTimeoutSec = 15; PollMs = 200; SettleMs = 400 }
}

function Wait-RiotClientReady([int]$TimeoutSec = 15) {
    $tm = Get-RiotTimings
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if (Get-Process -Name 'RiotClientUx','RiotClientServices' -ErrorAction SilentlyContinue) {
            Start-Sleep -Milliseconds $tm.SettleMs
            return $true
        }
        Start-Sleep -Milliseconds $tm.PollMs
    }
    return (Test-RiotClientRunning)
}

# Pure: when to resend the launch args. At most two resends, never a wait inside the resend.
function Get-RiotResendDue([int]$ElapsedSec, [int]$ResendCount, [bool]$UxUp) {
    if ($ResendCount -le 0) {
        if ($ElapsedSec -ge 3 -and $UxUp) { return $true }
        if ($ElapsedSec -ge 6) { return $true }
        return $false
    }
    if ($ResendCount -eq 1) { return ($ElapsedSec -ge 10) }
    return $false
}

function Invoke-RiotLaunch($Game, [switch]$Resend, [switch]$NoBlock) {
    $client = Get-NoteProperty $Game 'RiotClient' $null
    if (-not $client) { $client = Get-RiotClientExe }
    if (-not $client -or -not (Test-Path -LiteralPath $client)) {
        throw "Riot Client bulunamadı (RiotClientServices.exe)."
    }
    $product = Get-NoteProperty $Game 'Product' $null
    if (-not $product) { $product = Get-NoteProperty $Game 'AppId' $null }
    if ([string]::IsNullOrWhiteSpace($product)) {
        throw "Riot ürün kimliği eksik."
    }
    $patch = Get-NoteProperty $Game 'Patchline' $null
    if ([string]::IsNullOrWhiteSpace($patch)) { $patch = 'live' }

    # Resend: one send, no checks, no sleeping.
    if ($Resend) {
        Start-RiotProduct $client $product $patch
        return
    }

    $already = Test-RiotClientRunning
    Start-RiotProduct $client $product $patch
    # Client already up (for example pre-warmed): launch directly, nothing else to do.
    if ($already) { return }
    # Cold start. The progress screen resends on its own timer; only blocking callers wait here.
    if ($NoBlock) { return }
    [void](Wait-RiotClientReady (Get-RiotTimings).ReadyTimeoutSec)
    Start-RiotProduct $client $product $patch
}

# Pure: which Riot-family process names the pre-warm hider may touch. Lobby/game never match.
function Test-RiotFamilyProcessName([string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    return ($Name -match '^(?i)riotclient')
}

# Pure: pre-warm only when Riot games exist, a client exe exists and it is not already running.
function Get-RiotPrewarmDecision($Games, [bool]$ClientRunning, [string]$ClientExe) {
    $hasRiot = $false
    foreach ($g in @($Games)) {
        if ($null -ne $g -and (Get-NoteProperty $g 'Source' '') -eq 'Riot') { $hasRiot = $true; break }
    }
    if (-not $hasRiot) { return [pscustomobject]@{ Prewarm = $false; Reason = 'no-riot-games' } }
    if ($ClientRunning) { return [pscustomobject]@{ Prewarm = $false; Reason = 'already-running' } }
    if ([string]::IsNullOrWhiteSpace($ClientExe) -or -not (Test-Path -LiteralPath $ClientExe)) {
        return [pscustomobject]@{ Prewarm = $false; Reason = 'no-client' }
    }
    return [pscustomobject]@{ Prewarm = $true; Reason = 'prewarm' }
}

function Invoke-RiotPrewarm($Games) {
    $client = $null
    foreach ($g in @($Games)) {
        if ($null -ne $g -and (Get-NoteProperty $g 'Source' '') -eq 'Riot') {
            $client = Get-NoteProperty $g 'RiotClient' $null
            if ($client) { break }
        }
    }
    if (-not $client) { $client = Get-RiotClientExe }
    $d = Get-RiotPrewarmDecision $Games (Test-RiotClientRunning) $client
    if (-not $d.Prewarm) { return $d }
    $wd = [System.IO.Path]::GetDirectoryName($client)
    Start-Process -FilePath $client -WorkingDirectory $wd -WindowStyle Hidden | Out-Null
    # Hide only Riot Client windows for a short while (never lobby/game, never Steam/Epic).
    Start-LauncherHideJob $null 30 'riot'
    return $d
}

# Returns rdr2 / gta5 for Rockstar titles (used to keep them off the direct-exe path).
function Get-RockstarMinmodeId($Game) {
    if ($null -eq $Game) { return $null }
    $nm = ''
    try { $nm = [string]$Game.Name } catch { $nm = '' }
    $exe = [string](Get-NoteProperty $Game 'WatchExe' '')
    if (-not $exe) { $exe = [string](Get-NoteProperty $Game 'DirectExe' '') }
    if (-not $exe) { $exe = [string](Get-NoteProperty $Game 'Exe' '') }
    $blob = ($nm + ' ' + $exe)
    if ($blob -match '(?i)Red Dead|RDR2') { return 'rdr2' }
    if ($blob -match '(?i)Grand Theft Auto V|\bGTA V\b|GTAV|GTA5') { return 'gta5' }
    return $null
}

function Invoke-PspLaunch($Game, $Inform) {
    $iso = [string](Get-NoteProperty $Game 'Path' '')
    if ([string]::IsNullOrWhiteSpace($iso) -or -not (Test-Path -LiteralPath $iso)) {
        throw "Dosya bulunamadı: $iso"
    }
    $exe = Resolve-PpssppForGame $Game
    if (-not $exe) {
        throw "PPSSPP bulunamadı (PPSSPPWindows64.exe). Kayıt defteri, PATH ve yaygın klasörlere bakıldı."
    }
    & $Inform ("Başlatılıyor (PPSSPP): {0}" -f $Game.Name) 'ok'
    $wd = [System.IO.Path]::GetDirectoryName($exe)
    Start-Process -FilePath $exe -ArgumentList (Get-PspLaunchArguments $iso) -WorkingDirectory $wd | Out-Null
    # Track playtime on the PPSSPP process (manual .iso entries have no exe of their own).
    $tg = $Game.PSObject.Copy()
    $tg | Add-Member -NotePropertyName WatchExe -NotePropertyValue $exe -Force
    Start-PlaytimeTracker $tg
}

function Invoke-LaunchGame {
    param(
        $Game,
        [switch]$Quiet,
        [switch]$NoBlock
    )
    $inform = {
        param($Message, [string]$Kind)
        if ($Quiet) { return }
        if ($Kind -eq 'ok') { Write-Ok $Message }
        elseif ($Kind -eq 'warn') { Write-WarnMsg $Message }
        else { Write-Host $Message -ForegroundColor DarkGray }
    }

    $target = Resolve-LaunchTarget $Game

    if ($target.Mode -eq 'direct' -and $target.Exe -and (Test-Path -LiteralPath $target.Exe)) {
        # Official store client may still be needed for auth; this is not a DRM bypass.
        if ($Game.Source -eq 'Steam' -and -not (Test-SteamRunning)) {
            try { Start-SteamSilent } catch { & $inform $_.Exception.Message 'warn' }
        }
        & $inform ("Başlatılıyor (doğrudan): {0}" -f $Game.Name) 'ok'
        & $inform ('  ' + $target.Exe) 'dim'
        Start-GameProcess $target.Exe
        Start-PlaytimeTracker $Game
        Start-LauncherHideJob $Game
        try { [void](Hide-LauncherWindows $Game) } catch { }
        return
    }

    switch ($Game.Source) {
        'Steam' {
            Start-SteamSilent
            $uri = "steam://rungameid/$($Game.AppId)"
            & $inform ("Başlatılıyor: {0}" -f $Game.Name) 'ok'
            Start-Process $uri | Out-Null
            Start-PlaytimeTracker $Game
            Start-LauncherHideJob $Game
            try { [void](Hide-LauncherWindows $Game) } catch { }
        }
        'Epic' {
            $ns = $Game.Namespace
            $cat = $Game.CatalogId
            $app = $Game.AppName
            $uri = "com.epicgames.launcher://apps/$ns%3A$cat%3A$app`?action=launch&silent=true"
            & $inform ("Başlatılıyor: {0}" -f $Game.Name) 'ok'
            Start-Process $uri | Out-Null
            # Rockstar titles (RDR2 / GTA V) use this Epic silent URI only. A separate
            # Rockstar Launcher.exe start showed the Rockstar Sign In window, so it is gone.
            # RDR2.exe / GTA5.exe are never started alone (see Get-BestDirectExe).
            Start-PlaytimeTracker $Game
            Start-LauncherHideJob $Game
            try { [void](Hide-LauncherWindows $Game) } catch { }
        }
        'Riot' {
            & $inform ("Başlatılıyor: {0}" -f $Game.Name) 'ok'
            Invoke-RiotLaunch $Game -NoBlock:$NoBlock
            Start-PlaytimeTracker $Game
            Start-LauncherHideJob $Game
            try { [void](Hide-LauncherWindows $Game) } catch { }
        }
        'PSP' {
            Invoke-PspLaunch $Game $inform
        }
        'Manual' {
            $path = $Game.Path
            if (-not (Test-Path -LiteralPath $path)) {
                throw "Dosya bulunamadı: $path"
            }
            if (Test-PspExtension $path) {
                Invoke-PspLaunch $Game $inform
                return
            }
            & $inform ("Başlatılıyor: {0}" -f $Game.Name) 'ok'
            Start-GameProcess $path
            Start-PlaytimeTracker $Game
            Start-LauncherHideJob $Game
            try { [void](Hide-LauncherWindows $Game) } catch { }
        }
        default {
            throw "Bilinmeyen kaynak: $($Game.Source)"
        }
    }
}

# --- Internal playtime tracker (detached process; does not block the terminal)

function Test-IgnoredProcessName([string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Name)) { return $true }
    $n = $Name.ToLowerInvariant()
    foreach ($ig in $script:IgnoreProcessNames) {
        if ($n -eq $ig -or $n.StartsWith($ig)) { return $true }
    }
    return $false
}

function Get-MatchingGameProcesses([string]$Exe, [string]$InstallDir) {
    $found = @()
    $exeFull = $null
    if ($Exe) {
        try { $exeFull = [System.IO.Path]::GetFullPath($Exe) } catch { $exeFull = $Exe }
    }
    $dirFull = $null
    if ($InstallDir) {
        try { $dirFull = [System.IO.Path]::GetFullPath($InstallDir) } catch { $dirFull = $InstallDir }
    }

    $procs = @()
    try {
        $procs = Get-CimInstance -ClassName Win32_Process -ErrorAction SilentlyContinue
    } catch {
        $procs = @()
    }

    foreach ($proc in @($procs)) {
        $procPath = $proc.ExecutablePath
        if ([string]::IsNullOrWhiteSpace($procPath)) { continue }
        if (Test-IgnoredProcessName $proc.Name) { continue }
        $hit = $false
        if ($exeFull -and ($procPath -ieq $exeFull)) { $hit = $true }
        if (-not $hit -and $dirFull) {
            $prefix = $dirFull.TrimEnd('\') + '\'
            if ($procPath.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                $hit = $true
            }
        }
        if ($hit) { $found += $proc }
    }
    return $found
}

function Invoke-InternalTrack {
    param(
        [string]$Key,
        [string]$Name,
        [string]$Exe,
        [string]$InstallDir
    )
    if ([string]::IsNullOrWhiteSpace($Key)) { return }

    $waitStartSec = 120
    $graceSec = 8
    $deadline = (Get-Date).AddSeconds($waitStartSec)
    $seen = @()

    while ((Get-Date) -lt $deadline -and $seen.Count -eq 0) {
        $seen = @(Get-MatchingGameProcesses -Exe $Exe -InstallDir $InstallDir)
        if ($seen.Count -eq 0) { Start-Sleep -Milliseconds 700 }
    }
    if ($seen.Count -eq 0) { return }

    $sessionStart = Get-Date
    try {
        $st = $seen[0].CreationDate
        if ($st) {
            $converted = $null
            try { $converted = [System.Management.ManagementDateTimeConverter]::ToDateTime($st) } catch { }
            if ($converted -and $converted -gt (Get-Date).AddHours(-12) -and $converted -le (Get-Date)) {
                $sessionStart = $converted
            }
        }
    } catch { }

    # Wait until related processes stay gone for a short grace period
    # (covers launcher -> game exe handoff).
    $goneSince = $null
    while ($true) {
        Start-Sleep -Seconds 2
        $now = @(Get-MatchingGameProcesses -Exe $Exe -InstallDir $InstallDir)
        if ($now.Count -eq 0) {
            if ($null -eq $goneSince) { $goneSince = Get-Date }
            if (((Get-Date) - $goneSince).TotalSeconds -ge $graceSec) { break }
        } else {
            $goneSince = $null
        }
        if (((Get-Date) - $sessionStart).TotalHours -gt 24) { break }
    }

    $minutes = ((Get-Date) - $sessionStart).TotalMinutes
    if ($minutes -ge 0.15) {
        Add-TrackedPlaytime -Key $Key -Minutes $minutes -Name $Name
    }
}

# --- Commands: add / remove / direct / help ---------------------------------

function Show-Help {
    @"
gaming — PC oyunlarını listeler ve başlatır.

Kullanım:
  gaming                         Oyun listesini açar (en çok oynanan üstte)
  gaming --add "<yol>"           Elle oyun ekler (.exe / .lnk / .bat / .iso / .cso / .chd)
  gaming --add C:\Games\Oyun 2\oyun.exe   Tırnaksız, boşluklu yol da çalışır (sonraki -- bayrağına kadar birleşir)
  gaming --add "<yol>" --name "Ad"
  gaming --hidden                Listeden gizlenen (silinen) otomatik oyunları gösterir
  gaming --unhide <numara|ad|hepsi>   Gizlenen oyunu geri getirir
  gaming --tray                  Tepsi uygulamasını bu pencerede çalıştırır (normalde Windows ile gizli açılır)
  gaming --remove <ad|numara>    Elle eklenen bir oyunu siler
  gaming --direct <ad> "<exe>"   Doğrudan exe kaydı (Steam / Epic / Riot / manuel)
  gaming --help                  Bu yardımı gösterir

Tepsi: sağ alttaki simgeye tıklayınca liste açılır; sağ tık menüsünde Ekle…, Listeyi yenile, Windows ile başlat, Çıkış var.

Liste: ↑↓ seç, Enter başlat, yazarak süz, D veya Tab ile exe seç, q/Esc çıkış.
Başlatırken mümkünse oyun exe'sine doğrudan gidilir (başlatıcı atlanır). Launcher pencereleri gizlenir; oyun görünür kalır.
Oyun açıldıktan sonra liste kapanmaz; başka bir oyun da başlatılabilir. Çıkış: q veya Esc.
Bu bir DRM aşımı değildir.

Kurulum ve kaldırma için README.md veya install.ps1 / uninstall.ps1 dosyalarına bakın.

Veriler: %APPDATA%\gaming  (config.json, playtime.json, cache.json, tray.log)
"@ | Write-Host
}

function New-ResolveResult($Game, [string]$ErrorMessage) {
    return [pscustomobject]@{ Game = $Game; Error = $ErrorMessage }
}

function Resolve-GameByToken($Games, [string]$Token, [switch]$ManualOnly) {
    $pool = @($Games)
    if ($ManualOnly) { $pool = @($Games | Where-Object { $_.Source -eq 'Manual' }) }

    if ($Token -match '^\d+$') {
        $n = [int]$Token
        if ($n -ge 1 -and $n -le $Games.Count) {
            $g = $Games[$n - 1]
            if ($ManualOnly -and $g.Source -ne 'Manual') {
                return New-ResolveResult $null ("#{0} ({1}) elle eklenen bir oyun değil; Steam/Epic/Riot kayıtları buradan silinmez." -f $n, $g.Name)
            }
            return New-ResolveResult $g $null
        }
        return New-ResolveResult $null "Listedeki numara geçersiz: $Token"
    }

    $exact = @($pool | Where-Object { $_.Name -eq $Token })
    if ($exact.Count -eq 1) { return New-ResolveResult $exact[0] $null }
    if ($exact.Count -gt 1) { return New-ResolveResult $null "Birden fazla tam eşleşme: '$Token'" }

    $ci = @($pool | Where-Object { $_.Name -ieq $Token })
    if ($ci.Count -eq 1) { return New-ResolveResult $ci[0] $null }

    $part = @($pool | Where-Object { $_.Name -like "*$Token*" })
    if ($part.Count -eq 1) { return New-ResolveResult $part[0] $null }
    if ($part.Count -gt 1) {
        $names = ($part | ForEach-Object { $_.Name }) -join ', '
        return New-ResolveResult $null "Birden fazla eşleşme: $names. Daha net bir ad yazın."
    }
    return New-ResolveResult $null "Oyun bulunamadı: $Token"
}

function Invoke-RemoveGame([string]$Token) {
    if ([string]::IsNullOrWhiteSpace($Token)) {
        throw "--remove için bir ad veya numara gerekir. Örnek: gaming --remove `"Oyun Adı`""
    }
    $games = Sort-GamesByPlaytime (Add-PlaytimeToGames (Get-VisibleGames))
    $resolved = Resolve-GameByToken $games $Token -ManualOnly
    if ($resolved.Error) { throw $resolved.Error }
    $game = $resolved.Game
    [void](Remove-ManualGameByName ([string]$game.Name))
    Write-Ok ("Silindi: {0}" -f $game.Name)
}

function Invoke-SetDirect([string]$Token, [string]$ExePath) {
    if ([string]::IsNullOrWhiteSpace($Token) -or [string]::IsNullOrWhiteSpace($ExePath)) {
        throw "Kullanım: gaming --direct <ad> `"<exe yolu>`""
    }
    $full = $ExePath
    try { $full = [System.IO.Path]::GetFullPath($ExePath) } catch { }
    if (-not (Test-Path -LiteralPath $full)) { throw "Exe bulunamadı: $full" }
    $item = Get-Item -LiteralPath $full
    if ($item.Extension -notmatch '^\.exe$') {
        throw "Doğrudan başlatma için bir .exe verin (gelen: $($item.Extension))."
    }

    $games = Sort-GamesByPlaytime (Add-PlaytimeToGames (Get-VisibleGames))
    $resolved = Resolve-GameByToken $games $Token
    if ($resolved.Error) { throw $resolved.Error }
    $game = $resolved.Game
    $config = Get-Config
    Set-DirectExe $config $game.Key $full
    Write-Ok ("Doğrudan exe kaydedildi: {0}" -f $game.Name)
    Write-Host "  $full" -ForegroundColor DarkGray
    Write-WarnMsg "Bazı oyunlar Steam / Epic / yayıncı başlatıcısı olmadan çalışmaz. Bu bir DRM aşımı değildir; oyun izin veriyorsa exe doğrudan açılır."
}

# --- Interactive list -------------------------------------------------------

# --- ANSI list UI (Hyper / Windows Terminal / conhost) ----------------------

function Get-AnsiEsc { return $script:Esc }

function Write-Ansi([string]$Text) {
    [Console]::Out.Write($Text)
}

function Send-Ansi([string]$Code) {
    [Console]::Out.Write(($script:Esc + $Code))
}

function Get-ConsoleWidth {
    try {
        $w = [Console]::WindowWidth
        if ($w -gt 10) { return $w }
    } catch { }
    return 80
}

function Get-ConsoleHeight {
    try {
        $h = [Console]::WindowHeight
        if ($h -gt 8) { return $h }
    } catch { }
    return 24
}

function Truncate-AnsiLine([string]$Text, [int]$Width) {
    if ($Width -lt 1) { $Width = 1 }
    # Keep strictly shorter than the window width so the line never wraps.
    $max = $Width - 1
    if ($max -lt 1) { $max = 1 }
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    if ($Text.Length -le $max) { return $Text }
    if ($max -le 1) { return $Text.Substring(0, 1) }
    return ($Text.Substring(0, $max - 1) + [char]0x2026)
}

function Append-AnsiLineTo([System.Text.StringBuilder]$Builder, [int]$Row, [string]$Text, [string]$PrefixCodes, [int]$Width) {
    if ($null -eq $Builder) { return }
    if ($Width -lt 1) { $Width = Get-ConsoleWidth }
    $body = Truncate-AnsiLine $Text $Width
    [void]$Builder.Append($script:Esc)
    [void]$Builder.Append('[')
    [void]$Builder.Append($Row)
    [void]$Builder.Append(';1H')
    [void]$Builder.Append($script:Esc)
    [void]$Builder.Append('[2K')
    if ($PrefixCodes) { [void]$Builder.Append($PrefixCodes) }
    [void]$Builder.Append($body)
    if ($PrefixCodes) {
        [void]$Builder.Append($script:Esc)
        [void]$Builder.Append('[0m')
    }
}

function Write-AnsiBuffer([System.Text.StringBuilder]$Builder) {
    if ($null -eq $Builder) { return }
    [Console]::Out.Write($Builder.ToString())
}

function Write-AnsiLineAt([int]$Row, [string]$Text, [string]$PrefixCodes = '') {
    # $Row is 1-based. Clear the line, then write truncated text (no newline).
    $sb = New-Object System.Text.StringBuilder
    Append-AnsiLineTo $sb $Row $Text $PrefixCodes (Get-ConsoleWidth)
    Write-AnsiBuffer $sb
}

function Get-SelectedRowPrefix([bool]$Selected) {
    if ($Selected) { return ($script:Esc + '[30;46m') }
    return ''
}

function Test-RunningMapsEqual($A, $B) {
    if ($null -eq $A -and $null -eq $B) { return $true }
    if ($null -eq $A -or $null -eq $B) { return $false }
    if ($A.Count -ne $B.Count) { return $false }
    foreach ($k in @($A.Keys)) {
        $av = [bool]$A[$k]
        $bv = $false
        if ($B.ContainsKey($k)) { $bv = [bool]$B[$k] }
        if ($av -ne $bv) { return $false }
    }
    return $true
}

function Read-ConsoleKeyOrIdle([int]$TimeoutMs) {
    $deadline = (Get-Date).AddMilliseconds([Math]::Max(50, $TimeoutMs))
    while ((Get-Date) -lt $deadline) {
        if ([Console]::KeyAvailable) {
            return [Console]::ReadKey($true)
        }
        Start-Sleep -Milliseconds 30
    }
    return $null
}

function Enter-AltScreen {
    if ($script:AltScreenActive) { return }
    try { [Console]::TreatControlCAsInput = $true } catch { }
    try { [Console]::CursorVisible = $false } catch { }
    # Alternate buffer, hide cursor, clear, home.
    Write-Ansi ($script:Esc + '[?1049h' + $script:Esc + '[?25l' + $script:Esc + '[2J' + $script:Esc + '[H')
    $script:AltScreenActive = $true
}

function Exit-AltScreen {
    if (-not $script:AltScreenActive) {
        try { [Console]::CursorVisible = $true } catch { }
        try { [Console]::TreatControlCAsInput = $false } catch { }
        return
    }
    Write-Ansi ($script:Esc + '[?25h' + $script:Esc + '[0m' + $script:Esc + '[?1049l')
    $script:AltScreenActive = $false
    try { [Console]::CursorVisible = $true } catch { }
    try { [Console]::TreatControlCAsInput = $false } catch { }
}

function Test-ReadKeyInteractive {
    try {
        if ([Console]::IsInputRedirected) { return $false }
        if ([Console]::IsOutputRedirected) { return $false }
    } catch { }
    try {
        if (-not [Environment]::UserInteractive) { return $false }
    } catch { }
    return $true
}

function Get-SourceColor([string]$Source) {
    switch ($Source) {
        'Steam'  { return 'Blue' }
        'Epic'   { return 'DarkYellow' }
        'Manual' { return 'Magenta' }
        'Riot'   { return 'DarkRed' }
        'PSP'    { return 'DarkCyan' }
        default  { return 'Gray' }
    }
}

function Get-ListLayout($Games) {
    $idxW = [Math]::Max(3, "$($Games.Count)".Length + 1)
    $nameW = 8
    foreach ($g in $Games) {
        if ($g.Name -and $g.Name.Length -gt $nameW) { $nameW = $g.Name.Length }
    }
    $w = Get-ConsoleWidth
    # marker(3) + idx + 2 + name + 2 + src(6) + 2 + time/status, plus margin
    $reserved = 3 + $idxW + 2 + 2 + 6 + 2 + 10 + 1
    $maxName = $w - 1 - $reserved
    if ($maxName -lt 8) { $maxName = 8 }
    if ($nameW -gt $maxName) { $nameW = $maxName }
    return [pscustomobject]@{ IdxW = $idxW; NameW = $nameW; SrcW = 6 }
}

function Get-RunningTag($Game, $RunningMap) {
    if ($null -eq $RunningMap) { return '' }
    $key = $Game.Key
    if ($RunningMap.ContainsKey($key) -and $RunningMap[$key]) { return ' ● açık' }
    return ''
}

function Get-GameRowText($Game, [int]$Index, $Layout, [switch]$Selected, [string]$RunningTag = '') {
    $num = "$Index".PadLeft($Layout.IdxW)
    $nm = [string]$Game.Name
    if ($nm.Length -gt $Layout.NameW) { $nm = $nm.Substring(0, [Math]::Max(1, $Layout.NameW - 1)) + [char]0x2026 }
    $nm = $nm.PadRight($Layout.NameW)
    $src = ([string]$Game.Source).PadRight($Layout.SrcW)
    $hrs = [string](Get-NoteProperty $Game 'PlayLabel' '')
    $right = $hrs
    if ($RunningTag) {
        if ($right) { $right = $right + $RunningTag } else { $right = $RunningTag.Trim() }
    }
    if ($Selected) {
        $marker = [char]0x25B6 + '  '  # ▶
        $text = '{0}{1}  {2}  {3}  {4}' -f $marker, $num, $nm, $src, $right
    } else {
        $text = '   {0}  {1}  {2}  {3}' -f $num, $nm, $src, $right
    }
    return [pscustomobject]@{
        Text       = $text
        SourceName = $Game.Source
        Selected   = [bool]$Selected
    }
}

function Write-GameRowLine($Row, [switch]$Selected) {
    # Fallback (non-ANSI) renderer used by the classic prompt table.
    $line = $Row.Text
    if ($Selected -or $Row.Selected) {
        Write-Host $line -ForegroundColor Black -BackgroundColor Cyan
    } else {
        Write-Host $line -ForegroundColor White
    }
}

function Show-GameTable($Games, [int]$SelectedIndex = -1, $RunningMap = $null) {
    if ($Games.Count -eq 0) {
        Write-WarnMsg "Hiç oyun bulunamadı."
        Write-Host "Steam, Epic veya Riot kütüphanesi taranır. Elle eklemek için:"
        Write-Host '  gaming --add "C:\Yol\oyun.exe"' -ForegroundColor Cyan
        return
    }
    $layout = Get-ListLayout $Games
    $pad = '   '
    $header = ("{0}{1}  {2}  {3}  {4}" -f $pad, ('#'.PadLeft($layout.IdxW)), 'Oyun'.PadRight($layout.NameW), 'Kaynak'.PadRight($layout.SrcW), 'Süre')
    Write-Host ''
    Write-Host $header -ForegroundColor DarkGray
    Write-Host ('-' * [Math]::Min((Get-ConsoleWidth) - 1, $header.Length + 8)) -ForegroundColor DarkGray
    $i = 1
    foreach ($g in $Games) {
        $tag = Get-RunningTag $g $RunningMap
        $row = Get-GameRowText $g $i $layout -Selected:($SelectedIndex -eq ($i - 1)) -RunningTag $tag
        Write-GameRowLine $row -Selected:($SelectedIndex -eq ($i - 1))
        $i++
    }
    Write-Host ''
}

function Get-RunningMap($Games) {
    $map = @{}
    $pspLines = $null
    foreach ($g in $Games) {
        $map[$g.Key] = $false
        try {
            if (Test-PspGame $g) {
                if ($null -eq $pspLines) { $pspLines = @(Get-PpssppCommandLines) }
                $map[$g.Key] = [bool](Test-PspGameRunningIn $g $pspLines)
            } else {
                $map[$g.Key] = [bool](Test-GameProcessRunning $g)
            }
        } catch { }
    }
    return $map
}

function Clear-DirectExe($Config, [string]$Key) {
    $map = Get-DirectExeMap $Config
    if ($map.ContainsKey($Key)) { $map.Remove($Key) | Out-Null }
    $obj = [pscustomobject]@{}
    foreach ($k in ($map.Keys | Sort-Object)) {
        $obj | Add-Member -NotePropertyName $k -NotePropertyValue $map[$k]
    }
    $Config.directExes = $obj
    Save-Config $Config
}

function Invoke-ExePicker($Game) {
    $wasAlt = $script:AltScreenActive
    if ($wasAlt) { Exit-AltScreen }
    try {
        $install = Get-NoteProperty $Game 'InstallDir' $null
        if (-not $install) {
            $p = Get-NoteProperty $Game 'Path' $null
            if ($p -and (Test-Path -LiteralPath $p) -and -not (Get-Item -LiteralPath $p).PSIsContainer) {
                $install = [System.IO.Path]::GetDirectoryName($p)
            } elseif ($p -and (Test-Path -LiteralPath $p)) {
                $install = $p
            }
        }
        if (-not $install -or -not (Test-Path -LiteralPath $install)) {
            Write-ErrMsg "Bu oyun için kurulum klasörü bulunamadı."
            return $false
        }

        $cands = @(Get-InstallExeCandidates $install)
        $current = Get-NoteProperty $Game 'DirectExe' $null
        $recommended = Get-KnownDirectExe $install $Game.Name
        if (-not $recommended) { $recommended = Find-HeuristicMainExe $install $Game.Name }

        Write-Host ''
        Write-Host ("Exe seç: {0}" -f $Game.Name) -ForegroundColor Cyan
        Write-Host "  0  (varsayılan — kaydı sıfırla, otomatik yol)" -ForegroundColor DarkGray
        $i = 1
        $paths = @()
        foreach ($c in @($cands | Sort-Object Launcher, @{Expression='Length'; Descending=$true})) {
            $mark = ''
            if ($current -and $c.Path -ieq $current) { $mark = ' [kayıtlı]' }
            elseif ($recommended -and $c.Path -ieq $recommended) { $mark = ' [önerilen]' }
            $mb = [Math]::Round($c.Length / 1MB, 1)
            Write-Host ("  {0}  {1}  ({2} MB){3}" -f $i, $c.Rel, $mb, $mark)
            $paths += $c.Path
            $i++
        }
        if ($paths.Count -eq 0) {
            Write-WarnMsg "Klasörde uygun bir .exe bulunamadı."
            return $false
        }
        Write-Host -NoNewline "Numara (Enter = iptal, 0 = sıfırla): " -ForegroundColor Cyan
        $line = [Console]::ReadLine()
        if ($null -eq $line -or $line.Trim() -eq '') { return $false }
        $t = $line.Trim()
        if ($t -match '^(q|esc|iptal)$') { return $false }
        if ($t -eq '0' -or $t -match '^(r|reset|sifir|sıfır)') {
            $config = Get-Config
            Clear-DirectExe $config $Game.Key
            $Game.DirectExe = $null
            Write-Ok "Doğrudan exe kaydı silindi; otomatik yol kullanılacak."
            return $true
        }
        if ($t -match '^\d+$') {
            $n = [int]$t
            if ($n -ge 1 -and $n -le $paths.Count) {
                $config = Get-Config
                Set-DirectExe $config $Game.Key $paths[$n - 1]
                $Game.DirectExe = $paths[$n - 1]
                Write-Ok ("Doğrudan exe: {0}" -f $paths[$n - 1])
                return $true
            }
        }
        Write-ErrMsg "Geçersiz seçim."
        return $false
    } finally {
        if ($wasAlt) { Enter-AltScreen }
    }
}

function Write-ProgressScreen([string]$Title, [string[]]$Lines, [string]$Hint) {
    $w = Get-ConsoleWidth
    $h = Get-ConsoleHeight
    $sb = New-Object System.Text.StringBuilder
    $row = 2
    Append-AnsiLineTo $sb 1 '' '' $w
    Append-AnsiLineTo $sb $row $Title ($script:Esc + '[1;37m') $w
    $row += 2
    foreach ($ln in @($Lines)) {
        Append-AnsiLineTo $sb $row $ln '' $w
        $row++
    }
    $foot = $Hint
    if (-not $foot) { $foot = 'Esc: listeye dön' }
    for ($r = $row; $r -lt $h; $r++) {
        Append-AnsiLineTo $sb $r '' '' $w
    }
    Append-AnsiLineTo $sb $h $foot ($script:Esc + '[90m') $w
    Write-AnsiBuffer $sb
}

function Wait-LaunchProgress($Game) {
    $timeoutSec = 60
    $started = Get-Date
    $resends = 0
    while ($true) {
        $elapsed = [int]((Get-Date) - $started).TotalSeconds
        $lines = @(
            ('  {0} Launcher gizli başlatılıyor…' -f [char]0x25B8),
            ('  {0} Oyun yükleniyor… {1} sn' -f [char]0x25B8, $elapsed)
        )
        if (Test-GameProcessRunning $Game) {
            $lines = @(
                ('  {0} Launcher gizlendi' -f [char]0x2714),
                ('  {0} Oyun açıldı' -f [char]0x2714)
            )
            Write-ProgressScreen $Game.Name $lines 'Listeye dönülüyor…'
            try { [void](Hide-LauncherWindows $Game) } catch { }
            Start-Sleep -Milliseconds 800
            return
        }
        if ($elapsed -ge $timeoutSec) {
            $lines = @(
                ('  {0} Launcher gizli başlatıldı' -f [char]0x25B8),
                ('  Zaman aşımı: oyun süreci henüz görünmedi ({0} sn). Listeye dönülüyor.' -f $elapsed)
            )
            $product = [string](Get-NoteProperty $Game 'Product' '')
            $src = ''
            try { $src = [string]$Game.Source } catch { $src = '' }
            if ($src -eq 'Riot' -and $product -eq 'league_of_legends') {
                $lines += @(
                    '  İpucu: Riot Client içinde «Oturumu açık tut» açık olmalı.',
                    '  Oturum kapalıysa sadece Riot Client açılır; oyunu başlatmaz.'
                )
            }
            Write-ProgressScreen $Game.Name $lines 'Oyun birazdan açılabilir; listeye dönebilirsiniz.'
            Start-Sleep -Milliseconds 2200
            return
        }
        Write-ProgressScreen $Game.Name $lines 'Esc: listeye dön'
        try { [void](Hide-LauncherWindows $Game) } catch { }

        # Riot: resend the launch args on a short schedule (no waiting inside the resend).
        if ($Game.Source -eq 'Riot') {
            $uxUp = $false
            if ($resends -lt 2 -and $elapsed -ge 3) {
                try { $uxUp = [bool](Get-Process -Name 'RiotClientUx' -ErrorAction SilentlyContinue) } catch { }
            }
            if (Get-RiotResendDue $elapsed $resends $uxUp) {
                $resends++
                try { Invoke-RiotLaunch $Game -Resend } catch { }
            }
        }

        $sliceEnd = (Get-Date).AddMilliseconds(250)
        while ((Get-Date) -lt $sliceEnd) {
            try {
                if ([Console]::KeyAvailable) {
                    $key = [Console]::ReadKey($true)
                    if ($key.Key -eq 'Escape') { return }
                    if (($key.Key -eq 'C') -and ($key.Modifiers -band [ConsoleModifiers]::Control)) {
                        throw 'ctrl-c'
                    }
                    if ($key.Key -eq 'Q' -and -not $key.KeyChar) { return }
                    if ($key.KeyChar -eq 'q' -or $key.KeyChar -eq 'Q') { return }
                }
            } catch {
                if ("$_" -eq 'ctrl-c') { throw }
            }
            Start-Sleep -Milliseconds 50
        }
    }
}

function Invoke-LaunchFromList($Game) {
    Invoke-LaunchGame $Game -Quiet -NoBlock
    if ($script:AltScreenActive) {
        try { Wait-LaunchProgress $Game } catch {
            if ("$_" -eq 'ctrl-c') { throw }
        }
    }
}

function Get-VisibleWindow([int]$Count, [int]$Selected, [int]$Height) {
    if ($Height -lt 1) { $Height = 1 }
    if ($Count -le $Height) { return [pscustomobject]@{ Start = 0; End = $Count } }
    $start = $Selected - [Math]::Floor($Height / 2)
    if ($start -lt 0) { $start = 0 }
    if (($start + $Height) -gt $Count) { $start = $Count - $Height }
    return [pscustomobject]@{ Start = $start; End = ($start + $Height) }
}

function Invoke-GameListPrompt($Games) {
    $all = @($Games)
    $running = $null
    try { $running = Get-RunningMap $all } catch { $running = @{} }
    Show-GameTable $all -RunningMap $running
    if ($all.Count -eq 0) { return }
    Write-Host "Numara veya ad, d <no> = exe seç, q = çıkış" -ForegroundColor DarkGray
    $view = $all
    while ($true) {
        Write-Host -NoNewline "Seçim: " -ForegroundColor Cyan
        $line = [Console]::ReadLine()
        if ($null -eq $line) { return }
        $token = $line.Trim()
        if ($token -eq '') { continue }
        if ($token -match '^(q|quit|exit|çık|cikis)$') { return }
        if ($token -match '^(d|exe)\s+(.+)$' -or $token -eq 'd' -or $token -eq 'D') {
            $rest = $null
            if ($token -match '^(d|exe)\s+(.+)$') { $rest = $Matches[2] }
            if (-not $rest) {
                Write-Host -NoNewline "Hangi oyun (numara veya ad): " -ForegroundColor Cyan
                $rest = [Console]::ReadLine()
                if ($null -eq $rest) { continue }
                $rest = $rest.Trim()
            }
            $resolved = Resolve-GameByToken $view $rest
            if ($resolved.Error) { Write-ErrMsg $resolved.Error; continue }
            [void](Invoke-ExePicker $resolved.Game)
            continue
        }
        $resolved = Resolve-GameByToken $view $token
        if ($resolved.Error) {
            if ($token -notmatch '^\d+$') {
                $filtered = @($all | Where-Object { $_.Name -like "*$token*" })
                if ($filtered.Count -ge 1) {
                    Write-Host ("{0} sonuç:" -f $filtered.Count) -ForegroundColor DarkGray
                    Show-GameTable $filtered -RunningMap $running
                    $view = $filtered
                    continue
                }
            }
            Write-ErrMsg $resolved.Error
            continue
        }
        try {
            Invoke-LaunchGame $resolved.Game
            Write-Host "Listeye dönüldü. Başka bir oyun seçebilirsiniz (q = çıkış)." -ForegroundColor DarkGray
            try { $running = Get-RunningMap $all } catch { }
            $view = $all
            Show-GameTable $all -RunningMap $running
        } catch {
            Write-ErrMsg $_.Exception.Message
        }
    }
}

function Invoke-GameListInteractive($AllGames) {
    $filter = ''
    $mode = 'none' # none | number | filter
    $selected = 0
    $running = @{}
    $needFull = $true
    $prevSelected = -1
    $prevStart = -1
    $prevWidth = -1
    $prevHeight = -1
    $prevFilter = [string]$null
    $listTop = 4

    try { $running = Get-RunningMap $AllGames } catch { $running = @{} }
    $lastRunCheck = Get-Date

    Enter-AltScreen
    try {
        while ($true) {
            if ($mode -eq 'filter' -and $filter) {
                $view = @($AllGames | Where-Object { $_.Name -like "*$filter*" })
            } else {
                $view = @($AllGames)
            }
            if ($view.Count -eq 0) { $selected = 0 }
            elseif ($selected -ge $view.Count) { $selected = $view.Count - 1 }
            elseif ($selected -lt 0) { $selected = 0 }
            if ($mode -eq 'number' -and $filter -match '^\d+$') {
                $n = [int]$filter
                if ($n -ge 1 -and $n -le $view.Count) { $selected = $n - 1 }
            }

            $width = Get-ConsoleWidth
            $height = Get-ConsoleHeight
            $layout = Get-ListLayout $AllGames
            $avail = $height - 5
            if ($avail -lt 3) { $avail = 3 }
            $window = Get-VisibleWindow $view.Count $selected $avail

            if ($width -ne $prevWidth -or $height -ne $prevHeight) { $needFull = $true }
            if ($filter -ne $prevFilter) { $needFull = $true }
            if ($window.Start -ne $prevStart) { $needFull = $true }

            $header = 'gaming    Ara: '
            if ($filter) { $header = 'gaming    Ara: ' + $filter }
            $colHead = '   {0}  {1}  {2}  {3}' -f ('#'.PadLeft($layout.IdxW)), 'Oyun'.PadRight($layout.NameW), 'Kaynak'.PadRight($layout.SrcW), 'Süre'
            $rule = New-Object string('-', [Math]::Min($width - 1, 60))
            $footer = '↑↓ seç   Enter başlat   yazarak süz   D/Tab exe   q/Esc çıkış'
            $selPrefix = Get-SelectedRowPrefix $true

            if ($needFull) {
                $sb = New-Object System.Text.StringBuilder
                Append-AnsiLineTo $sb 1 $header ($script:Esc + '[1;36m') $width
                Append-AnsiLineTo $sb 2 $colHead ($script:Esc + '[90m') $width
                Append-AnsiLineTo $sb 3 $rule ($script:Esc + '[90m') $width
                if ($view.Count -eq 0) {
                    Append-AnsiLineTo $sb $listTop '   (eşleşme yok)' ($script:Esc + '[90m') $width
                    for ($k = 1; $k -lt $avail; $k++) {
                        Append-AnsiLineTo $sb ($listTop + $k) '' '' $width
                    }
                } else {
                    $drawI = 0
                    for ($i = $window.Start; $i -lt $window.End; $i++) {
                        $tag = Get-RunningTag $view[$i] $running
                        $isSel = ($i -eq $selected)
                        $row = Get-GameRowText $view[$i] ($i + 1) $layout -Selected:$isSel -RunningTag $tag
                        $prefix = Get-SelectedRowPrefix $isSel
                        Append-AnsiLineTo $sb ($listTop + $drawI) $row.Text $prefix $width
                        $drawI++
                    }
                    for ($k = $drawI; $k -lt $avail; $k++) {
                        Append-AnsiLineTo $sb ($listTop + $k) '' '' $width
                    }
                }
                Append-AnsiLineTo $sb $height $footer ($script:Esc + '[90m') $width
                Write-AnsiBuffer $sb
                $needFull = $false
                $prevSelected = $selected
                $prevStart = $window.Start
                $prevWidth = $width
                $prevHeight = $height
                $prevFilter = $filter
            } elseif ($selected -ne $prevSelected -and $view.Count -gt 0) {
                # Arrow-key move with the same viewport: rewrite only the two rows, one Write.
                $sb = New-Object System.Text.StringBuilder
                $toDraw = @($prevSelected, $selected)
                foreach ($i in $toDraw) {
                    if ($i -lt 0 -or $i -ge $view.Count) { continue }
                    if ($i -lt $window.Start -or $i -ge $window.End) { continue }
                    $tag = Get-RunningTag $view[$i] $running
                    $isSel = ($i -eq $selected)
                    $row = Get-GameRowText $view[$i] ($i + 1) $layout -Selected:$isSel -RunningTag $tag
                    $prefix = Get-SelectedRowPrefix $isSel
                    $screenRow = $listTop + ($i - $window.Start)
                    Append-AnsiLineTo $sb $screenRow $row.Text $prefix $width
                }
                Write-AnsiBuffer $sb
                $prevSelected = $selected
            }

            $key = $null
            try {
                $key = Read-ConsoleKeyOrIdle 2000
            } catch {
                Exit-AltScreen
                Invoke-GameListPrompt $AllGames
                return
            }

            if ($null -eq $key) {
                # Idle (~2 s): refresh running markers. Never call Get-Process on a keypress.
                $newRunning = @{}
                try { $newRunning = Get-RunningMap $AllGames } catch { $newRunning = $running }
                $lastRunCheck = Get-Date
                if (-not (Test-RunningMapsEqual $running $newRunning)) {
                    $running = $newRunning
                    $needFull = $true
                }
                continue
            }

            $k = $key.Key
            $ch = $key.KeyChar
            $mod = $key.Modifiers

            if (($k -eq 'C') -and ($mod -band [ConsoleModifiers]::Control)) { return }
            if ($k -eq 'Escape') { return }
            if ($k -eq 'UpArrow') {
                if ($selected -gt 0) { $selected-- }
                continue
            }
            if ($k -eq 'DownArrow') {
                if ($selected -lt ($view.Count - 1)) { $selected++ }
                continue
            }
            if ($k -eq 'PageUp') { $selected = [Math]::Max(0, $selected - $avail); continue }
            if ($k -eq 'PageDown') { $selected = [Math]::Min([Math]::Max(0, $view.Count - 1), $selected + $avail); continue }
            if ($k -eq 'Home') { $selected = 0; continue }
            if ($k -eq 'End') { if ($view.Count -gt 0) { $selected = $view.Count - 1 }; continue }
            if ($k -eq 'Enter') {
                if ($mode -eq 'number' -and $filter -match '^\d+$') {
                    $n = [int]$filter
                    if ($n -ge 1 -and $n -le $view.Count) { $selected = $n - 1 }
                }
                if ($view.Count -eq 0) { continue }
                try {
                    Invoke-LaunchFromList $view[$selected]
                    try { $running = Get-RunningMap $AllGames } catch { }
                    $lastRunCheck = Get-Date
                    $filter = ''
                    $mode = 'none'
                    $needFull = $true
                    $prevSelected = -1
                    $prevStart = -1
                    if (-not $script:AltScreenActive) { Enter-AltScreen }
                    else {
                        Write-Ansi ($script:Esc + '[2J' + $script:Esc + '[H')
                    }
                } catch {
                    if ("$_" -eq 'ctrl-c') { return }
                    $needFull = $true
                }
                continue
            }
            if ($k -eq 'Tab' -or (($k -eq 'D') -and ($mode -ne 'filter') -and $filter -eq '' -and $ch -and ([char]::ToLowerInvariant($ch) -eq 'd'))) {
                if ($view.Count -eq 0) { continue }
                [void](Invoke-ExePicker $view[$selected])
                $needFull = $true
                $prevSelected = -1
                if (-not $script:AltScreenActive) { Enter-AltScreen }
                else { Write-Ansi ($script:Esc + '[2J' + $script:Esc + '[H') }
                continue
            }
            if ($k -eq 'Backspace') {
                if ($filter.Length -gt 0) {
                    $filter = $filter.Substring(0, $filter.Length - 1)
                    if ($filter -eq '') { $mode = 'none' }
                    if ($mode -eq 'filter') { $selected = 0 }
                    $needFull = $true
                }
                continue
            }
            if ($ch -and -not [char]::IsControl($ch)) {
                if (($ch -eq 'q' -or $ch -eq 'Q') -and $mode -ne 'filter' -and $filter -eq '') { return }
                if ($mode -eq 'none') {
                    if ($ch -match '^\d$') { $mode = 'number' } else { $mode = 'filter'; $selected = 0 }
                }
                if ($mode -eq 'number' -and $ch -notmatch '^\d$') {
                    $mode = 'filter'
                    $selected = 0
                }
                $filter += $ch
                if ($mode -eq 'filter') { $selected = 0 }
                $needFull = $true
                continue
            }
        }
    } finally {
        Exit-AltScreen
    }
}


function Invoke-GameList {
    Write-Info "Oyunlar yükleniyor..."
    $games = Sort-GamesByPlaytime (Add-PlaytimeToGames (Get-VisibleGames))
    if ($games.Count -eq 0) {
        Show-GameTable $games
        return
    }
    try { [void](Invoke-RiotPrewarm $games) } catch { }
    if (Test-ReadKeyInteractive) {
        try {
            Invoke-GameListInteractive $games
            return
        } catch {
            try { Exit-AltScreen } catch { }
            Write-WarnMsg "Etkileşimli liste kullanılamadı; klasik moda geçiliyor."
        }
    }
    Invoke-GameListPrompt $games
}

# --- Argument parsing -------------------------------------------------------

function Get-FlagValues([string[]]$List, [string[]]$Names, [ref]$Consumed) {
    $values = @()
    for ($i = 0; $i -lt $List.Count; $i++) {
        if ($Names -contains $List[$i]) {
            $Consumed.Value += $i
            if (($i + 1) -lt $List.Count) {
                $values += $List[$i + 1]
                $Consumed.Value += ($i + 1)
                $i++
            } else {
                $values += ''
            }
        }
    }
    return $values
}

# --- v6: CLI yardımcıları (argüman birleştirme) -----------------------------

# Bayraktan sonra gelen parçaları (sonraki --bayrağa kadar) boşlukla birleştirir.
# Tırnaklı tek parça aynen kalır; kabuğun böldüğü tırnaksız yollar birleşir.
function Join-CliValueTokens([string[]]$Tokens) {
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($t in @($Tokens)) {
        if ($null -eq $t) { continue }
        if ($t -match '^--') { break }
        $parts.Add($t)
    }
    $joined = ($parts -join ' ').Trim()
    if ($joined.Length -ge 2 -and (($joined.StartsWith('"') -and $joined.EndsWith('"')) -or ($joined.StartsWith("'") -and $joined.EndsWith("'")))) {
        $joined = $joined.Substring(1, $joined.Length - 2)
    }
    return $joined
}

# Kullanıcının yazdığı yolu düzeltir: kırpar, tırnakları atar, %VAR% açar,
# Windows'ta köklü yolları tam yola çevirir.
function Resolve-UserPath([string]$Raw) {
    if ($null -eq $Raw) { return '' }
    $s = $Raw.Trim()
    if ($s.Length -ge 2 -and (($s.StartsWith('"') -and $s.EndsWith('"')) -or ($s.StartsWith("'") -and $s.EndsWith("'")))) {
        $s = $s.Substring(1, $s.Length - 2).Trim()
    }
    try { $s = [Environment]::ExpandEnvironmentVariables($s) } catch { }
    $onWindows = ($env:OS -match 'Windows')
    if ($onWindows -and ($s -match '^[A-Za-z]:[\\/]' -or $s.StartsWith('\\'))) {
        try { $s = [System.IO.Path]::GetFullPath($s) } catch { }
    }
    return $s
}

# $Flag'ten sonraki parçalar (sonraki --bayrağa kadar).
function Get-TokensAfterFlag([string[]]$Argv, [string]$Flag) {
    $out = @()
    $list = @($Argv)
    $start = [array]::IndexOf($list, $Flag)
    if ($start -lt 0) { return $out }
    for ($i = $start + 1; $i -lt $list.Count; $i++) {
        if ($list[$i] -match '^--') { break }
        $out += $list[$i]
    }
    return $out
}

function Test-FileExistsSafe([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    try { return [System.IO.File]::Exists($Path) } catch { return $false }
}

# --add için yol: parçaları en uzundan en kısaya birleştirir, var olan ilk dosyayı seçer.
# Hiçbiri yoksa hepsini birleştirip döndürür (hata iletisi tam yolu göstersin).
function Get-AddPathFromTokens([string[]]$Tokens) {
    $items = @()
    foreach ($t in @($Tokens)) {
        if ($null -eq $t) { continue }
        if ($t -match '^--') { break }
        $items += $t
    }
    if ($items.Count -eq 0) { return '' }
    for ($n = $items.Count; $n -ge 1; $n--) {
        $cand = Resolve-UserPath ((@($items[0..($n - 1)])) -join ' ')
        if (Test-FileExistsSafe $cand) { return $cand }
    }
    return (Resolve-UserPath ($items -join ' '))
}

# Elle oyun ekleme: hem CLI hem tepsi penceresi kullanır. Hata fırlatmaz, sonuç nesnesi döner.
# Status: added | duplicate-name | duplicate-path | invalid
function Add-GameFromPath([string]$Path, [string]$Name) {
    $mk = {
        param([bool]$Ok, [string]$Status, [string]$Message, [string]$GameName, [string]$FullPath, [string]$Existing)
        return [pscustomobject]@{ Ok = $Ok; Status = $Status; Message = $Message; Name = $GameName; Path = $FullPath; ExistingName = $Existing }
    }
    $full = Resolve-UserPath $Path
    if ([string]::IsNullOrWhiteSpace($full)) {
        return (& $mk $false 'invalid' 'Dosya yolu boş.' '' '' '')
    }
    try { $full = [System.IO.Path]::GetFullPath($full) } catch { }
    $err = $null
    if (-not (Test-SupportedLaunchPath $full ([ref]$err))) {
        return (& $mk $false 'invalid' ([string]$err) '' $full '')
    }

    if ([string]::IsNullOrWhiteSpace($Name)) {
        $Name = Get-DefaultGameNameFromPath $full
    }
    $Name = ([string]$Name).Trim()
    if ([string]::IsNullOrWhiteSpace($Name)) {
        return (& $mk $false 'invalid' 'Oyun adı boş olamaz.' '' $full '')
    }

    $config = Get-Config
    $manual = @($config.manual)
    foreach ($item in $manual) {
        if ([string]$item.name -eq $Name) {
            return (& $mk $false 'duplicate-name' ("Bu ad zaten kayıtlı: {0}." -f $Name) $Name $full ([string]$item.name))
        }
        if ([string]$item.path -ieq $full) {
            return (& $mk $false 'duplicate-path' ("Bu yol zaten kayıtlı ({0})." -f $item.name) $Name $full ([string]$item.name))
        }
    }
    $entry = [pscustomobject]@{ name = $Name; path = $full }
    $config.manual = @($manual + $entry)
    Save-Config $config
    return (& $mk $true 'added' ("Eklendi: {0}" -f $Name) $Name $full '')
}

# Ekle penceresindeki canlı geri bildirim (yazdıkça çağrılır).
function Test-AddPathStatus([string]$Text) {
    $p = Resolve-UserPath $Text
    if ([string]::IsNullOrWhiteSpace($p)) {
        return [pscustomobject]@{ Ok = $false; State = 'empty'; Message = ''; Path = '' }
    }
    if (-not (Test-FileExistsSafe $p)) {
        return [pscustomobject]@{ Ok = $false; State = 'missing'; Message = '✗ Yol bulunamadı'; Path = $p }
    }
    $err = $null
    if (-not (Test-SupportedLaunchPath $p ([ref]$err))) {
        return [pscustomobject]@{ Ok = $false; State = 'unsupported'; Message = '✗ Desteklenmeyen dosya türü (.exe .lnk .iso .cso .chd)'; Path = $p }
    }
    return [pscustomobject]@{ Ok = $true; State = 'ok'; Message = '✓ Dosya bulundu'; Path = $p }
}

function Invoke-AddGame([string]$Path, [string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "--add için bir yol gerekir. Örnek: gaming --add `"C:\Games\oyun.exe`""
    }
    $r = Add-GameFromPath $Path $Name
    if ($r.Status -eq 'duplicate-path') {
        Write-WarnMsg ("Bu yol zaten kayıtlı ({0})." -f $r.ExistingName)
        return
    }
    if ($r.Status -eq 'duplicate-name') {
        throw ("{0} Farklı bir ad için --name kullanın veya önce --remove ile silin." -f $r.Message)
    }
    if (-not $r.Ok) { throw $r.Message }
    Write-Ok $r.Message
    Write-Host "  $($r.Path)" -ForegroundColor DarkGray
    if ((Test-PspExtension $r.Path) -and -not (Find-PpssppExe)) {
        Write-WarnMsg "PPSSPP bulunamadı; bu oyun PPSSPP kurulunca açılır."
    }
}

# --- v6.1: listeden silme / gizleme ------------------------------------------
# Elle eklenen oyunlar config.json'dan silinir (mevcut --remove mantığı).
# Otomatik bulunanlar (Steam/Epic/Riot/PSP) yenilemede geri geleceği için %APPDATA%\gaming\hidden.json'a yazılır
# ve listelerden süzülür. Oyun dosyalarına asla dokunulmaz.

function Get-HiddenPath { return (Join-Path $script:AppDataDir 'hidden.json') }

function Get-HiddenList {
    $p = Get-HiddenPath
    if (-not (Test-FileExistsSafe $p)) { return @() }
    try {
        $raw = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
        $data = ConvertFrom-Json $raw
        $out = @()
        foreach ($e in @($data)) {
            if ($null -eq $e) { continue }
            $k = [string](Get-NoteProperty $e 'key' '')
            if (-not $k) { continue }
            $out += [pscustomobject]@{
                key    = $k
                name   = [string](Get-NoteProperty $e 'name' $k)
                source = [string](Get-NoteProperty $e 'source' '')
            }
        }
        return $out
    } catch { return @() }
}

function Save-HiddenList($List) {
    $json = ConvertTo-Json -InputObject @($List) -Depth 4
    $enc = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText((Get-HiddenPath), $json, $enc)
}

function Add-HiddenGame($Game) {
    $key = [string]$Game.Key
    if ([string]::IsNullOrWhiteSpace($key)) { return $false }
    $list = @(Get-HiddenList)
    foreach ($e in $list) {
        if ([string]$e.key -ieq $key) { return $true }
    }
    $list += [pscustomobject]@{ key = $key; name = [string]$Game.Name; source = [string]$Game.Source }
    Save-HiddenList $list
    return $true
}

# $Keys listedeki anahtarları geri getirir; $All = hepsi. Geri getirilen sayıyı döndürür.
function Remove-HiddenKeys([string[]]$Keys, [switch]$All) {
    $list = @(Get-HiddenList)
    if ($list.Count -eq 0) { return 0 }
    if ($All) {
        Save-HiddenList @()
        return $list.Count
    }
    $kept = @($list | Where-Object { $Keys -notcontains [string]$_.key })
    $n = $list.Count - $kept.Count
    if ($n -gt 0) { Save-HiddenList $kept }
    return $n
}

function Remove-HiddenGames($Games) {
    $h = @(Get-HiddenList)
    if ($h.Count -eq 0) { return @($Games) }
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($e in $h) { [void]$set.Add([string]$e.key) }
    return @($Games | Where-Object { -not $set.Contains([string]$_.Key) })
}

# Listelerde görünen oyunlar (gizlenenler çıkarılmış).
function Get-VisibleGames { return @(Remove-HiddenGames (Get-AllGames)) }

# Elle eklenen oyunu config.json'dan siler (--remove ile aynı mantık). Silindiyse $true.
function Remove-ManualGameByName([string]$Name) {
    $config = Get-Config
    $before = @($config.manual).Count
    $config.manual = @($config.manual | Where-Object { [string]$_.name -ne $Name })
    Save-Config $config
    return (@($config.manual).Count -lt $before)
}

# Tepsi ve CLI için tek giriş: manuel -> sil, otomatik -> gizle. Dosyalara dokunmaz.
# Mode: removed | hidden
function Remove-GameFromList($Game) {
    $name = [string]$Game.Name
    if ([string]$Game.Source -eq 'Manual') {
        [void](Remove-ManualGameByName $name)
        return [pscustomobject]@{ Ok = $true; Mode = 'removed'; Name = $name; Message = ("Silindi: {0}" -f $name) }
    }
    if (Add-HiddenGame $Game) {
        return [pscustomobject]@{ Ok = $true; Mode = 'hidden'; Name = $name; Message = ("Listeden gizlendi: {0}" -f $name) }
    }
    return [pscustomobject]@{ Ok = $false; Mode = 'none'; Name = $name; Message = ("Gizlenemedi: {0}" -f $name) }
}

# --unhide için: numara (gizli listedeki sıra), tam/kısmi ad, ya da hepsi.
function Resolve-HiddenToken($List, [string]$Token) {
    $items = @($List)
    $t = ([string]$Token).Trim()
    if ($t -match '^(hepsi|hepsini|all|\*)$') { return $items }
    if ($t -match '^\d+$') {
        $n = [int]$t
        if ($n -ge 1 -and $n -le $items.Count) { return @($items[$n - 1]) }
        throw "Gizli listedeki numara geçersiz: $t"
    }
    $exact = @($items | Where-Object { [string]$_.name -ieq $t })
    if ($exact.Count -eq 1) { return $exact }
    $part = @($items | Where-Object { ([string]$_.name).IndexOf($t, [System.StringComparison]::CurrentCultureIgnoreCase) -ge 0 })
    if ($part.Count -eq 1) { return $part }
    if ($part.Count -gt 1) { throw ("Birden fazla eşleşme: {0}. Daha net bir ad yazın." -f (($part | ForEach-Object { $_.name }) -join ', ')) }
    throw "Gizli listede bulunamadı: $t"
}

function Invoke-ShowHidden {
    $list = @(Get-HiddenList)
    if ($list.Count -eq 0) {
        Write-Host "Gizlenmiş oyun yok."
        return
    }
    Write-Info "Gizlenen oyunlar (geri getirmek için: gaming --unhide <numara|ad|hepsi>):"
    for ($i = 0; $i -lt $list.Count; $i++) {
        Write-Host ("  {0,3}  {1}  [{2}]" -f ($i + 1), $list[$i].name, $list[$i].source)
    }
}

function Invoke-UnhideGame([string]$Token) {
    if ([string]::IsNullOrWhiteSpace($Token)) {
        throw "--unhide için bir numara, ad veya 'hepsi' gerekir. Liste: gaming --hidden"
    }
    $list = @(Get-HiddenList)
    if ($list.Count -eq 0) { Write-Host "Gizlenmiş oyun yok."; return }
    $picked = @(Resolve-HiddenToken $list $Token)
    $n = Remove-HiddenKeys @($picked | ForEach-Object { [string]$_.key })
    Write-Ok ("Geri getirildi: {0}" -f (($picked | ForEach-Object { $_.name }) -join ', '))
}

# Tepsi aramasına göre sıralı liste. Sayı yazılırsa, TAM (süzülmemiş) listedeki o numaralı oyun
# en üstte gelir; adında o rakamlar geçenler ondan sonra. Aralık dışı sayı normal ad aramasıdır.
# Dönüş: { Number = tam listedeki 1 tabanlı sıra; Game }
function Get-TrayFilteredGames($Games, [string]$Query) {
    $all = @($Games)
    $q = ([string]$Query).Trim()
    $out = @()
    $first = -1
    if ($q -match '^\d+$') {
        $n = 0
        if ([int]::TryParse($q, [ref]$n) -and $n -ge 1 -and $n -le $all.Count) { $first = $n - 1 }
    }
    if ($first -ge 0) {
        $out += [pscustomobject]@{ Number = ($first + 1); Game = $all[$first] }
    }
    for ($i = 0; $i -lt $all.Count; $i++) {
        if ($i -eq $first) { continue }
        if ($q -ne '') {
            $name = [string]$all[$i].Name
            if ($name.IndexOf($q, [System.StringComparison]::CurrentCultureIgnoreCase) -lt 0) { continue }
        }
        $out += [pscustomobject]@{ Number = ($i + 1); Game = $all[$i] }
    }
    return $out
}

# --- v6.1: görev çubuğu kimliği (AppUserModelID, yeniden başlatma simgesi, WM_SETICON) ----------
# Amaç: liste penceresi açılınca görev çubuğunda PowerShell simgesi yerine gaming simgesi görünsün
# ve pencere PowerShell altında gruplanmasın. Ayrı derlenir: başarısız olursa tepsi yine çalışır.

$script:TrayAppId = 'reis622.gaming'

$script:TrayShellSource = @'
using System;
using System.Runtime.InteropServices;

public static class GamingShell
{
    [StructLayout(LayoutKind.Sequential)]
    public struct PropertyKey { public Guid fmtid; public uint pid; }

    [StructLayout(LayoutKind.Sequential)]
    public struct PropVariant { public ushort vt; public ushort w1; public ushort w2; public ushort w3; public IntPtr p1; public IntPtr p2; }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IPropertyStore
    {
        [PreserveSig] int GetCount(out uint cProps);
        [PreserveSig] int GetAt(uint iProp, out PropertyKey pkey);
        [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant pv);
        [PreserveSig] int SetValue(ref PropertyKey key, ref PropVariant pv);
        [PreserveSig] int Commit();
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SetCurrentProcessExplicitAppUserModelID(string appId);

    [DllImport("shell32.dll")]
    private static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore store);

    [DllImport("propsys.dll", CharSet = CharSet.Unicode)]
    private static extern int InitPropVariantFromString(string psz, out PropVariant pv);

    [DllImport("ole32.dll")]
    private static extern int PropVariantClear(ref PropVariant pv);

    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

    public static int SetAppId(string id) { return SetCurrentProcessExplicitAppUserModelID(id); }

    private static void SetString(IPropertyStore store, uint pid, string value)
    {
        PropertyKey key = new PropertyKey();
        key.fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
        key.pid = pid;
        PropVariant pv;
        Marshal.ThrowExceptionForHR(InitPropVariantFromString(value, out pv));
        try { Marshal.ThrowExceptionForHR(store.SetValue(ref key, ref pv)); }
        finally { PropVariantClear(ref pv); }
    }

    // pid: 5 = ID, 2 = RelaunchCommand, 3 = RelaunchIconResource, 4 = RelaunchDisplayNameResource.
    // Windows, yeniden başlatma özelliklerini ancak üçü birlikte varsa kullanır.
    public static void ApplyWindowIdentity(IntPtr hwnd, string appId, string relaunchCommand, string iconResource, string displayName)
    {
        Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
        IPropertyStore store;
        int hr = SHGetPropertyStoreForWindow(hwnd, ref iid, out store);
        if (hr != 0 || store == null) { Marshal.ThrowExceptionForHR(hr); return; }
        try
        {
            SetString(store, 5, appId);
            if (!String.IsNullOrEmpty(relaunchCommand) && !String.IsNullOrEmpty(iconResource))
            {
                SetString(store, 2, relaunchCommand);
                SetString(store, 3, iconResource);
                SetString(store, 4, displayName);
            }
            store.Commit();
        }
        finally { Marshal.ReleaseComObject(store); }
    }

    public static void SetWindowIcons(IntPtr hwnd, IntPtr big, IntPtr small)
    {
        SendMessage(hwnd, 0x0080, new IntPtr(1), big);
        SendMessage(hwnd, 0x0080, new IntPtr(0), small);
    }
}
'@

# Pencere oluşturulmadan ÖNCE çağrılır (Invoke-Tray başında).
function Initialize-TrayShell {
    $t = $script:T
    $t.Shell = $false
    try {
        if (-not ('GamingShell' -as [type])) {
            Add-Type -TypeDefinition $script:TrayShellSource -ErrorAction Stop
        }
        $t.Shell = $true
    } catch {
        Write-TrayLog ("Görev çubuğu kimliği derlenemedi (simge PowerShell'e düşebilir): " + $_.Exception.Message)
        return
    }
    try {
        $hr = [GamingShell]::SetAppId($script:TrayAppId)
        if ($hr -ne 0) { Write-TrayLog ("SetCurrentProcessExplicitAppUserModelID hata kodu: " + $hr) }
    } catch { Write-TrayLog ("AppUserModelID ayarlanamadı: " + $_.Exception.Message) }
}

# Her pencerenin HandleCreated olayında çağrılır: pencereye kimlik + simge atar.
function Set-TrayWindowIdentity($Form) {
    $t = $script:T
    if (-not $t.Shell) { return }
    try {
        $iconPath = Get-TrayIconPath
        $relaunch = ''
        $iconRes = ''
        if ($iconPath -and $script:SelfDir -and (Test-FileExistsSafe ($script:SelfDir.TrimEnd('\', '/') + '\gaming-tray.vbs'))) {
            $relaunch = Get-TrayAutoStartCommand $script:SelfDir
            $iconRes = $iconPath + ',0'
        }
        [GamingShell]::ApplyWindowIdentity($Form.Handle, $script:TrayAppId, $relaunch, $iconRes, 'gaming')
    } catch { Write-TrayLog ("Pencere kimliği ayarlanamadı: " + $_.Exception.Message) }
    try {
        if ($t.IconBig -and $t.IconSmall) {
            [GamingShell]::SetWindowIcons($Form.Handle, $t.IconBig.Handle, $t.IconSmall.Handle)
        }
    } catch { Write-TrayLog ("WM_SETICON: " + $_.Exception.Message) }
}

# =============================================================================
# v6: Tepsi (tray) modu
# =============================================================================
# Not: Bu bölümdeki WinForms kodu yalnızca Windows'ta çalışır. İş parçacığı
# (runspace) yardımcıları ve ekleme/autostart yardımcıları ise ayrı ayrı test edilebilir.

$script:TrayRunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$script:TrayRunName = 'gaming-tray'
$script:TrayMutexName = 'Local\GamingTrayInstance'
$script:TrayShowEventName = 'Local\GamingTrayShow'
$script:TrayExitEventName = 'Local\GamingTrayExit'
$script:SelfPath = $PSCommandPath
$script:SelfDir = $PSScriptRoot
$script:T = @{}
$script:TrayJobs = @()

# --- Autostart (HKCU Run + gizli .vbs) ---------------------------------------

function Get-TrayAutoStartCommand([string]$Dir) {
    $vbs = $Dir.TrimEnd('\', '/') + '\gaming-tray.vbs'
    return ('wscript.exe //B //Nologo "{0}"' -f $vbs)
}

# wscript konsol açmadan çalıştırır; pencere stili 0 = gizli.
function Get-TrayVbsText([string]$Dir) {
    $ps1 = $Dir.TrimEnd('\', '/') + '\gaming.ps1'
    $lines = @(
        "' gaming tepsi uygulamasi: konsol penceresi acmadan baslatir (pencere stili 0 = gizli).",
        'Set sh = CreateObject("WScript.Shell")',
        ('sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File ""{0}"" --tray", 0, False' -f $ps1)
    )
    return (($lines -join "`r`n") + "`r`n")
}

# .vbs UTF-16 LE + BOM yazılır: wscript ANSI okuduğu için Türkçe harfli kullanıcı yolları bozulmasın.
function Write-TrayVbsFile([string]$Dir) {
    $path = $Dir.TrimEnd('\', '/') + '\gaming-tray.vbs'
    $enc = New-Object System.Text.UnicodeEncoding($false, $true)
    [System.IO.File]::WriteAllText($path, (Get-TrayVbsText $Dir), $enc)
    return $path
}

function Test-TrayAutoStart {
    try {
        $v = Get-ItemProperty -LiteralPath $script:TrayRunKey -Name $script:TrayRunName -ErrorAction SilentlyContinue
        return ($null -ne $v)
    } catch { return $false }
}

function Enable-TrayAutoStart([string]$Dir) {
    [void](Write-TrayVbsFile $Dir)
    Set-ItemProperty -LiteralPath $script:TrayRunKey -Name $script:TrayRunName -Value (Get-TrayAutoStartCommand $Dir) -Type String
}

function Disable-TrayAutoStart {
    try { Remove-ItemProperty -LiteralPath $script:TrayRunKey -Name $script:TrayRunName -ErrorAction SilentlyContinue } catch { }
}

function Write-TrayLog([string]$Message) {
    try {
        $p = Join-Path $script:AppDataDir 'tray.log'
        if ([System.IO.File]::Exists($p) -and ((Get-Item -LiteralPath $p).Length -gt 200KB)) {
            Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        }
        Add-Content -LiteralPath $p -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $Message) -Encoding UTF8
    } catch { }
}

function Get-TrayIconPath {
    $cands = @()
    if ($script:SelfDir) { $cands += (Join-Path $script:SelfDir 'gaming-icon.ico') }
    $cands += (Join-Path $script:AppDataDir 'gaming-icon.ico')
    foreach ($c in $cands) {
        if (Test-FileExistsSafe $c) { return $c }
    }
    return $null
}

# --- Arka plan işleri (UI donmasın) -------------------------------------------
# Oyun listesini yüklemek, çalışan oyunları taramak ve oyun başlatmak (Steam/Riot
# beklemeleri saniyeler sürebilir) UI iş parçacığında DEĞİL, bir RunspacePool içinde yapılır.
# Her iş, gaming.ps1'i kendi runspace'inde dot-source eder (ana akış atlanır) ve aynı
# v5 fonksiyonlarını çağırır.

$script:TrayBootstrap = @'
param($Self, $Work, $Arg)
$global:GamingNoMain = $true
if (-not (Get-Command Invoke-LaunchGame -ErrorAction SilentlyContinue)) { . $Self }
switch ($Work) {
    'load'    { Sort-GamesByPlaytime (Add-PlaytimeToGames (Get-VisibleGames)) }
    'running' { Get-RunningMap $Arg }
    'launch'  { Invoke-LaunchGame $Arg -Quiet }
    'probe'   { 'ok' }
    default   { throw "Bilinmeyen iş: $Work" }
}
'@

function New-TrayPool {
    $pool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, 3)
    $pool.Open()
    return $pool
}

function Start-TrayJob($Pool, [string]$Work, $Arg, [string]$Self) {
    $ps = [System.Management.Automation.PowerShell]::Create()
    $ps.RunspacePool = $Pool
    [void]$ps.AddScript($script:TrayBootstrap)
    [void]$ps.AddArgument($Self)
    [void]$ps.AddArgument($Work)
    [void]$ps.AddArgument($Arg)
    $async = $ps.BeginInvoke()
    return [pscustomobject]@{ Ps = $ps; Async = $async; Work = $Work; Arg = $Arg; Started = (Get-Date); Notified = $false }
}

# Biten bir işin sonucunu alır ve kaynağını bırakır. Hata fırlatmaz.
function Receive-TrayJob($Job) {
    $items = @()
    $errText = ''
    try {
        $out = $Job.Ps.EndInvoke($Job.Async)
        foreach ($o in $out) { $items += $o }
    } catch {
        $errText = $_.Exception.Message
        if ($_.Exception.InnerException) { $errText = $_.Exception.InnerException.Message }
    }
    if (-not $errText) {
        try {
            foreach ($er in $Job.Ps.Streams.Error) { $errText = [string]$er; break }
        } catch { }
    }
    try { $Job.Ps.Dispose() } catch { }
    return [pscustomobject]@{ Job = $Job; Output = $items; Error = $errText }
}


# --- Tepsi: yerel yardımcılar (koyu menü, koyu başlık, arama ipucu) -----------

$script:TrayNativeSource = @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class GamingTrayDarkColors : ProfessionalColorTable
{
    private static Color Rgb(int r, int g, int b) { return Color.FromArgb(r, g, b); }
    public override Color ToolStripDropDownBackground { get { return Rgb(44, 44, 44); } }
    public override Color ImageMarginGradientBegin { get { return Rgb(44, 44, 44); } }
    public override Color ImageMarginGradientMiddle { get { return Rgb(44, 44, 44); } }
    public override Color ImageMarginGradientEnd { get { return Rgb(44, 44, 44); } }
    public override Color MenuBorder { get { return Rgb(70, 70, 70); } }
    public override Color MenuItemBorder { get { return Rgb(58, 58, 58); } }
    public override Color MenuItemSelected { get { return Rgb(58, 58, 58); } }
    public override Color MenuItemSelectedGradientBegin { get { return Rgb(58, 58, 58); } }
    public override Color MenuItemSelectedGradientEnd { get { return Rgb(58, 58, 58); } }
    public override Color MenuItemPressedGradientBegin { get { return Rgb(58, 58, 58); } }
    public override Color MenuItemPressedGradientMiddle { get { return Rgb(58, 58, 58); } }
    public override Color MenuItemPressedGradientEnd { get { return Rgb(58, 58, 58); } }
    public override Color SeparatorDark { get { return Rgb(70, 70, 70); } }
    public override Color SeparatorLight { get { return Rgb(70, 70, 70); } }
    public override Color CheckBackground { get { return Rgb(0, 103, 140); } }
    public override Color CheckSelectedBackground { get { return Rgb(0, 103, 140); } }
    public override Color CheckPressedBackground { get { return Rgb(0, 103, 140); } }
}

public static class GamingTrayNative
{
    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);

    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
    private static extern int SetWindowTheme(IntPtr hwnd, string appName, string idList);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, string lParam);

    public static void DarkTitleBar(IntPtr hwnd)
    {
        int v = 1;
        if (DwmSetWindowAttribute(hwnd, 20, ref v, 4) != 0) { DwmSetWindowAttribute(hwnd, 19, ref v, 4); }
    }

    public static void DarkScrollbars(IntPtr hwnd) { SetWindowTheme(hwnd, "DarkMode_Explorer", null); }

    public static void CueBanner(IntPtr hwnd, string text) { SendMessage(hwnd, 0x1501, new IntPtr(1), text); }
}
'@

function Initialize-TrayNative {
    if ('GamingTrayNative' -as [type]) { $script:T.Native = $true; return }
    try {
        Add-Type -TypeDefinition $script:TrayNativeSource -ReferencedAssemblies @('System.Windows.Forms', 'System.Drawing') -ErrorAction Stop
        $script:T.Native = $true
    } catch {
        $script:T.Native = $false
        Write-TrayLog ("Yerel yardımcılar derlenemedi (koyu başlık/menü kapalı): " + $_.Exception.Message)
    }
}

function Invoke-TrayNativeSafe([string]$Method, $Handle, [string]$Text) {
    if (-not $script:T.Native) { return }
    try {
        switch ($Method) {
            'title' { [GamingTrayNative]::DarkTitleBar($Handle) }
            'scroll' { [GamingTrayNative]::DarkScrollbars($Handle) }
            'cue' { [GamingTrayNative]::CueBanner($Handle, $Text) }
        }
    } catch { }
}

function Initialize-TrayColors {
    $c = @{}
    $c.Bg = [System.Drawing.Color]::FromArgb(32, 32, 32)
    $c.Panel = [System.Drawing.Color]::FromArgb(43, 43, 43)
    $c.Line = [System.Drawing.Color]::FromArgb(52, 52, 52)
    $c.Border = [System.Drawing.Color]::FromArgb(61, 61, 61)
    $c.Text = [System.Drawing.Color]::FromArgb(242, 242, 242)
    $c.Dim = [System.Drawing.Color]::FromArgb(160, 160, 160)
    $c.Sel = [System.Drawing.Color]::FromArgb(9, 71, 113)
    $c.SelBar = [System.Drawing.Color]::FromArgb(96, 205, 255)
    $c.Field = [System.Drawing.Color]::FromArgb(29, 29, 29)
    $c.Btn = [System.Drawing.Color]::FromArgb(55, 55, 55)
    $c.BtnBorder = [System.Drawing.Color]::FromArgb(78, 78, 78)
    $c.Primary = [System.Drawing.Color]::FromArgb(0, 103, 140)
    $c.PrimaryBorder = [System.Drawing.Color]::FromArgb(0, 130, 175)
    $c.Ok = [System.Drawing.Color]::FromArgb(108, 203, 95)
    $c.Bad = [System.Drawing.Color]::FromArgb(255, 120, 110)
    $c.Menu = [System.Drawing.Color]::FromArgb(44, 44, 44)
    $c.Steam = [System.Drawing.Color]::FromArgb(110, 170, 240)
    $c.Epic = [System.Drawing.Color]::FromArgb(214, 178, 90)
    $c.Riot = [System.Drawing.Color]::FromArgb(226, 96, 96)
    $c.PSP = [System.Drawing.Color]::FromArgb(90, 190, 200)
    $c.Manual = [System.Drawing.Color]::FromArgb(196, 130, 220)
    $script:T.C = $c
}

function Get-TraySourceBrushColor([string]$Source) {
    $c = $script:T.C
    switch ($Source) {
        'Steam' { return $c.Steam }
        'Epic' { return $c.Epic }
        'Riot' { return $c.Riot }
        'PSP' { return $c.PSP }
        'Manual' { return $c.Manual }
        default { return $c.Dim }
    }
}

function New-TrayButton([string]$Text, [int]$X, [int]$Y, [int]$W, [bool]$Primary) {
    $c = $script:T.C
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.Location = New-Object System.Drawing.Point($X, $Y)
    $b.Size = New-Object System.Drawing.Size($W, 32)
    $b.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $b.UseVisualStyleBackColor = $false
    $b.ForeColor = $c.Text
    if ($Primary) {
        $b.BackColor = $c.Primary
        $b.FlatAppearance.BorderColor = $c.PrimaryBorder
    } else {
        $b.BackColor = $c.Btn
        $b.FlatAppearance.BorderColor = $c.BtnBorder
    }
    return $b
}

function New-TrayLabel([string]$Text, [int]$X, [int]$Y, [int]$W, [int]$H) {
    $c = $script:T.C
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $Text
    $l.Location = New-Object System.Drawing.Point($X, $Y)
    $l.Size = New-Object System.Drawing.Size($W, $H)
    $l.ForeColor = $c.Text
    $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}

function Set-TrayStatus([string]$Text, [int]$Seconds) {
    $t = $script:T
    if ($null -eq $t.Hint) { return }
    if ([string]::IsNullOrEmpty($Text)) {
        $t.Hint.Text = 'Enter başlat   Del sil   Esc kapat'
        $t.Hint.ForeColor = $t.C.Dim
        $t.StatusUntil = $null
        return
    }
    $t.Hint.Text = $Text
    $t.Hint.ForeColor = $t.C.Text
    $t.StatusUntil = (Get-Date).AddSeconds($Seconds)
}

function Show-TrayBalloon([string]$Title, [string]$Text, [bool]$IsError) {
    $t = $script:T
    if ($null -eq $t.Notify) { return }
    try {
        $icon = [System.Windows.Forms.ToolTipIcon]::Info
        if ($IsError) { $icon = [System.Windows.Forms.ToolTipIcon]::Warning }
        $t.Notify.ShowBalloonTip(4000, $Title, $Text, $icon)
    } catch { Write-TrayLog ("Balon gösterilemedi: " + $_.Exception.Message) }
}

# --- Tepsi: liste penceresi ----------------------------------------------------

function Update-TrayMarker {
    $g = $script:T.Grid
    if ($null -eq $g) { return }
    foreach ($row in $g.Rows) {
        $want = ''
        if ($row.Selected) { $want = [string][char]0x25B6 }
        if ([string]$row.Cells[0].Value -ne $want) { $row.Cells[0].Value = $want }
    }
}

function Update-TrayRunning {
    $t = $script:T
    $g = $t.Grid
    if ($null -eq $g -or $null -eq $t.Running) { return }
    foreach ($row in $g.Rows) {
        $game = $row.Tag
        if ($null -eq $game) { continue }
        $want = ''
        $k = [string]$game.Key
        if ($t.Running.ContainsKey($k) -and $t.Running[$k]) { $want = '● açık' }
        if ([string]$row.Cells[5].Value -ne $want) { $row.Cells[5].Value = $want }
    }
}

# Listeyi (süzgece göre) yeniden doldurur. -Keep: önceki seçimi (anahtar) korur.
function Update-TrayGrid([switch]$Keep) {
    $t = $script:T
    $g = $t.Grid
    if ($null -eq $g) { return }
    $q = ([string]$t.Search.Text).Trim()
    $selKey = $null
    if ($Keep -and $null -ne $g.CurrentRow -and $null -ne $g.CurrentRow.Tag) {
        $selKey = [string]$g.CurrentRow.Tag.Key
    }
    # Sayı yazıldıysa tam listedeki o numaralı oyun en üstte ve seçili gelir (Get-TrayFilteredGames).
    $items = @(Get-TrayFilteredGames $t.Games $q)
    $t.Building = $true
    try {
        $g.SuspendLayout()
        $g.Rows.Clear()
        $pick = -1
        foreach ($it in $items) {
            $game = $it.Game
            $status = ''
            if ($null -ne $t.Running -and $t.Running.ContainsKey([string]$game.Key) -and $t.Running[[string]$game.Key]) { $status = '● açık' }
            $time = [string](Get-NoteProperty $game 'PlayLabel' '')
            $idx = $g.Rows.Add([object[]]@('', [string]$it.Number, [string]$game.Name, [string]$game.Source, $time, $status))
            $row = $g.Rows[$idx]
            $row.Tag = $game
            $row.Cells[3].Style.ForeColor = (Get-TraySourceBrushColor ([string]$game.Source))
            $row.Cells[5].Style.ForeColor = $t.C.Ok
            if ($selKey -and ([string]$game.Key -eq $selKey)) { $pick = $idx }
        }
        if ($g.Rows.Count -gt 0) {
            if ($pick -lt 0) { $pick = 0 }
            $g.CurrentCell = $g.Rows[$pick].Cells[2]
            $g.Rows[$pick].Selected = $true
        }
    } finally {
        $t.Building = $false
        $g.ResumeLayout()
    }
    Update-TrayMarker
}

function Move-TraySelection([int]$Delta) {
    $g = $script:T.Grid
    if ($null -eq $g -or $g.Rows.Count -eq 0) { return }
    $cur = 0
    if ($null -ne $g.CurrentRow) { $cur = $g.CurrentRow.Index }
    $new = [Math]::Max(0, [Math]::Min($g.Rows.Count - 1, $cur + $Delta))
    $g.CurrentCell = $g.Rows[$new].Cells[2]
    $g.Rows[$new].Selected = $true
}

function Show-TrayList {
    $t = $script:T
    $f = $t.Form
    if ($null -eq $f) { return }
    $t.Search.Text = ''
    Update-TrayGrid -Keep
    if (-not $f.Visible) { $f.Show() }
    if ($f.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) {
        $f.WindowState = [System.Windows.Forms.FormWindowState]::Normal
    }
    # Başka pencerenin arkasında kalmasın: kısa süre TopMost.
    $f.TopMost = $true
    $f.TopMost = $false
    $f.Activate()
    $t.Search.Focus() | Out-Null
    if ($null -eq $t.LoadedAt -or ((Get-Date) - $t.LoadedAt).TotalMinutes -gt 5) { Start-TrayReload }
    $t.LastRunning = [datetime]::MinValue
}

function Hide-TrayList {
    $f = $script:T.Form
    if ($null -ne $f) { $f.Hide() }
}

# -Force: sürüyor olsa bile yeni yükleme başlat (silme/ekleme sonrası). Eski yüklemelerin sonucu atılır (LoadGen).
function Start-TrayReload([switch]$Force) {
    $t = $script:T
    if ($t.Loading -and -not $Force) { return }
    $t.Loading = $true
    $t.LoadGen = 1 + [int]$t.LoadGen
    if (@($t.Games).Count -eq 0) { Set-TrayStatus 'Oyunlar yükleniyor…' 60 }
    $script:TrayJobs += (Start-TrayJob $t.Pool 'load' $t.LoadGen $script:SelfPath)
}

function Start-TrayLaunch($Game) {
    $t = $script:T
    $key = [string]$Game.Key
    foreach ($j in @($script:TrayJobs)) {
        if ($j.Work -eq 'launch' -and [string]$j.Arg.Key -eq $key) { return }
    }
    $script:TrayJobs += (Start-TrayJob $t.Pool 'launch' $Game $script:SelfPath)
}

function Invoke-TrayLaunchSelected {
    $g = $script:T.Grid
    if ($null -eq $g -or $null -eq $g.CurrentRow -or $null -eq $g.CurrentRow.Tag) { return }
    $game = $g.CurrentRow.Tag
    Start-TrayLaunch $game
    Hide-TrayList
}

# Biten işleri UI iş parçacığında toplar (EndInvoke hızlıdır).
function Complete-TrayJob($Res) {
    $t = $script:T
    $job = $Res.Job
    switch ($job.Work) {
        'load' {
            # Daha yeni bir yükleme başlatıldıysa bu sonuç eskidir (ör. silinen oyunu geri getirirdi): at.
            if ([int]$job.Arg -ne [int]$t.LoadGen) { return }
            $t.Loading = $false
            if ($Res.Error) {
                Write-TrayLog ("Liste yüklenemedi: " + $Res.Error)
                Set-TrayStatus '' 0
                Show-TrayBalloon 'gaming' ("Oyun listesi yüklenemedi: " + $Res.Error) $true
            } else {
                $t.Games = @($Res.Output)
                $t.LoadedAt = Get-Date
                Set-TrayStatus '' 0
                Update-TrayGrid -Keep
                if (-not $t.PrewarmDone) {
                    $t.PrewarmDone = $true
                    # v5 kuralı: Riot oyunu kuruluysa ve istemci açık değilse gizli ön ısıtma.
                    try { [void](Invoke-RiotPrewarm $t.Games) } catch { Write-TrayLog ("Riot ön ısıtma: " + $_.Exception.Message) }
                }
            }
        }
        'running' {
            $t.RunningBusy = $false
            if (-not $Res.Error) {
                foreach ($o in $Res.Output) {
                    if ($o -is [hashtable]) { $t.Running = $o; Update-TrayRunning; break }
                }
            }
        }
        'launch' {
            if ($Res.Error) {
                $nm = [string](Get-NoteProperty $job.Arg 'Name' '')
                Write-TrayLog ("Başlatılamadı ({0}): {1}" -f $nm, $Res.Error)
                Show-TrayBalloon 'gaming' ("Başlatılamadı: {0}`n{1}" -f $nm, $Res.Error) $true
            }
        }
    }
}

function Complete-TrayJobs {
    $pending = @()
    foreach ($j in @($script:TrayJobs)) {
        if (-not $j.Async.IsCompleted) {
            # Yavaş başlayan oyunlar (ör. Riot soğuk açılış) için tek sefer bilgi.
            if ($j.Work -eq 'launch' -and -not $j.Notified -and ((Get-Date) - $j.Started).TotalSeconds -gt 2.5) {
                $j.Notified = $true
                Show-TrayBalloon 'gaming' ("{0} başlatılıyor…" -f [string](Get-NoteProperty $j.Arg 'Name' '')) $false
            }
            $pending += $j
            continue
        }
        $res = Receive-TrayJob $j
        try { Complete-TrayJob $res } catch { Write-TrayLog ("İş tamamlama hatası: " + $_.Exception.Message) }
    }
    $script:TrayJobs = $pending
}

function Invoke-TrayTick {
    $t = $script:T
    if ($t.Exiting) { return }
    try {
        if ($t.ExitEvt.WaitOne(0)) { Exit-Tray; return }
        if ($t.ShowEvt.WaitOne(0)) { Show-TrayList }
        Complete-TrayJobs
        if ($null -ne $t.StatusUntil -and (Get-Date) -gt $t.StatusUntil) { Set-TrayStatus '' 0 }
        if ($t.Form.Visible -and -not $t.RunningBusy -and @($t.Games).Count -gt 0 -and
            ((Get-Date) - $t.LastRunning).TotalSeconds -gt 3) {
            $t.RunningBusy = $true
            $t.LastRunning = Get-Date
            $script:TrayJobs += (Start-TrayJob $t.Pool 'running' @($t.Games) $script:SelfPath)
        }
    } catch {
        Write-TrayLog ("Zamanlayıcı hatası: " + $_.Exception.Message)
    }
}

function New-TrayListForm {
    $c = $script:T.C
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'gaming'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $f.ClientSize = New-Object System.Drawing.Size(720, 560)
    $f.MinimumSize = New-Object System.Drawing.Size(520, 360)
    $f.BackColor = $c.Bg
    $f.ForeColor = $c.Text
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    if ($script:T.Icon) { $f.Icon = $script:T.Icon }

    $txt = New-Object System.Windows.Forms.TextBox
    $txt.Location = New-Object System.Drawing.Point(16, 14)
    $txt.Size = New-Object System.Drawing.Size(688, 30)
    $txt.Anchor = [System.Windows.Forms.AnchorStyles]'Top, Left, Right'
    $txt.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $txt.BackColor = $c.Field
    $txt.ForeColor = $c.Text
    $txt.Font = New-Object System.Drawing.Font('Segoe UI', 11)

    $g = New-Object System.Windows.Forms.DataGridView
    $g.Location = New-Object System.Drawing.Point(16, 58)
    $g.Size = New-Object System.Drawing.Size(688, 436)
    $g.Anchor = [System.Windows.Forms.AnchorStyles]'Top, Bottom, Left, Right'
    $g.BackgroundColor = $c.Bg
    $g.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $g.GridColor = $c.Line
    $g.CellBorderStyle = [System.Windows.Forms.DataGridViewCellBorderStyle]::SingleHorizontal
    $g.RowHeadersVisible = $false
    $g.EnableHeadersVisualStyles = $false
    $g.ColumnHeadersHeightSizeMode = [System.Windows.Forms.DataGridViewColumnHeadersHeightSizeMode]::DisableResizing
    $g.ColumnHeadersHeight = 30
    $g.ColumnHeadersBorderStyle = [System.Windows.Forms.DataGridViewHeaderBorderStyle]::None
    $g.ColumnHeadersDefaultCellStyle.BackColor = $c.Panel
    $g.ColumnHeadersDefaultCellStyle.ForeColor = $c.Dim
    $g.ColumnHeadersDefaultCellStyle.SelectionBackColor = $c.Panel
    $g.ColumnHeadersDefaultCellStyle.SelectionForeColor = $c.Dim
    $g.DefaultCellStyle.BackColor = $c.Bg
    $g.DefaultCellStyle.ForeColor = $c.Text
    $g.DefaultCellStyle.SelectionBackColor = $c.Sel
    $g.DefaultCellStyle.SelectionForeColor = $c.Text
    $g.RowTemplate.Height = 30
    $g.AllowUserToAddRows = $false
    $g.AllowUserToDeleteRows = $false
    $g.AllowUserToResizeRows = $false
    $g.AllowUserToResizeColumns = $false
    $g.ReadOnly = $true
    $g.MultiSelect = $false
    $g.SelectionMode = [System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect
    $g.TabStop = $false
    try {
        $bf = [System.Reflection.BindingFlags]'Instance, NonPublic'
        [System.Windows.Forms.DataGridView].GetProperty('DoubleBuffered', $bf).SetValue($g, $true, $null)
    } catch { }

    $cols = @(
        @{ H = ''; W = 28; Fill = $false },
        @{ H = '#'; W = 44; Fill = $false },
        @{ H = 'Oyun'; W = 0; Fill = $true },
        @{ H = 'Kaynak'; W = 84; Fill = $false },
        @{ H = 'Süre'; W = 96; Fill = $false },
        @{ H = ''; W = 90; Fill = $false }
    )
    foreach ($def in $cols) {
        $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
        $col.HeaderText = $def.H
        $col.SortMode = [System.Windows.Forms.DataGridViewColumnSortMode]::NotSortable
        if ($def.Fill) {
            $col.AutoSizeMode = [System.Windows.Forms.DataGridViewAutoSizeColumnMode]::Fill
            $col.MinimumWidth = 120
        } else {
            $col.AutoSizeMode = [System.Windows.Forms.DataGridViewAutoSizeColumnMode]::None
            $col.Width = $def.W
        }
        [void]$g.Columns.Add($col)
    }
    $g.Columns[0].DefaultCellStyle.ForeColor = $c.SelBar
    $g.Columns[0].DefaultCellStyle.SelectionForeColor = $c.SelBar
    $g.Columns[1].DefaultCellStyle.ForeColor = $c.Dim
    $g.Columns[1].DefaultCellStyle.SelectionForeColor = $c.Dim
    $g.Columns[4].DefaultCellStyle.ForeColor = $c.Dim

    $btnAdd = New-TrayButton 'Ekle' 16 512 88 $false
    $btnRefresh = New-TrayButton 'Yenile' 112 512 88 $false
    $btnDelete = New-TrayButton 'Sil' 208 512 88 $false
    $btnClose = New-TrayButton 'Kapat' 304 512 88 $false
    foreach ($b in @($btnAdd, $btnRefresh, $btnDelete, $btnClose)) { $b.Anchor = [System.Windows.Forms.AnchorStyles]'Bottom, Left' }

    $hint = New-TrayLabel 'Enter başlat   Del sil   Esc kapat' 408 518 296 22
    $hint.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
    $hint.ForeColor = $c.Dim
    $hint.Anchor = [System.Windows.Forms.AnchorStyles]'Bottom, Right'

    # Ekran dışında, görünmez Enter/Esc düğmeleri: DataGridView/TextBox'tan bağımsız çalışır.
    $accept = New-Object System.Windows.Forms.Button
    $accept.Location = New-Object System.Drawing.Point(-300, -300)
    $accept.Size = New-Object System.Drawing.Size(1, 1)
    $accept.TabStop = $false
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Location = New-Object System.Drawing.Point(-300, -300)
    $cancel.Size = New-Object System.Drawing.Size(1, 1)
    $cancel.TabStop = $false

    $f.Controls.Add($txt)
    $f.Controls.Add($g)
    $f.Controls.Add($btnAdd)
    $f.Controls.Add($btnRefresh)
    $f.Controls.Add($btnDelete)
    $f.Controls.Add($btnClose)
    $f.Controls.Add($hint)
    $f.Controls.Add($accept)
    $f.Controls.Add($cancel)
    $f.AcceptButton = $accept
    $f.CancelButton = $cancel

    $t = $script:T
    $t.Search = $txt
    $t.Grid = $g
    $t.Hint = $hint

    $accept.Add_Click({ try { Invoke-TrayLaunchSelected } catch { Write-TrayLog ("Başlat: " + $_.Exception.Message) } })
    $cancel.Add_Click({ try { Hide-TrayList } catch { } })
    $btnClose.Add_Click({ try { Hide-TrayList } catch { } })
    $btnRefresh.Add_Click({ try { Start-TrayReload; Set-TrayStatus 'Liste yenileniyor…' 5 } catch { Write-TrayLog ("Yenile: " + $_.Exception.Message) } })
    $btnAdd.Add_Click({ try { Show-AddGameDialog } catch { Write-TrayLog ("Ekle: " + $_.Exception.Message) } })
    $btnDelete.Add_Click({ try { Invoke-TrayDeleteSelected } catch { Write-TrayLog ("Sil: " + $_.Exception.Message) } })

    # Satıra sağ tık: Başlat / Sil. Hedef satır, fare konumundan (HitTest) belirlenir.
    $rowMenu = New-TrayContextMenu
    $miRowStart = New-Object System.Windows.Forms.ToolStripMenuItem('Başlat')
    $miRowStart.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $miRowDelete = New-Object System.Windows.Forms.ToolStripMenuItem('Sil')
    foreach ($mi in @($miRowStart, $miRowDelete)) {
        $mi.ForeColor = $c.Text
        $mi.BackColor = $c.Menu
        [void]$rowMenu.Items.Add($mi)
    }
    $g.ContextMenuStrip = $rowMenu
    $rowMenu.Add_Opening({
        param($s, $e)
        try {
            $grid = $script:T.Grid
            $pt = $grid.PointToClient([System.Windows.Forms.Cursor]::Position)
            $hit = $grid.HitTest($pt.X, $pt.Y)
            if ($hit.Type -ne [System.Windows.Forms.DataGridViewHitTestType]::Cell -or $hit.RowIndex -lt 0) {
                $script:T.RowMenuGame = $null
                $e.Cancel = $true
                return
            }
            $row = $grid.Rows[$hit.RowIndex]
            $grid.CurrentCell = $row.Cells[2]
            $row.Selected = $true
            $script:T.RowMenuGame = $row.Tag
        } catch {
            $script:T.RowMenuGame = $null
            $e.Cancel = $true
        }
    })
    $miRowStart.Add_Click({
        try {
            $game = $script:T.RowMenuGame
            if ($null -ne $game) { Start-TrayLaunch $game; Hide-TrayList }
        } catch { Write-TrayLog ("Satır/başlat: " + $_.Exception.Message) }
    })
    $miRowDelete.Add_Click({
        try {
            $game = $script:T.RowMenuGame
            if ($null -ne $game) { Invoke-TrayDeleteGame $game }
        } catch { Write-TrayLog ("Satır/sil: " + $_.Exception.Message) }
    })

    $txt.Add_TextChanged({ try { Update-TrayGrid } catch { Write-TrayLog ("Süz: " + $_.Exception.Message) } })
    $txt.Add_KeyDown({
        param($s, $e)
        try {
            $k = $e.KeyCode
            $d = 0
            if ($k -eq [System.Windows.Forms.Keys]::Down) { $d = 1 }
            elseif ($k -eq [System.Windows.Forms.Keys]::Up) { $d = -1 }
            elseif ($k -eq [System.Windows.Forms.Keys]::PageDown) { $d = 10 }
            elseif ($k -eq [System.Windows.Forms.Keys]::PageUp) { $d = -10 }
            elseif ($k -eq [System.Windows.Forms.Keys]::Delete) {
                # Metin kutusunda silinecek karakter yoksa (imleç sonda, seçim yok) Delete = seçili oyunu sil.
                if ($s.SelectionLength -eq 0 -and $s.SelectionStart -ge $s.TextLength) {
                    $e.Handled = $true
                    $e.SuppressKeyPress = $true
                    Invoke-TrayDeleteSelected
                }
            }
            if ($d -ne 0) {
                Move-TraySelection $d
                $e.Handled = $true
                $e.SuppressKeyPress = $true
            }
        } catch { }
    })
    $txt.Add_MouseWheel({
        param($s, $e)
        try { Move-TraySelection ((-1) * [Math]::Sign($e.Delta) * 3) } catch { }
    })
    $txt.Add_HandleCreated({ param($s, $e) Invoke-TrayNativeSafe 'cue' $s.Handle 'Ara…' })

    $g.Add_SelectionChanged({ if (-not $script:T.Building) { try { Update-TrayMarker } catch { } } })
    $g.Add_CellMouseDoubleClick({
        param($s, $e)
        try { if ($e.RowIndex -ge 0) { Invoke-TrayLaunchSelected } } catch { Write-TrayLog ("Çift tık: " + $_.Exception.Message) }
    })
    $g.Add_MouseUp({ try { $script:T.Search.Focus() | Out-Null } catch { } })
    $g.Add_HandleCreated({ param($s, $e) Invoke-TrayNativeSafe 'scroll' $s.Handle '' })

    $f.Add_HandleCreated({ param($s, $e) Invoke-TrayNativeSafe 'title' $s.Handle ''; Set-TrayWindowIdentity $s })
    # X ile kapatma = gizle; tepsi çalışmaya devam eder.
    $f.Add_FormClosing({
        param($s, $e)
        if (-not $script:T.Exiting -and $e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) {
            $e.Cancel = $true
            $s.Hide()
        }
    })
    $f.Add_Shown({ try { $script:T.Search.Focus() | Out-Null } catch { } })
    return $f
}


# --- Tepsi: "Oyun ekle" penceresi ----------------------------------------------

function Update-AddDialogState {
    $t = $script:T
    $c = $t.C
    $st = Test-AddPathStatus $t.AddPath.Text
    $t.AddStatus.Text = $st.Message
    if ($st.Ok) { $t.AddStatus.ForeColor = $c.Ok } else { $t.AddStatus.ForeColor = $c.Bad }
    $t.AddBtn.Enabled = [bool]$st.Ok
    $t.AddErr.Text = ''
    if (-not $t.AddNameEdited) {
        $t.AddSuppress = $true
        try {
            if ($st.Ok) { $t.AddName.Text = (Get-DefaultGameNameFromPath $st.Path) } else { $t.AddName.Text = '' }
        } finally { $t.AddSuppress = $false }
    }
}

function Show-AddFilePicker {
    $t = $script:T
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    try {
        $ofd.Title = 'Oyun dosyası seç'
        $ofd.Filter = 'Oyun dosyaları (*.exe; *.lnk; *.iso; *.cso; *.chd)|*.exe;*.lnk;*.iso;*.cso;*.chd|Tüm dosyalar (*.*)|*.*'
        $ofd.FilterIndex = 1
        $ofd.CheckFileExists = $true
        $ofd.Multiselect = $false
        # .lnk seçilirse kısayolun kendisi dönsün (hedefi değil): --add .lnk'i zaten destekler.
        $ofd.DereferenceLinks = $false
        try {
            $cur = Resolve-UserPath $t.AddPath.Text
            if ($cur) {
                $d = [System.IO.Path]::GetDirectoryName($cur)
                if ($d -and [System.IO.Directory]::Exists($d)) { $ofd.InitialDirectory = $d }
            }
        } catch { }
        if ($ofd.ShowDialog($t.AddForm) -eq [System.Windows.Forms.DialogResult]::OK) {
            $t.AddPath.Text = $ofd.FileName
        }
    } finally { $ofd.Dispose() }
}

function Show-AddGameDialog {
    $t = $script:T
    if ($t.AddOpen) {
        try { if ($t.AddForm) { $t.AddForm.Activate() } } catch { }
        return
    }
    $t.AddOpen = $true
    $t.AddResult = $null
    $t.AddNameEdited = $false
    $t.AddSuppress = $false
    $c = $t.C

    $dlg = New-Object System.Windows.Forms.Form
    try {
        $dlg.Text = 'Oyun ekle'
        $dlg.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $dlg.MaximizeBox = $false
        $dlg.MinimizeBox = $false
        $dlg.ShowInTaskbar = $true
        $dlg.TopMost = $true
        $dlg.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $dlg.ClientSize = New-Object System.Drawing.Size(520, 262)
        $dlg.BackColor = $c.Bg
        $dlg.ForeColor = $c.Text
        $dlg.Font = New-Object System.Drawing.Font('Segoe UI', 10)
        if ($t.Icon) { $dlg.Icon = $t.Icon }

        $lblPath = New-TrayLabel 'Dosya yolu' 16 16 488 22
        $txtPath = New-Object System.Windows.Forms.TextBox
        $txtPath.Location = New-Object System.Drawing.Point(16, 40)
        $txtPath.Size = New-Object System.Drawing.Size(388, 28)
        $txtPath.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $txtPath.BackColor = $c.Field
        $txtPath.ForeColor = $c.Text
        $btnBrowse = New-TrayButton 'Gözat…' 412 37 92 $false
        $lblStatus = New-TrayLabel '' 16 74 488 22
        $lblName = New-TrayLabel 'Oyun adı (isteğe bağlı)' 16 106 488 22
        $txtName = New-Object System.Windows.Forms.TextBox
        $txtName.Location = New-Object System.Drawing.Point(16, 130)
        $txtName.Size = New-Object System.Drawing.Size(488, 28)
        $txtName.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $txtName.BackColor = $c.Field
        $txtName.ForeColor = $c.Text
        $lblErr = New-TrayLabel '' 16 166 488 40
        $lblErr.ForeColor = $c.Bad
        $btnAdd = New-TrayButton 'Ekle' 316 214 88 $true
        $btnAdd.Enabled = $false
        $btnCancel = New-TrayButton 'İptal' 416 214 88 $false
        $btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

        foreach ($ctl in @($lblPath, $txtPath, $btnBrowse, $lblStatus, $lblName, $txtName, $lblErr, $btnAdd, $btnCancel)) {
            $dlg.Controls.Add($ctl)
        }
        $dlg.AcceptButton = $btnAdd
        $dlg.CancelButton = $btnCancel

        $t.AddForm = $dlg
        $t.AddPath = $txtPath
        $t.AddName = $txtName
        $t.AddStatus = $lblStatus
        $t.AddErr = $lblErr
        $t.AddBtn = $btnAdd

        $txtPath.Add_TextChanged({ try { Update-AddDialogState } catch { Write-TrayLog ("Ekle/yol: " + $_.Exception.Message) } })
        $txtName.Add_TextChanged({
            if (-not $script:T.AddSuppress) { $script:T.AddNameEdited = ($script:T.AddName.Text.Trim().Length -gt 0) }
        })
        $txtName.Add_HandleCreated({ param($s, $e) Invoke-TrayNativeSafe 'cue' $s.Handle 'Boş bırakılırsa dosya adından alınır' })
        $btnBrowse.Add_Click({ try { Show-AddFilePicker } catch { Write-TrayLog ("Gözat: " + $_.Exception.Message) } })
        $btnAdd.Add_Click({
            try {
                $tt = $script:T
                $r = Add-GameFromPath $tt.AddPath.Text $tt.AddName.Text
                if ($r.Ok) {
                    $tt.AddResult = $r
                    $tt.AddForm.DialogResult = [System.Windows.Forms.DialogResult]::OK
                } else {
                    $tt.AddErr.Text = $r.Message
                }
            } catch {
                Write-TrayLog ("Ekle: " + $_.Exception.Message)
                $script:T.AddErr.Text = $_.Exception.Message
            }
        })
        $dlg.Add_HandleCreated({ param($s, $e) Invoke-TrayNativeSafe 'title' $s.Handle ''; Set-TrayWindowIdentity $s })
        $dlg.Add_Shown({ try { $script:T.AddPath.Focus() | Out-Null } catch { } })

        [void]$dlg.ShowDialog()
    } finally {
        $t.AddOpen = $false
        $t.AddForm = $null
        try { $dlg.Dispose() } catch { }
    }
    $r = $t.AddResult
    if ($null -ne $r) {
        Show-TrayBalloon 'gaming' ("Eklendi: {0}" -f $r.Name) $false
        # Yeni oyun listeye gelsin.
        Start-TrayReload -Force
    }
}

# --- Tepsi: listeden silme (v6.1) ------------------------------------------------

# Onay sonrası: elle eklenen -> config'den sil, otomatik bulunan -> gizli listeye al. Dosyalara dokunmaz.
function Invoke-TrayDeleteGame($Game) {
    $t = $script:T
    if ($null -eq $Game) { return }
    $name = [string]$Game.Name
    $msg = ("{0} listeden silinsin mi?" -f $name)
    if ([string]$Game.Source -eq 'Manual') {
        $msg += "`n`nYalnızca gaming listesinden kalkar; oyun dosyaları silinmez."
    } else {
        $msg += "`n`nOyun listeden gizlenir (tepsi menüsündeki 'Gizlenenleri göster…' ile geri getirilebilir). Oyun dosyaları silinmez."
    }
    $ans = [System.Windows.Forms.MessageBox]::Show(
        $t.Form, $msg, 'gaming',
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $r = Remove-GameFromList $Game
    if (-not $r.Ok) {
        Set-TrayStatus $r.Message 6
        return
    }
    # Hemen listeden düşür; arka planda tazele (eski bir yükleme sonucu geri getirmesin diye -Force).
    $key = [string]$Game.Key
    $t.Games = @($t.Games | Where-Object { [string]$_.Key -ne $key })
    Update-TrayGrid -Keep
    Set-TrayStatus $r.Message 6
    Start-TrayReload -Force
}

function Invoke-TrayDeleteSelected {
    $g = $script:T.Grid
    if ($null -eq $g -or $null -eq $g.CurrentRow -or $null -eq $g.CurrentRow.Tag) { return }
    Invoke-TrayDeleteGame $g.CurrentRow.Tag
}

# --- Tepsi: gizlenenleri göster / geri getir (v6.1) -------------------------------

function Update-HiddenDialogList {
    $t = $script:T
    $t.HidItems = @(Get-HiddenList)
    $lb = $t.HidList
    $lb.BeginUpdate()
    try {
        $lb.Items.Clear()
        foreach ($e in $t.HidItems) {
            [void]$lb.Items.Add(("{0}   [{1}]" -f $e.name, $e.source))
        }
    } finally { $lb.EndUpdate() }
    if ($t.HidItems.Count -eq 0) { $t.HidInfo.Text = 'Gizlenmiş oyun yok.' } else { $t.HidInfo.Text = 'Geri getirmek istediğiniz oyunları seçin.' }
    $t.HidRestore.Enabled = ($t.HidItems.Count -gt 0)
}

function Show-HiddenGamesDialog {
    $t = $script:T
    if ($t.HidOpen) {
        try { if ($t.HidForm) { $t.HidForm.Activate() } } catch { }
        return
    }
    $t.HidOpen = $true
    $c = $t.C
    $dlg = New-Object System.Windows.Forms.Form
    try {
        $dlg.Text = 'Gizlenen oyunlar'
        $dlg.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $dlg.MaximizeBox = $false
        $dlg.MinimizeBox = $false
        $dlg.ShowInTaskbar = $true
        $dlg.TopMost = $true
        $dlg.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $dlg.ClientSize = New-Object System.Drawing.Size(520, 380)
        $dlg.BackColor = $c.Bg
        $dlg.ForeColor = $c.Text
        $dlg.Font = New-Object System.Drawing.Font('Segoe UI', 10)
        if ($t.Icon) { $dlg.Icon = $t.Icon }

        $info = New-TrayLabel '' 16 14 488 22
        $lb = New-Object System.Windows.Forms.ListBox
        $lb.Location = New-Object System.Drawing.Point(16, 42)
        $lb.Size = New-Object System.Drawing.Size(488, 270)
        $lb.SelectionMode = [System.Windows.Forms.SelectionMode]::MultiExtended
        $lb.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $lb.BackColor = $c.Field
        $lb.ForeColor = $c.Text
        $btnRestore = New-TrayButton 'Geri getir' 296 330 108 $true
        $btnClose = New-TrayButton 'Kapat' 416 330 88 $false
        $btnClose.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        foreach ($ctl in @($info, $lb, $btnRestore, $btnClose)) { $dlg.Controls.Add($ctl) }
        $dlg.CancelButton = $btnClose

        $t.HidForm = $dlg
        $t.HidList = $lb
        $t.HidInfo = $info
        $t.HidRestore = $btnRestore

        $btnRestore.Add_Click({
            try {
                $tt = $script:T
                $keys = @()
                foreach ($i in $tt.HidList.SelectedIndices) { $keys += [string]$tt.HidItems[$i].key }
                if ($keys.Count -eq 0) { $tt.HidInfo.Text = 'Önce listeden bir oyun seçin.'; return }
                $n = Remove-HiddenKeys $keys
                Update-HiddenDialogList
                $tt.HidChanged = $true
                $tt.HidInfo.Text = ("{0} oyun geri getirildi." -f $n)
            } catch { Write-TrayLog ("Geri getir: " + $_.Exception.Message) }
        })
        $dlg.Add_HandleCreated({ param($s, $e) Invoke-TrayNativeSafe 'title' $s.Handle ''; Set-TrayWindowIdentity $s })
        $t.HidChanged = $false
        Update-HiddenDialogList
        [void]$dlg.ShowDialog()
    } finally {
        $t.HidOpen = $false
        $t.HidForm = $null
        try { $dlg.Dispose() } catch { }
    }
    if ($t.HidChanged) {
        $t.HidChanged = $false
        Show-TrayBalloon 'gaming' 'Gizlenen oyunlar geri getirildi.' $false
        Start-TrayReload -Force
    }
}

# --- Tepsi: çıkış, temizlik, ana döngü -------------------------------------------

function Exit-Tray {
    $t = $script:T
    if ($t.Exiting) { return }
    $t.Exiting = $true
    try { if ($t.AddForm) { $t.AddForm.DialogResult = [System.Windows.Forms.DialogResult]::Cancel } } catch { }
    try { if ($t.Ctx) { $t.Ctx.ExitThread() } } catch { Write-TrayLog ("ExitThread: " + $_.Exception.Message) }
}

# NotifyIcon dahil tüm kaynakları bırakır (hayalet simge kalmasın).
function Close-TrayResources {
    $t = $script:T
    try { if ($t.Timer) { $t.Timer.Stop(); $t.Timer.Dispose() } } catch { }
    try { if ($t.Notify) { $t.Notify.Visible = $false; $t.Notify.Dispose() } } catch { }
    try { if ($t.Menu) { $t.Menu.Dispose() } } catch { }
    try { if ($t.Form) { $t.Form.Dispose() } } catch { }
    try { if ($t.Icon) { $t.Icon.Dispose() } } catch { }
    try { if ($t.TrayIcon) { $t.TrayIcon.Dispose() } } catch { }
    try { if ($t.IconSmall) { $t.IconSmall.Dispose() } } catch { }
    try { if ($t.IconBig) { $t.IconBig.Dispose() } } catch { }
    try {
        foreach ($j in @($script:TrayJobs)) { try { $j.Ps.Stop() } catch { } }
        if ($t.Pool) { [void]$t.Pool.CloseAsync() }
    } catch { }
}

function New-TrayContextMenu {
    $c = $script:T.C
    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $menu.BackColor = $c.Menu
    $menu.ForeColor = $c.Text
    $menu.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    if ($script:T.Native) {
        try {
            $renderer = New-Object System.Windows.Forms.ToolStripProfessionalRenderer((New-Object GamingTrayDarkColors))
            $renderer.RoundedEdges = $false
            $menu.Renderer = $renderer
        } catch { Write-TrayLog ("Menü teması: " + $_.Exception.Message) }
    }
    return $menu
}

function New-TrayMenu {
    $c = $script:T.C
    $menu = New-TrayContextMenu

    $miOpen = New-Object System.Windows.Forms.ToolStripMenuItem('Oyun listesini aç')
    $miOpen.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $miAdd = New-Object System.Windows.Forms.ToolStripMenuItem('Ekle…')
    $miHidden = New-Object System.Windows.Forms.ToolStripMenuItem('Gizlenenleri göster…')
    $miAuto = New-Object System.Windows.Forms.ToolStripMenuItem('Windows ile başlat')
    $miExit = New-Object System.Windows.Forms.ToolStripMenuItem('Çıkış')
    $sep1 = New-Object System.Windows.Forms.ToolStripSeparator
    $sep2 = New-Object System.Windows.Forms.ToolStripSeparator

    foreach ($item in @($miOpen, $miAdd, $miHidden, $sep1, $miAuto, $sep2, $miExit)) {
        $item.ForeColor = $c.Text
        $item.BackColor = $c.Menu
        [void]$menu.Items.Add($item)
    }
    $script:T.MiAuto = $miAuto

    $miOpen.Add_Click({ try { Show-TrayList } catch { Write-TrayLog ("Menü/aç: " + $_.Exception.Message) } })
    $miAdd.Add_Click({ try { Show-AddGameDialog } catch { Write-TrayLog ("Menü/ekle: " + $_.Exception.Message) } })
    $miHidden.Add_Click({ try { Show-HiddenGamesDialog } catch { Write-TrayLog ("Menü/gizlenenler: " + $_.Exception.Message) } })
    $miAuto.Add_Click({
        try {
            $dir = $script:SelfDir
            if (Test-TrayAutoStart) {
                Disable-TrayAutoStart
                Show-TrayBalloon 'gaming' 'Windows ile başlatma kapatıldı.' $false
            } else {
                Enable-TrayAutoStart $dir
                Show-TrayBalloon 'gaming' 'Windows ile başlatma açıldı.' $false
            }
        } catch {
            Write-TrayLog ("Menü/otomatik başlat: " + $_.Exception.Message)
            Show-TrayBalloon 'gaming' ("Ayar değiştirilemedi: " + $_.Exception.Message) $true
        }
        $script:T.MiAuto.Checked = (Test-TrayAutoStart)
    })
    $miExit.Add_Click({ try { Exit-Tray } catch { Write-TrayLog ("Menü/çıkış: " + $_.Exception.Message) } })
    # Menü her açıldığında onay işaretini gerçek duruma eşitle.
    $menu.Add_Opening({ try { $script:T.MiAuto.Checked = (Test-TrayAutoStart) } catch { } })
    return $menu
}

function Invoke-Tray {
    if (-not ($env:OS -match 'Windows')) {
        throw "Tepsi modu yalnızca Windows'ta çalışır."
    }

    # WinForms / OpenFileDialog tek iş parçacıklı daire (STA) ister. .vbs zaten -STA verir;
    # elle çalıştırılmışsa kendimizi -STA ile gizli yeniden başlat.
    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
        if ($env:GAMING_TRAY_STA -eq '1') {
            Write-TrayLog 'STA daire kurulamadı; tepsi başlatılamıyor.'
            throw 'Tepsi modu STA gerektirir (powershell.exe -STA).'
        }
        $env:GAMING_TRAY_STA = '1'
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', ('"{0}"' -f $script:SelfPath), '--tray')
        Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -WindowStyle Hidden | Out-Null
        return
    }
    Remove-Item Env:\GAMING_TRAY_STA -ErrorAction SilentlyContinue

    $autoReset = [System.Threading.EventResetMode]::AutoReset
    $showEvt = New-Object System.Threading.EventWaitHandle($false, $autoReset, $script:TrayShowEventName)
    $created = $false
    $mutex = New-Object System.Threading.Mutex($true, $script:TrayMutexName, [ref]$created)
    if (-not $created) {
        # Zaten çalışan bir tepsi var: listeyi öne getirmesini söyle ve çık.
        [void]$showEvt.Set()
        $showEvt.Dispose()
        $mutex.Dispose()
        return
    }
    $exitEvt = New-Object System.Threading.EventWaitHandle($false, $autoReset, $script:TrayExitEventName)

    $script:T = @{
        ShowEvt = $showEvt; ExitEvt = $exitEvt; Exiting = $false; Building = $false
        Games = @(); Running = $null; Loading = $false; RunningBusy = $false
        LoadedAt = $null; LastRunning = [datetime]::MinValue; PrewarmDone = $false
        StatusUntil = $null; Native = $false; AddOpen = $false; LoadGen = 0; HidOpen = $false
    }
    $script:TrayJobs = @()

    try {
        # Görev çubuğu kimliği: HİÇBİR pencere oluşturulmadan önce (AppUserModelID).
        Initialize-TrayShell
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch { }
        try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch { }
        [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
        [System.Windows.Forms.Application]::add_ThreadException({
            param($s, $e)
            Write-TrayLog ("UI hatası: " + $e.Exception.Message)
        })

        Initialize-TrayColors
        Initialize-TrayNative

        # Simge: 16px'lik tepsi simgesi ve pencere simgesi aynı .ico dosyasından.
        $iconPath = Get-TrayIconPath
        $script:T.Icon = $null
        $script:T.TrayIcon = $null
        $script:T.IconSmall = $null
        $script:T.IconBig = $null
        if ($iconPath) {
            try {
                $script:T.Icon = New-Object System.Drawing.Icon($iconPath)
                # Sistemin istediği boyut (16/20/24...): Windows doğru girişi seçer, küçültme yapmaz.
                $script:T.TrayIcon = New-Object System.Drawing.Icon($iconPath, [System.Windows.Forms.SystemInformation]::SmallIconSize)
                $script:T.IconSmall = New-Object System.Drawing.Icon($iconPath, [System.Windows.Forms.SystemInformation]::SmallIconSize)
                $script:T.IconBig = New-Object System.Drawing.Icon($iconPath, [System.Windows.Forms.SystemInformation]::IconSize)
            } catch { Write-TrayLog ("Simge yüklenemedi: " + $_.Exception.Message) }
        }
        if ($null -eq $script:T.TrayIcon) { $script:T.TrayIcon = [System.Drawing.SystemIcons]::Application }

        $script:T.Pool = New-TrayPool
        $script:T.Form = New-TrayListForm
        $script:T.Menu = New-TrayMenu

        $ni = New-Object System.Windows.Forms.NotifyIcon
        $ni.Icon = $script:T.TrayIcon
        $ni.Text = 'Gaming'
        $ni.ContextMenuStrip = $script:T.Menu
        $ni.Add_MouseClick({
            param($s, $e)
            try {
                if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Show-TrayList }
            } catch { Write-TrayLog ("Tepsi tıklaması: " + $_.Exception.Message) }
        })
        $ni.Visible = $true
        $script:T.Notify = $ni

        $timer = New-Object System.Windows.Forms.Timer
        $timer.Interval = 250
        $timer.Add_Tick({ Invoke-TrayTick })
        $script:T.Timer = $timer

        $script:T.Ctx = New-Object System.Windows.Forms.ApplicationContext
        Start-TrayReload
        $timer.Start()
        Write-TrayLog 'Tepsi başladı.'
        [System.Windows.Forms.Application]::Run($script:T.Ctx)
    } catch {
        Write-TrayLog ("Tepsi hatası: " + $_.Exception.ToString())
        throw
    } finally {
        $script:T.Exiting = $true
        Close-TrayResources
        try { $mutex.ReleaseMutex() } catch { }
        try { $mutex.Dispose() } catch { }
        try { $showEvt.Dispose() } catch { }
        try { $exitEvt.Dispose() } catch { }
        Write-TrayLog 'Tepsi kapandı.'
    }
}

function Invoke-Main {
    Initialize-Console
    Ensure-AppDataDir

    $argv = @()
    if ($ArgsRest) { $argv = @($ArgsRest) }

    # Internal tracker / launcher hider (hidden detached processes). Exit immediately after.
    if ($argv -contains '--internal-hide-launchers') {
        $consumed = @()
        $secRaw = (Get-FlagValues $argv @('--seconds') ([ref]$consumed) | Select-Object -First 1)
        $dir = (Get-FlagValues $argv @('--installdir') ([ref]$consumed) | Select-Object -First 1)
        $procs = @(Get-FlagValues $argv @('--game-process') ([ref]$consumed))
        $only = (Get-FlagValues $argv @('--only') ([ref]$consumed) | Select-Object -First 1)
        if ($null -eq $only) { $only = '' }
        $sec = 60
        if ($secRaw) { [void][int]::TryParse($secRaw, [ref]$sec) }
        try {
            Invoke-InternalHideLaunchers -Seconds $sec -InstallDir $dir -GameProcess $procs -Only $only
        } catch { }
        return
    }
    if ($argv -contains '--internal-track') {
        $consumed = @()
        $key = (Get-FlagValues $argv @('--key') ([ref]$consumed) | Select-Object -First 1)
        $name = (Get-FlagValues $argv @('--name') ([ref]$consumed) | Select-Object -First 1)
        $exe = (Get-FlagValues $argv @('--exe') ([ref]$consumed) | Select-Object -First 1)
        $dir = (Get-FlagValues $argv @('--installdir') ([ref]$consumed) | Select-Object -First 1)
        try {
            Invoke-InternalTrack -Key $key -Name $name -Exe $exe -InstallDir $dir
        } catch { }
        return
    }

    if ($argv -contains '--help' -or $argv -contains '-h' -or $argv -contains '-?' -or $argv -contains '/?') {
        Show-Help
        return
    }

    try {
        if ($argv -contains '--tray') {
            # Tepsi modu: NotifyIcon + oyun listesi penceresi (Windows). Çıkışta işlem kesin kapanır.
            Invoke-Tray
            [Environment]::Exit(0)
        }
        if ($argv -contains '--hidden') {
            Invoke-ShowHidden
            return
        }
        if ($argv -contains '--unhide') {
            Invoke-UnhideGame (Join-CliValueTokens (Get-TokensAfterFlag $argv '--unhide'))
            return
        }
        if ($argv -contains '--add') {
            # v6: tırnaksız, boşluklu yollar (C:\Games\Ghostrunner 2\Ghostrunner2.exe) sonraki --bayrağa kadar birleştirilir.
            $addPath = Get-AddPathFromTokens (Get-TokensAfterFlag $argv '--add')
            $addName = Join-CliValueTokens (Get-TokensAfterFlag $argv '--name')
            Invoke-AddGame -Path $addPath -Name $addName
            return
        }
        if ($argv -contains '--remove') {
            $consumed = @()
            $tokens = Get-FlagValues $argv @('--remove') ([ref]$consumed)
            $token = $tokens | Select-Object -First 1
            if ([string]::IsNullOrWhiteSpace($token)) {
                throw "--remove için bir ad veya numara gerekir."
            }
            $leftover = @()
            for ($i = 0; $i -lt $argv.Count; $i++) {
                if ($consumed -contains $i) { continue }
                if ($argv[$i] -like '--*') { continue }
                $leftover += $argv[$i]
            }
            if ($leftover.Count -gt 0 -and $token -notmatch '^\d+$') {
                $token = (@($token) + $leftover) -join ' '
            }
            Invoke-RemoveGame -Token $token
            return
        }
        if ($argv -contains '--direct') {
            $consumed = @()
            $vals = Get-FlagValues $argv @('--direct') ([ref]$consumed)
            $nameToken = $vals | Select-Object -First 1
            $exeToken = $null
            $leftover = @()
            for ($i = 0; $i -lt $argv.Count; $i++) {
                if ($consumed -contains $i) { continue }
                if ($argv[$i] -like '--*') { continue }
                $leftover += $argv[$i]
            }
            if ($leftover.Count -ge 1) {
                $maybeExe = $leftover[-1]
                if ($maybeExe -match '\.(exe)$' -or (Test-Path -LiteralPath $maybeExe)) {
                    $exeToken = $maybeExe
                    if ($leftover.Count -gt 1) {
                        $nameToken = (@($nameToken) + $leftover[0..($leftover.Count - 2)]) -join ' '
                    }
                } elseif ([string]::IsNullOrWhiteSpace($nameToken)) {
                    $nameToken = $leftover -join ' '
                } else {
                    $exeToken = $leftover[-1]
                }
            }
            Invoke-SetDirect -Token $nameToken -ExePath $exeToken
            return
        }

        if ($argv.Count -gt 0) {
            $token = ($argv -join ' ').Trim()
            if ($token.StartsWith('--')) {
                throw ("Bilinmeyen seçenek: {0}`nYardımcı için: gaming --help" -f $token)
            }
            $games = Sort-GamesByPlaytime (Add-PlaytimeToGames (Get-VisibleGames))
            $resolved = Resolve-GameByToken $games $token
            if (-not $resolved.Error) {
                Invoke-LaunchGame $resolved.Game
                return
            }
            $filtered = @($games | Where-Object { $_.Name -like "*$token*" })
            if ($filtered.Count -ge 1) {
                Show-GameTable $filtered
                if ($filtered.Count -eq 1) {
                    Write-Host -NoNewline "Bu oyunu başlat? (e/h): " -ForegroundColor Cyan
                    $ans = [Console]::ReadLine()
                    if ($ans -and $ans.Trim() -match '^(e|evet|y|yes)$') {
                        Invoke-LaunchGame $filtered[0]
                    }
                } else {
                    while ($true) {
                        Write-Host -NoNewline "Numara veya ad (q = çıkış): " -ForegroundColor Cyan
                        $line = [Console]::ReadLine()
                        if ($null -eq $line) { return }
                        $t2 = $line.Trim()
                        if ($t2 -eq '' ) { continue }
                        if ($t2 -match '^(q|quit|exit|çık|cikis)$') { return }
                        $r2 = Resolve-GameByToken $filtered $t2
                        if ($r2.Error) { Write-ErrMsg $r2.Error; continue }
                        Invoke-LaunchGame $r2.Game
                        return
                    }
                }
                return
            }
            Write-ErrMsg $resolved.Error
            return
        }

        Invoke-GameList
    } catch {
        Write-ErrMsg $_.Exception.Message
        exit 1
    }
}

# GAMING_NO_MAIN=1 (testler) veya runspace içindeki $global:GamingNoMain (tepsi iş parçacıkları) ana akışı atlar.
# Not: tepsi süreci ortam değişkeni ayarlamaz; çocuk süreçler (takipçi, gizleyici) bundan etkilenmesin.
if ($env:GAMING_NO_MAIN -ne '1' -and -not (Get-Variable -Name GamingNoMain -Scope Global -ErrorAction SilentlyContinue)) { Invoke-Main }
