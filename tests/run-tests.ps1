#Requires -Version 5.1
# Regresyon testleri. Geçici bir veri klasörü kullanır; gerçek oyun kayıtlarına dokunmaz.
# Çalıştırma: powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Repo = Split-Path -Parent $PSScriptRoot
$Tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('gaming test ' + [guid]::NewGuid().ToString('N'))
$oldAppData = $env:APPDATA; $oldProgramData = $env:ProgramData; $oldLang = $env:GAMING_LANG
$script:Failed = 0
$hadNoMain = Test-Path Variable:\Global:GamingNoMain

function Test-Case([string]$Name, [scriptblock]$Body) {
    try { & $Body; Write-Host "OK    $Name" -ForegroundColor Green }
    catch { $script:Failed++; Write-Host "HATA  $Name : $($_.Exception.Message)" -ForegroundColor Red }
}
function Assert-Equal($Expected, $Actual) {
    if ($Expected -cne $Actual) { throw "beklenen [$Expected], gelen [$Actual]" }
}

try {
    $env:APPDATA = Join-Path $Tmp 'appdata'
    $env:ProgramData = Join-Path $Tmp 'programdata'
    New-Item -ItemType Directory -Force -Path (Join-Path $env:APPDATA 'gaming'), $env:ProgramData | Out-Null
    $global:GamingNoMain = $true
    $env:GAMING_LANG = 'tr'
    . (Join-Path $Repo 'gaming.ps1')
    $ErrorActionPreference = 'Stop'

    # Uçtan uca takip testi arka planda ilerlerken diğer testler çalışır.
    $dir = Join-Path $Tmp 'Sekiro - Test Oyunu'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $exe = Join-Path $dir 'testgame.exe'
    Copy-Item -LiteralPath (Join-Path $env:WINDIR 'System32\PING.EXE') -Destination $exe
    Start-Process -FilePath $exe -ArgumentList '-n 8 127.0.0.1' -WindowStyle Hidden
    Start-PlaytimeTracker ([pscustomobject]@{
        Key = 'manual:Takip Testi'; Name = 'Takip Testi'; Source = 'Manual'
        Exe = $exe; InstallDir = $dir; Path = $exe; DirectExe = $null
    })
    $trackedPath = $script:PlaytimePath

    Test-Case 'İlk süre kaydı dosya yokken yazılır ve sonraki eklenir' {
        $script:PlaytimePath = Join-Path $Tmp 'first.json'
        try {
            Add-TrackedPlaytime -Key 'manual:A' -Minutes 5 -Name 'A'
            Add-TrackedPlaytime -Key 'manual:A' -Minutes 2.5 -Name 'A'
            Assert-Equal 7.5 ([double](Get-TrackedPlaytimeMap)['manual:A'].minutes)
        } finally { $script:PlaytimePath = $trackedPath }
    }

    Test-Case 'Boş config.json ({}) okunur' {
        [System.IO.File]::WriteAllText($script:ConfigPath, '{}')
        Assert-Equal 0 @((Get-Config).manual).Count
    }

    Test-Case 'Argümanlar boşluk, tırnak ve sondaki \ ile bozulmaz' {
        $echo = Join-Path $Tmp 'echo.ps1'
        $out = Join-Path $Tmp 'echo.txt'
        Set-Content -LiteralPath $echo -Value '[System.IO.File]::WriteAllLines($env:GAMING_TEST_OUT, [string[]]$args)'
        $want = @('C:\Games\A - B\g.exe', 'duz', 'Ad "tirnak"', 'D:\Oyun Klasoru\')
        $env:GAMING_TEST_OUT = $out
        try {
            $a = Join-ProcessArguments (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $echo) + $want)
            Start-Process -FilePath powershell.exe -ArgumentList $a -WindowStyle Hidden -Wait
        } finally { Remove-Item Env:\GAMING_TEST_OUT }
        Assert-Equal ($want -join '|') ([System.IO.File]::ReadAllLines($out) -join '|')
    }

    Test-Case 'Launcher gizleyici boşluklu klasörü tek argüman olarak alır' {
        $script:Captured = $null
        function Start-Process { param($FilePath, $ArgumentList, $WindowStyle) $script:Captured = $ArgumentList }
        Start-LauncherHideJob ([pscustomobject]@{ Name = 'X'; Source = 'Manual'; InstallDir = $dir; Exe = $exe; Path = $exe; Key = 'manual:X' })
        if (-not ([string]$script:Captured).Contains('--installdir "' + $dir + '"')) { throw "komut satırı: $script:Captured" }
    }

    Test-Case 'Pencere kimliği gerçek bir pencereye atanır' {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -TypeDefinition $script:TrayShellSource
        $form = New-Object System.Windows.Forms.Form
        try { [GamingShell]::ApplyWindowIdentity($form.Handle, 'reis622.gaming.test', 'wscript.exe', 'shell32.dll,0', 'gaming') }
        finally { $form.Dispose() }
    }

    Test-Case 'Launcher gizleme kodu derlenir ve yabancı alt süreçleri ayırır' {
        Assert-Equal $true (Initialize-GamingWin32)
        $roots = @('C:\Steam\')
        Assert-Equal $true (Test-LauncherHelperPath 'C:\Steam\bin\yardimci.exe' $roots)
        Assert-Equal $false (Test-LauncherHelperPath 'C:\Program Files\Chrome\chrome.exe' $roots)
        Assert-Equal $false (Test-LauncherHelperPath 'C:\Steam\steamapps\common\Oyun\oyun.exe' $roots)
    }

    Test-Case 'Klavye kısayolu çözümlenir, sakıncalı olanlar reddedilir' {
        $s = ConvertTo-HotkeySpec 'alt + ctrl+g'
        Assert-Equal 'Ctrl+Alt+G|3|71' "$($s.Text)|$($s.Mods)|$($s.Vk)"
        Assert-Equal $true (ConvertTo-HotkeySpec 'F9').Ok
        foreach ($bad in 'G', 'Shift+G', 'Ctrl+Alt+Q', 'Ctrl', 'Ctrl+Yok', 'Ctrl+A+B') { Assert-Equal $false (ConvertTo-HotkeySpec $bad).Ok }
    }

    Test-Case 'Kısayol ayarı kaydedilir; boş = kapalı, bozuk = varsayılan' {
        Assert-Equal 'Ctrl+Alt+G|View+Menu' "$((Get-TraySettings).hotkey)|$((Get-TraySettings).pad)"
        Save-TraySettings ([pscustomobject]@{ hotkey = ''; pad = 'LB+RB' })
        Assert-Equal '|LB+RB' "$((Get-TraySettings).hotkey)|$((Get-TraySettings).pad)"
        Save-TraySettings ([pscustomobject]@{ hotkey = 'xx'; pad = 'A' })
        Assert-Equal 'Ctrl+Alt+G|View+Menu' "$((Get-TraySettings).hotkey)|$((Get-TraySettings).pad)"
    }

    $script:T = @{ Hint = $null; Dialog = $null; Notify = $null; Shell = $false; Icons = @{}; MouseAt = $null; PressKey = ''; Voice = $null; VoiceMap = @{}; VoiceOk = $false; VoiceQuiet = $false; VoiceFront = 0; VoiceAt = [datetime]::MinValue; VoiceMic = ''; Toast = $null; ToastUntil = $null; VoicePlan = $null; VoiceHeard = $null; Pool = $null; Running = $null; RunningBusy = $false; RunningAt = [datetime]::MinValue; LastRunning = [datetime]::MinValue; Speaker = $null; LangSet = $null; LangChanged = $false; Menu = $null; Settings = $null; StatusUntil = $null; MenuOpen = $false; DialogOpen = $false; Input = $null }
    Initialize-TrayUi
    Test-Case 'Cam gölgelendiricisi derlenir' { Assert-Equal $true $script:T.Liquid }

    Test-Case 'Dil: her metnin İngilizcesi var, yer tutucular aynı, pencereler İngilizce açılır' {
        $errs = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Repo 'gaming.ps1'), [ref]$null, [ref]$errs)
        $bad = @()
        foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'L' }, $true)) {
            $v = $c.CommandElements[1]
            if ($v -is [System.Management.Automation.Language.StringConstantExpressionAst] -and -not $script:English.ContainsKey($v.Value.Trim())) { $bad += $v.Value }
        }
        foreach ($k in $script:English.Keys) {
            $h = { param($s) (@([regex]::Matches($s, '\{\d[^}]*\}') | ForEach-Object { $_.Value } | Sort-Object -Unique) -join '') }
            if ((& $h $k) -cne (& $h $script:English[$k]) -or $script:English[$k] -cmatch '[çğışöüÇĞİŞÖÜ]') { $bad += $k }
        }
        Assert-Equal '' ($bad -join ' | ')
        Assert-Equal '3 sa' (Get-DisplayHours 180)
        Assert-Equal 'Oyun bulunamadı: yok' (Resolve-GameByToken $null 'yok' -ManualOnly).Error
        try {
            Set-Lang 'en'
            Assert-Equal '3 h|  Path not found: x|Sekiro' "$(Get-DisplayHours 180)|$((L '  Yol bulunamadı: {0}') -f 'x')|$(L 'Sekiro')"
            foreach ($b in 'List', 'Add', 'Hidden', 'Folder', 'Keys') {
                $x = Get-Variable -Scope Script -Name "Glass${b}Body" -ValueOnly
                $left = @([regex]::Matches($x, '(?:Text|Content|ToolTip|Tag)="([^"{&]+)"') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -cne 'Türkçe / English' -and -not $script:English.ContainsKey($_) })
                Assert-Equal '' ($left -join ' | ')
                (New-GlassWindow 'test' 500 500 $x).Close()
            }
            $w = New-GlassWindow 'test' 500 500 $script:GlassKeysBody
            Assert-Equal 'Done' $w.FindName('Done').Content
            $w.Close()
        } finally { Set-Lang 'tr' }
    }

    Test-Case 'Kolla menü açılır, silme sorar ve varsayılan Vazgeç olur' {
        $t = $script:T
        $t.Form = New-GlassWindow 'test' 600 560 $script:GlassListBody -Bare
        $t.Grid = $t.Form.FindName('List'); $t.Search = $t.Form.FindName('Search'); $t.MenuList = $t.Form.FindName('MenuList')
        $t.Running = $null
        $t.Games = @([pscustomobject]@{ Key = 'manual:M'; Name = 'M'; Source = 'Manual'; Exe = ''; PlayLabel = '3 sa' })
        Update-TrayGrid
        Assert-Equal '3 sa' $t.Grid.SelectedItem.Detail
        Invoke-TrayInputAction 'menu'
        Invoke-TrayInputAction 'down'
        Invoke-TrayInputAction 'launch'
        Assert-Equal 'True|cancel' "$($t.MenuOpen)|$($t.MenuActions[$t.MenuList.SelectedIndex])"
        Invoke-TrayInputAction 'launch'
        Assert-Equal 'False|1' "$($t.MenuOpen)|$($t.Grid.Items.Count)"
        $t.Form.Close()
    }

    Test-Case 'Listede üzerine gelince odaklanır, tek tık başlatır, sağ tık menü açar' {
        function Start-TrayLaunch($Game) { $script:Launched += @([string]$Game.Key) }
        $script:Launched = @()
        $t = $script:T
        $t.Form = New-TrayListForm
        $t.Form.WindowStartupLocation = 'Manual'; $t.Form.Left = -9000; $t.Form.Top = -9000; $t.Form.ShowActivated = $false
        $t.Running = $null; $t.MenuOpen = $false; $t.Exiting = $true
        $t.Games = @('A', 'B', 'C' | ForEach-Object { [pscustomobject]@{ Key = "manual:$_"; Name = $_; Source = 'Manual'; Exe = ''; PlayLabel = '' } })
        Update-TrayGrid
        $t.Form.Show(); $t.Form.UpdateLayout()
        $send = {
            param($i, $ev, $button)
            $c = $t.Grid.ItemContainerGenerator.ContainerFromIndex($i)
            if ($button) { $a = New-Object System.Windows.Input.MouseButtonEventArgs ([System.Windows.Input.Mouse]::PrimaryDevice), 0, $button }
            else { $a = New-Object System.Windows.Input.MouseEventArgs ([System.Windows.Input.Mouse]::PrimaryDevice), 0 }
            $a.RoutedEvent = [System.Windows.Input.Mouse]::$ev
            $c.RaiseEvent($a)
        }
        $t.Grid.SelectedIndex = 0
        $t.MouseAt = New-Object System.Drawing.Point -32000, -32000
        & $send 2 'PreviewMouseMoveEvent' $null
        & $send 2 'PreviewMouseDownEvent' 'Left'
        Assert-Equal '2|0' "$($t.Grid.SelectedIndex)|$($script:Launched.Count)"
        & $send 1 'PreviewMouseUpEvent' 'Left'
        Assert-Equal 0 $script:Launched.Count
        & $send 1 'PreviewMouseUpEvent' 'Right'
        Assert-Equal 'True|1' "$($t.MenuOpen)|$($t.Grid.SelectedIndex)"
        Close-TrayMenuPanel
        & $send 2 'PreviewMouseDownEvent' 'Left'
        & $send 2 'PreviewMouseUpEvent' 'Left'
        Assert-Equal 'manual:C' ($script:Launched -join ',')
        $t.Form.Close()
    }

    Test-Case 'Sesli komut: söylenebilir adlar, kısa ad ve belirsiz kısa ad' {
        $games = @('Sekiro - Shadows Die Twice', 'Trepang2', 'Portal: Bir', 'Portal: Iki', 'Çığlık' | ForEach-Object { [pscustomobject]@{ Key = $_; Name = $_ } })
        $m = Get-VoiceNames $games
        Assert-Equal 'chiglik,Portal Bir,Portal Iki,Sekiro,Sekiro Shadows Die Twice,Trepang,Trepang 2' (($m.Keys | Where-Object { $_ -cnotmatch '^[a-z ]*(ee|eh|ah|oh)' -or $_ -eq 'chiglik' } | Sort-Object) -join ',')
        Assert-Equal 'Sekiro - Shadows Die Twice' $m['sehkeeroh'].Name
        Assert-Equal 'Sekiro - Shadows Die Twice' $m['sekiro'].Name
    }

    if ($script:T.VoiceOk) {
        Test-Case 'Sesli komut: "Play / Launch Sekiro" başlatır, ilgisiz söz başlatmaz' {
            function Start-TrayLaunch($Game) { $script:Launched += @([string]$Game.Key) }
            function Start-TrayClose($Game, [int]$Front) { $script:Launched += @('kapat ' + $(if ($Game) { $Game.Key } else { 'öndeki' })) }
            $t = $script:T
            $t.Exiting = $false; $t.MenuOpen = $false; $t.Running = $null
            $t.Form = New-TrayListForm
            $t.Form.WindowStartupLocation = 'Manual'; $t.Form.Left = -9000; $t.Form.Top = -9000; $t.Form.ShowActivated = $false
            $t.Form.Show()
            $t.Games = @('Sekiro - Shadows Die Twice', 'Trepang2', 'Hollow Knight' | ForEach-Object { [pscustomobject]@{ Key = "k:$_"; Name = $_; Source = 'Manual'; Exe = ''; PlayLabel = '' } })
            Update-TrayGrid
            $tts = New-Object System.Speech.Synthesis.SpeechSynthesizer
            foreach ($c in @(@('play Sekiro', 'k:Sekiro - Shadows Die Twice'), @('launch Trepang', 'k:Trepang2'), @('play Hollow Knight', 'k:Hollow Knight'), @('Sekiro', 'k:Sekiro - Shadows Die Twice'), @('Trepang', 'k:Trepang2'), @('Hollow Knight', 'k:Hollow Knight'), @('close Sekiro', 'kapat k:Sekiro - Shadows Die Twice'), @('close Trepang', 'kapat k:Trepang2'), @('close the game', 'kapat öndeki'), @('close', 'kapat öndeki'), @('hello', ''))) {
                # Kısık mikrofon: ses düzeyi düşük, sonunda sessizlik var.
                $ms = New-Object System.IO.MemoryStream
                $tts.Volume = 12
                $tts.SetOutputToAudioStream($ms, (New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo 16000, 'Sixteen', 'Mono'))
                $tts.Speak($c[0]); $tts.SetOutputToNull()
                $pcm = New-Object byte[] ($ms.Length + 32000)
                [void]$ms.ToArray().CopyTo($pcm, 0)
                $script:Launched = @()
                $t.Form.Show()
                if ($t.MenuOpen) { Close-TrayMenuPanel }
                Start-TrayVoice ([GamingMic]::new([byte[]]$pcm))
                Stop-TrayVoice -Now
                Assert-Equal $true $t.Voice.Listening
                $end = (Get-Date).AddSeconds(8)
                while ($t.Voice.Listening -and (Get-Date) -lt $end) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 30; Complete-TrayVoice }
                if ($c[1]) {
                    # Hemen başlamaz: geri sayım bitince.
                    Assert-Equal "$($c[0]) True 0" "$($c[0]) $($null -ne $t.VoicePlan) $($script:Launched.Count)"
                    $t.VoicePlan.At = Get-Date
                    Update-VoicePlan
                }
                Assert-Equal "$($c[0])=$($c[1])" "$($c[0])=$($script:Launched -join ',')"
            }
            $script:Launched = @()
            Start-VoicePlan $false $t.Games[0] 0
            Invoke-TrayInputAction 'voicecancel'
            Update-VoicePlan
            Assert-Equal 'True|0' "$($null -eq $t.VoicePlan)|$($script:Launched.Count)"
            # Durum biliniyorsa boşuna geri saymaz: kapalı oyunu kapatmaz, açık olanı hemen öne getirir.
            $t.VoiceAt = Get-Date; $t.RunningAt = Get-Date
            foreach ($c in @(@($true, 0, $false, 'False|'), @($true, 0, $true, 'True|'), @($true, -1, $false, 'False|'), @($true, -1, $true, 'True|'), @($false, 0, $false, 'True|'), @($false, 0, $true, 'False|k:Sekiro - Shadows Die Twice'))) {
                $script:Launched = @()
                $g = $(if ($c[1] -ge 0) { $t.Games[$c[1]] } else { $null })
                $t.Running = @{ 'k:Sekiro - Shadows Die Twice' = $c[2]; 'k:Trepang2' = $false }
                $t.VoiceHeard = [pscustomobject]@{ Close = $c[0]; Game = $g; Front = 0; At = (Get-Date) }
                $t.RunningBusy = $true
                Resolve-VoiceHeard
                Assert-Equal $true ($null -ne $t.VoiceHeard)   # tarama bitmeden karar yok
                $t.RunningBusy = $false
                Resolve-VoiceHeard
                Assert-Equal "$($c[0]) $($c[1]) $($c[2]) $($c[3])" "$($c[0]) $($c[1]) $($c[2]) $($null -ne $t.VoicePlan)|$($script:Launched -join ',')"
                Clear-VoicePlan
            }
            $t.Running = $null
            # Tam ekran oyunda sonuç sesle söylenir, masaüstünde söylenmez.
            $said = New-Object System.Collections.ArrayList
            $t.Speaker = New-Object psobject -Property @{ Said = $said }
            $t.Speaker | Add-Member ScriptMethod SpeakAsync { param($x) [void]$this.Said.Add($x) }
            $t.Speaker | Add-Member ScriptMethod SpeakAsyncCancelAll { }
            foreach ($q in $false, $true) {
                $t.VoiceQuiet = $q
                Start-VoicePlan $true $null 0
                Stop-VoicePlan
                Start-VoicePlan $false $t.Games[1] 0
                Clear-VoicePlan
            }
            Assert-Equal 'Closing the game in 5 seconds|Cancelled|Starting Trepang2 in 5 seconds' ($said -join '|')
            $t.VoiceQuiet = $false; $t.Speaker = $null
            $t.Toast.Close(); $t.Toast = $null
            $tts.Dispose(); $t.Voice.Dispose(); $t.Voice = $null
            $t.Exiting = $true; $t.Form.Close()
        }
    }

    Test-Case 'Yönetici işaretli oyun normal yetkiyle açılır, işaretsiz olan eski yoldan' {
        $script:Shell = 0
        function Start-Process { $script:Shell++ }
        function Test-RunAsAdminFlag([string]$Exe) { return ($Exe -like '*isaretli*') }
        $out = Join-Path $Tmp 'katman.txt'
        $e = Join-Path $Tmp 'isaretli.exe'
        Add-Type -OutputAssembly $e -OutputType ConsoleApplication -TypeDefinition 'public class KatmanDene { public static void Main() { System.IO.File.WriteAllText("katman.txt", System.Environment.GetEnvironmentVariable("__COMPAT_LAYER")); } }'
        Start-GameProcess $e
        $end = (Get-Date).AddSeconds(8)
        while (-not (Test-Path $out) -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 100 }
        Start-Sleep -Milliseconds 200
        Assert-Equal 'RunAsInvoker|0' "$([System.IO.File]::ReadAllText($out))|$($script:Shell)"
        Start-GameProcess (Join-Path $Tmp 'normal.exe')
        Assert-Equal 1 $script:Shell
        Assert-Equal $null $env:__COMPAT_LAYER
    }

    Test-Case 'Oyun kapatma: penceresiz oyun zorla kapanır, yanındaki program kapanmaz' {
        $d = Join-Path $Tmp 'Kapat\Oyun'
        New-Item -ItemType Directory -Force -Path $d | Out-Null
        foreach ($f in "$d\oyun.exe", "$Tmp\Kapat\baska.exe") { Copy-Item -LiteralPath (Join-Path $env:WINDIR 'System32\PING.EXE') -Destination $f }
        $a = Start-Process "$d\oyun.exe" -ArgumentList '-n 60 127.0.0.1' -WindowStyle Hidden -PassThru
        $b = Start-Process "$Tmp\Kapat\baska.exe" -ArgumentList '-n 60 127.0.0.1' -WindowStyle Hidden -PassThru
        try {
            $g = [pscustomobject]@{ Key = 'x'; Name = 'Oyun'; Source = 'Manual'; Exe = "$d\oyun.exe"; InstallDir = $d; Path = "$d\oyun.exe" }
            Assert-Equal 'Oyun' (Find-GameToClose @($g) $a.Id).Name
            Assert-Equal 'Oyun zorla kapatıldı.' (Stop-RunningGame $g 2)
            Assert-Equal 'True|False' "$($a.HasExited)|$($b.HasExited)"
            Assert-Equal 'Oyun zaten açık değil.' (Stop-RunningGame $g 2)
            # Ortak klasör (Masaüstü, oyun ana klasörü): klasördeki diğer süreçlere dokunulmaz.
            [System.IO.File]::WriteAllText($script:ConfigPath, '{}')
            Save-GamesDir (Join-Path $Tmp 'Kapat')
            $loose = [pscustomobject]@{ Key = 'y'; Name = 'Y'; Source = 'Folder'; Exe = "$Tmp\Kapat\yok.exe"; InstallDir = "$Tmp\Kapat"; Path = "$Tmp\Kapat\yok.exe" }
            Assert-Equal 0 @(Get-ClosableProcessIds $loose).Count
        } finally {
            foreach ($p in $a, $b) { if (-not $p.HasExited) { $p.Kill() } }
            [System.IO.File]::WriteAllText($script:ConfigPath, '{}')
        }
    }

    Test-Case 'Menüde fare oynayınca seçim onu izler, duran fare seçimi bozmaz, tek satır büyür' {
        $t = $script:T
        $f = New-Object System.Windows.Window
        $f.Left = -9000; $f.Top = -9000; $f.Width = 400; $f.Height = 400; $f.ShowActivated = $false; $f.ShowInTaskbar = $false
        $shell = New-GlassWindow 'test' 300 300 '<ListBox x:Name="List"/>'
        $list = New-Object System.Windows.Controls.ListBox
        $list.Resources = $shell.Resources
        foreach ($n in 'a', 'b', 'c') { [void]$list.Items.Add([System.Windows.Controls.ListBoxItem]@{ Content = $n }) }
        $f.Content = $list
        $f.Show(); $f.UpdateLayout()
        $list.SelectedIndex = 0
        $t.MouseAt = New-Object System.Drawing.Point -32000, -32000
        Select-TrayHover $list $list.Items[2]
        Assert-Equal 2 $list.SelectedIndex
        # Tek sefer yeterli: imleç oynamadıysa ikinci çağrı seçimi değiştirmez.
        $t.MouseAt = [System.Windows.Forms.Cursor]::Position
        $before = $t.MouseAt
        Select-TrayHover $list $list.Items[1]
        if ([System.Windows.Forms.Cursor]::Position -eq $before) { Assert-Equal 2 $list.SelectedIndex }
        $list.SelectedIndex = 1
        Assert-Equal '1' (@(0..2 | Where-Object { $list.Items[$_].Opacity -gt 0.95 }) -join ',')
        $f.Close(); $shell.Close()
    }

    Test-Case 'Oyun kolu: açma birleşimi, gezinme, başlatma ve yakalama' {
        $p = New-Object GamingPadLogic
        $p.Combo = 0x30
        $go = { param($b, $y, $ms, $on) (@($p.Step($b, $y, $ms, $on)) -join ',') }
        Assert-Equal '' (& $go 0x30 0 0 $false)
        Assert-Equal 'toggle' (& $go 0x30 0 300 $false)
        Assert-Equal '' (& $go 0x30 0 900 $false)
        Assert-Equal '' (& $go 0x1000 0 1000 $false)
        Assert-Equal '' (& $go 0 0 1100 $true)
        Assert-Equal 'down' (& $go 2 0 1200 $true)
        Assert-Equal '' (& $go 2 0 1300 $true)
        Assert-Equal 'down' (& $go 2 0 1600 $true)
        Assert-Equal 'up' (& $go 0 30000 1700 $true)
        Assert-Equal '' (& $go 0 0 1800 $true)
        Assert-Equal 'launch' (& $go 0x1000 0 1900 $true)
        Assert-Equal 'menu' (& $go 0x4000 0 1950 $true)
        Assert-Equal '' (& $go 0 0 2000 $true)
        Assert-Equal 'voice' (& $go 0x8000 0 2010 $true)
        Assert-Equal 'voiceend' (& $go 0 0 2020 $false)
        $p.Cancel = $true
        Assert-Equal 'voicecancel' (& $go 0x2000 0 2022 $true)
        Assert-Equal '' (& $go 0 0 2025 $true)
        # Oyundayken (liste kapalı) View+Y.
        Assert-Equal '' (& $go 0x8020 0 2030 $false)
        Assert-Equal 'voice' (& $go 0x8020 0 2300 $false)
        Assert-Equal 'voiceend' (& $go 0 0 2400 $false)
        $p.Capture = $true
        Assert-Equal '' (& $go 0x100 0 2100 $true)
        Assert-Equal '' (& $go 0x300 0 2200 $true)
        Assert-Equal 'capture:768' (& $go 0 0 2300 $true)
        Assert-Equal 'LB+RB' (ConvertTo-PadText 768)
    }

    # Kısayol testleri için sahte masaüstü ve oyun klasörleri.
    $desk = Join-Path $Tmp 'Masaustu'
    $g1 = Join-Path $Tmp 'Games\Oyun - Bir'
    $g2 = Join-Path $Tmp 'Games\Ikinci'
    New-Item -ItemType Directory -Force -Path $desk, $g1, $g2 | Out-Null
    foreach ($f in "$g1\bir.exe", "$g2\Ikinci.exe", "$g2\IkinciLauncher.exe") { [System.IO.File]::WriteAllBytes($f, (New-Object byte[] 2048)) }
    $sh = New-Object -ComObject WScript.Shell
    $mkLnk = { param($n, $to, $a) $l = $sh.CreateShortcut("$desk\$n.lnk"); $l.TargetPath = $to; if ($a) { $l.Arguments = $a }; $l.Save() }
    & $mkLnk 'Oyun Bir - Kisayol' "$g1\bir.exe" ''
    Rename-Item "$desk\Oyun Bir - Kisayol.lnk" 'Oyun Bir - Kısayol.lnk'
    & $mkLnk 'Ikinci' "$g2\IkinciLauncher.exe" ''
    & $mkLnk 'Parametreli' "$g1\bir.exe" '-mod'
    & $mkLnk 'Hesap' "$env:WINDIR\System32\calc.exe" ''
    & $mkLnk 'Kirik' "$g1\yok.exe" ''

    Test-Case 'Kısayoldan ve klasörden asıl exe bulunur' {
        $a = Resolve-GameFile "$desk\Oyun Bir - Kısayol.lnk"
        Assert-Equal "Oyun Bir|$g1\bir.exe" "$($a.Name)|$($a.Path)"
        Assert-Equal "$g2\Ikinci.exe" (Resolve-GameFile "$desk\Ikinci.lnk").Path
        Assert-Equal "$desk\Parametreli.lnk" (Resolve-GameFile "$desk\Parametreli.lnk").Path
        Assert-Equal "$g1\bir.exe" (Resolve-GameFile $g1).Path
        if (-not (Resolve-GameFile "$desk\Kirik.lnk").Error) { throw 'kırık kısayol kabul edildi' }
    }

    Test-Case 'Masaüstü taraması Windows araçlarını ve kırık kısayolları eler' {
        Assert-Equal 'Ikinci,Oyun Bir,Parametreli' (@(Get-DesktopShortcuts @($desk) | ForEach-Object { $_.Name }) -join ',')
    }

    Test-Case 'Pencereye bırakılan kısayol eklenir, zaten ekli olan listeden düşer' {
        $script:Reloads = 0
        function Start-TrayReload { param([switch]$Force) $script:Reloads++ }
        $win = New-GlassWindow 'test' 300 300 $script:GlassListBody
        Enable-GlassDrop $win
        $data = New-Object System.Windows.DataObject([System.Windows.DataFormats]::FileDrop, [string[]]@("$desk\Oyun Bir - Kısayol.lnk"))
        $ctor = [System.Windows.DragEventArgs].GetConstructors([System.Reflection.BindingFlags]'Instance, NonPublic')[0]
        $ev = $ctor.Invoke(@($data.PSObject.BaseObject, [System.Windows.DragDropKeyStates]::None, [System.Windows.DragDropEffects]::Copy, $win.PSObject.BaseObject, (New-Object System.Windows.Point).PSObject.BaseObject))
        $ev.RoutedEvent = [System.Windows.DragDrop]::PreviewDropEvent
        $win.RaiseEvent($ev)
        $m = @((Get-Config).manual)
        Assert-Equal "1|Oyun Bir|$g1\bir.exe|1" "$($m.Count)|$($m[0].name)|$($m[0].path)|$script:Reloads"
        Assert-Equal 'Ikinci,Parametreli' (@(Get-DesktopShortcuts @($desk) | ForEach-Object { $_.Name }) -join ',')
        [System.IO.File]::WriteAllText($script:ConfigPath, '{}')
    }

    # Ana oyun klasörü: gerçek bir oyun klasörünün düzeni.
    $main = Join-Path $Tmp 'Ana Oyunlar'
    $put = { param($rel, $kb) $p = Join-Path $main $rel; New-Item -ItemType Directory -Force -Path (Split-Path $p) | Out-Null; [System.IO.File]::WriteAllBytes($p, (New-Object byte[] ($kb * 1024))) }
    $names = { param($known) (@(Get-FolderGames $main $known) | ForEach-Object { $_.Name } | Sort-Object) -join ',' }
    & $put 'Kurt\kurt.exe' 90
    & $put 'Kurt\unins000.exe' 20
    & $put 'Kurt\_Redist\QuickSFV.EXE' 200
    & $put 'Motor\Oyun.exe' 5
    & $put 'Motor\Engine\x.txt' 1
    & $put 'Motor\Oyun\Binaries\Win64\Oyun-Win64-Shipping.exe' 150
    & $put 'Aksiyon\Bir\bir.exe' 9
    & $put 'Aksiyon\Iki\iki.exe' 9
    & $put 'Muzik\sarki.txt' 1
    & $put 'tekbasina.exe' 9
    $k = $sh.CreateShortcut((Join-Path $main 'Uzaktaki - Kısayol.lnk')); $k.TargetPath = "$g1\bir.exe"; $k.Save()

    Test-Case 'Oyun klasörü: her oyunun yalnızca asıl exe''si ve kısayolun hedefi alınır' {
        Assert-Equal 'Bir,Iki,Kurt,Motor,Tekbasina,Uzaktaki' (& $names @())
        $g = @(Get-FolderGames $main)
        Assert-Equal 'kurt.exe' (Split-Path -Leaf (@($g | Where-Object Name -eq 'Kurt')[0].Exe))
        Assert-Equal 'Oyun-Win64-Shipping.exe' (Split-Path -Leaf (@($g | Where-Object Name -eq 'Motor')[0].Exe))
        Assert-Equal "$g1\bir.exe" (@($g | Where-Object Name -eq 'Uzaktaki')[0].Exe)
    }

    Test-Case 'Oyun klasörü: eklenen gelir, silinen düşer, elle eklenen iki kez görünmez' {
        & $put 'Yeni Oyun\yeni.exe' 9
        Remove-Item -LiteralPath (Join-Path $main 'Kurt') -Recurse -Force
        Assert-Equal 'Bir,Iki,Motor,Tekbasina,Uzaktaki,Yeni Oyun' (& $names @())
        $manual = [pscustomobject]@{ Name = 'M'; Exe = (Join-Path $main 'Motor\Oyun.exe'); Path = (Join-Path $main 'Motor\Oyun.exe'); InstallDir = (Join-Path $main 'Motor') }
        Assert-Equal 'Bir,Iki,Tekbasina,Uzaktaki,Yeni Oyun' (& $names @($manual))
        Assert-Equal 6 @(Expand-GameFolder $main).Count
        Assert-Equal 1 @(Expand-GameFolder (Join-Path $main 'Motor')).Count
    }

    Test-Case 'Oyun klasörü: listeden silinen elle eklenmiş oyun klasörden geri gelmez' {
        function Get-SteamRoot { return $null }
        function Get-EpicGames { return @() }
        function Get-RiotGames { return @() }
        function Get-PspGames { return @() }
        [System.IO.File]::WriteAllText($script:ConfigPath, '{}')
        Assert-Equal $false (Test-GamesDirAsked)
        Save-GamesDir $main
        Assert-Equal $true (Add-GameFromPath (Join-Path $main 'Motor\Oyun.exe') 'Motorum').Ok
        $all = @(Get-VisibleGames)
        Assert-Equal 'Bir,Iki,Motorum,Tekbasina,Uzaktaki,Yeni Oyun' (($all.Name | Sort-Object) -join ',')
        [void](Remove-GameFromList (@($all | Where-Object Name -eq 'Motorum')[0]))
        [void](Remove-GameFromList (@($all | Where-Object Name -eq 'Bir')[0]))
        Assert-Equal 'Iki,Tekbasina,Uzaktaki,Yeni Oyun' ((@(Get-VisibleGames).Name | Sort-Object) -join ',')
        Assert-Equal '' (Get-GamesDirProblem $main)
        Assert-Equal $true ((Get-GamesDirProblem $env:ProgramFiles) -ne '')
        Save-GamesDir ''
        Assert-Equal 'True|0' "$(Test-GamesDirAsked)|$(@(Get-VisibleGames).Count)"
    }

    Test-Case 'Boş oyun listesi önbellekten okunur, manifest değişince yenilenir' {
        $script:Scans = 0
        function Get-SteamRoot { return $null }
        function Get-SteamGames { $script:Scans++; return @() }
        function Get-RiotGames { return @() }
        function Get-PspGames { return @() }
        function Get-PspSignaturePart { return 'psp' }
        $m = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests'
        New-Item -ItemType Directory -Force -Path $m | Out-Null
        $item = Join-Path $m 'a.item'
        [System.IO.File]::WriteAllText($item, '{"DisplayName":"Oyun","AppName":"o","bIsIncompleteInstall":true}')
        Assert-Equal 0 @(Get-AllGames).Count
        Assert-Equal 0 @(Get-AllGames).Count
        Assert-Equal 1 $script:Scans
        [System.IO.File]::WriteAllText($item, '{"DisplayName":"Oyun","AppName":"o","bIsIncompleteInstall":false}')
        [System.IO.File]::SetLastWriteTimeUtc($item, [datetime]::UtcNow.AddMinutes(1))
        Assert-Equal 1 @(Get-AllGames).Count
        Assert-Equal 2 $script:Scans
    }

    Test-Case 'Boşluklu yoldaki oyunun süresi uçtan uca kaydedilir' {
        $until = (Get-Date).AddSeconds(45)
        while (-not (Test-Path -LiteralPath $trackedPath) -and (Get-Date) -lt $until) { Start-Sleep -Milliseconds 500 }
        Start-Sleep -Milliseconds 500
        $map = Get-TrackedPlaytimeMap
        if (-not $map.ContainsKey('manual:Takip Testi')) { throw 'süre kaydı oluşmadı' }
        Assert-Equal 'Takip Testi' $map['manual:Takip Testi'].name
        if ([double]$map['manual:Takip Testi'].minutes -le 0) { throw 'süre sıfır' }
    }
} finally {
    $env:GAMING_LANG = $oldLang; $env:APPDATA = $oldAppData; $env:ProgramData = $oldProgramData
    if (-not $hadNoMain) { Remove-Variable -Name GamingNoMain -Scope Global -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $Tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:Failed) { Write-Host "$script:Failed test başarısız." -ForegroundColor Red; exit 1 }
Write-Host 'Tüm testler geçti.' -ForegroundColor Green
exit 0
