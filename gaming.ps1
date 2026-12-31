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

# --- Dil -----------------------------------------------------------------------
# Kaynak metinler Türkçedir; L, İngilizcede karşılığını verir. Yeni metin ekleyince buraya da ekleyin.
# Baştaki ve sondaki boşluklar anahtara girmez. Biçim: Türkçe => English
$script:EnglishText = @'
playtime.json kilitlenemedi (zaman aşımı). => Could not lock playtime.json (timed out).
Yol bulunamadı: {0} => Path not found: {0}
Bir klasör değil, bir .exe / .lnk / .bat / .iso / .cso dosyası verin: {0} => Give an .exe / .lnk / .bat / .iso / .cso file, not a folder: {0}
Desteklenen uzantılar: .exe, .lnk, .bat, .iso, .cso, .chd (gelen: {0}) => Supported file types: .exe, .lnk, .bat, .iso, .cso, .chd (got: {0})
{0} dk => {0} min
{0} sa => {0} h
Steam bulunamadı (kayıt defteri yolu yok). Steam kurulu mu? => Steam not found (no registry entry). Is Steam installed?
Steam sessiz başlatılıyor... => Starting Steam silently...
Steam 30 saniye içinde başlamadı. => Steam did not start within 30 seconds.
Riot Client bulunamadı (RiotClientServices.exe). => Riot Client not found (RiotClientServices.exe).
Riot ürün kimliği eksik. => The Riot product id is missing.
Dosya bulunamadı: {0} => File not found: {0}
PPSSPP bulunamadı (PPSSPPWindows64.exe). Kayıt defteri, PATH ve yaygın klasörlere bakıldı. => PPSSPP not found (PPSSPPWindows64.exe). Checked the registry, PATH and common folders.
Başlatılıyor (PPSSPP): {0} => Starting (PPSSPP): {0}
Başlatılıyor (doğrudan): {0} => Starting (direct): {0}
Başlatılıyor: {0} => Starting: {0}
Bilinmeyen kaynak: {0} => Unknown source: {0}
#{0} ({1}) elle eklenen bir oyun değil; Steam/Epic/Riot kayıtları buradan silinmez. => #{0} ({1}) was not added by hand; Steam/Epic/Riot entries cannot be removed here.
Listedeki numara geçersiz: {0} => No such number in the list: {0}
Birden fazla tam eşleşme: '{0}' => More than one exact match: '{0}'
Birden fazla eşleşme: {0}. Daha net bir ad yazın. => More than one match: {0}. Type a more exact name.
Oyun bulunamadı: {0} => Game not found: {0}
--remove için bir ad veya numara gerekir. Örnek: gaming --remove "Oyun Adı" => --remove needs a name or number. Example: gaming --remove "Game Name"
--remove için bir ad veya numara gerekir. => --remove needs a name or number.
Silindi: {0} => Removed: {0}
Kullanım: gaming --direct <ad> "<exe yolu>" => Usage: gaming --direct <name> "<exe path>"
Exe bulunamadı: {0} => Exe not found: {0}
Doğrudan başlatma için bir .exe verin (gelen: {0}). => Give an .exe for direct start (got: {0}).
Doğrudan exe kaydedildi: {0} => Direct exe saved: {0}
Bazı oyunlar Steam / Epic / yayıncı başlatıcısı olmadan çalışmaz. Bu bir DRM aşımı değildir; oyun izin veriyorsa exe doğrudan açılır. => Some games do not run without Steam / Epic / the publisher's launcher. This does not bypass DRM; the exe is opened directly only if the game allows it.
● açık => ● running
Hiç oyun bulunamadı. => No games found.
Steam, Epic veya Riot kütüphanesi taranır. Elle eklemek için: => Steam, Epic and Riot libraries are scanned. To add one by hand:
Oyun => Game
Kaynak => Source
Süre => Time
Bu oyun için kurulum klasörü bulunamadı. => No install folder found for this game.
Exe seç: {0} => Choose exe: {0}
0  (varsayılan — kaydı sıfırla, otomatik yol) => 0  (default — reset, automatic path)
[kayıtlı] => [saved]
[önerilen] => [suggested]
Klasörde uygun bir .exe bulunamadı. => No suitable .exe in the folder.
Numara (Enter = iptal, 0 = sıfırla): => Number (Enter = cancel, 0 = reset):
Doğrudan exe kaydı silindi; otomatik yol kullanılacak. => Direct exe removed; the automatic path will be used.
Doğrudan exe: {0} => Direct exe: {0}
Geçersiz seçim. => Invalid choice.
Esc: listeye dön => Esc: back to the list
{0} Launcher gizli başlatılıyor… => {0} Starting the launcher hidden…
{0} Oyun yükleniyor… {1} sn => {0} Loading the game… {1} s
{0} Launcher gizlendi => {0} Launcher hidden
{0} Oyun açıldı => {0} Game started
Listeye dönülüyor… => Returning to the list…
{0} Launcher gizli başlatıldı => {0} Launcher started hidden
Zaman aşımı: oyun süreci henüz görünmedi ({0} sn). Listeye dönülüyor. => Timed out: the game has not appeared yet ({0} s). Returning to the list.
İpucu: Riot Client içinde «Oturumu açık tut» açık olmalı. => Tip: "Stay signed in" must be on in the Riot Client.
Oturum kapalıysa sadece Riot Client açılır; oyunu başlatmaz. => If you are signed out, only the Riot Client opens; the game does not start.
Oyun birazdan açılabilir; listeye dönebilirsiniz. => The game may open shortly; you can go back to the list.
Numara veya ad, d <no> = exe seç, q = çıkış => Number or name, d <no> = choose exe, q = quit
Seçim: => Choice:
Hangi oyun (numara veya ad): => Which game (number or name):
{0} sonuç: => {0} results:
Listeye dönüldü. Başka bir oyun seçebilirsiniz (q = çıkış). => Back to the list. You can choose another game (q = quit).
↑↓ seç   Enter başlat   yazarak süz   D/Tab exe   q/Esc çıkış => ↑↓ select   Enter start   type to filter   D/Tab exe   q/Esc quit
(eşleşme yok) => (no match)
Oyunlar yükleniyor... => Loading games...
Etkileşimli liste kullanılamadı; klasik moda geçiliyor. => The interactive list is not available; using classic mode.
İnternet kısayolu eklenemez. Kurulu Steam ve Epic oyunları listeye kendiliğinden gelir. => Internet shortcuts cannot be added. Installed Steam and Epic games appear in the list by themselves.
Bu kısayol bir oyun dosyasını göstermiyor. => This shortcut does not point to a game file.
Kısayolun hedefi bulunamadı: {0} => The shortcut's target was not found: {0}
Bu klasörde oyun dosyası (.exe) bulunamadı. => No game file (.exe) found in this folder.
Klasör bulunamadı. => Folder not found.
Bu klasörde oyun olmayan çok sayıda program var. Yalnızca oyunların bulunduğu bir klasör seçin. => This folder has many programs that are not games. Choose a folder that holds only games.
Dosya yolu boş. => The file path is empty.
Oyun adı boş olamaz. => The game name cannot be empty.
Bu ad zaten kayıtlı: {0}. => This name is already in the list: {0}.
Bu yol zaten kayıtlı ({0}). => This path is already in the list ({0}).
Eklendi: {0} => Added: {0}
Eklendi: => Added:
Eklenemedi: => Could not add:
✗ Yol bulunamadı => ✗ Path not found
✓ Dosya bulundu => ✓ File found
✓ Ana dosya: => ✓ Main file:
✗ Desteklenmeyen dosya türü (.exe .lnk .iso .cso .chd) => ✗ Unsupported file type (.exe .lnk .iso .cso .chd)
--add için bir yol gerekir. Örnek: gaming --add "C:\Games\oyun.exe" => --add needs a path. Example: gaming --add "C:\Games\game.exe"
{0} Farklı bir ad için --name kullanın veya önce --remove ile silin. => {0} Use --name for a different name, or remove it first with --remove.
PPSSPP bulunamadı; bu oyun PPSSPP kurulunca açılır. => PPSSPP not found; this game will open once PPSSPP is installed.
Listeden gizlendi: {0} => Hidden from the list: {0}
Gizlenemedi: {0} => Could not hide: {0}
Gizli listedeki numara geçersiz: {0} => No such number in the hidden list: {0}
Gizli listede bulunamadı: {0} => Not in the hidden list: {0}
Gizlenmiş oyun yok. => No hidden games.
Gizlenen oyunlar (geri getirmek için: gaming --unhide <numara|ad|hepsi>): => Hidden games (to restore: gaming --unhide <number|name|all>):
--unhide için bir numara, ad veya 'hepsi' gerekir. Liste: gaming --hidden => --unhide needs a number, a name or 'all'. List: gaming --hidden
Geri getirildi: {0} => Restored: {0}
Görev çubuğu kimliği derlenemedi (simge PowerShell'e düşebilir): => Could not compile the taskbar identity (the icon may fall back to PowerShell):
SetCurrentProcessExplicitAppUserModelID hata kodu: => SetCurrentProcessExplicitAppUserModelID error code:
AppUserModelID ayarlanamadı: => Could not set AppUserModelID:
Pencere kimliği ayarlanamadı: => Could not set the window identity:
Yerel yardımcılar derlenemedi (koyu menü kapalı): => Could not compile the native helpers (dark menu off):
Balon gösterilemedi: => Could not show the notification:
Harf, rakam, F1–F24 veya yön tuşlarından birini kullanın. => Use a letter, a digit, F1–F24 or an arrow key.
Ctrl / Alt / Shift yanında bir tuş daha gerekir. => One more key is needed next to Ctrl / Alt / Shift.
Ctrl veya Alt ekleyin; yoksa bu tuş normal yazmayı engeller. => Add Ctrl or Alt; otherwise this key would block normal typing.
Ctrl+Alt+{0}, AltGr+{1} ile aynıdır ve özel karakter yazmayı engeller. => Ctrl+Alt+{0} is the same as AltGr+{1} and would block typing a special character.
Bilinmeyen kol düğmesi: {0} => Unknown controller button: {0}
Oyunda yanlışlıkla açılmasın diye en az iki düğmeye birlikte basın. => Press at least two buttons together, so it does not open by accident in a game.
Yukarı => Up
Aşağı => Down
Sol => Left
Sağ => Right
Birden çok oyun açık. "Close" ve oyunun adını söyleyin. => More than one game is running. Say "Close" and the name of the game.
Açık bir oyun bulunamadı. => No running game found.
{0} yönetici olarak çalışıyor; Windows kapatmaya izin vermiyor. Oyunu buradan başlatırsanız kapatılabilir. => {0} is running as administrator; Windows does not allow closing it. It can be closed if you start it from here.
{0} zaten açık değil. => {0} is not running.
{0} zaten açık. => {0} is already running.
{0} kapatıldı. => {0} closed.
Windows izin vermedi; oyun yönetici olarak çalışıyor olabilir. => Windows did not allow it; the game may be running as administrator.
{0} zorla kapatıldı. => {0} was forced to close.
Kısayol katmanı başlatılamadı (tray.log). => The shortcut layer could not start (tray.log).
{0} başka bir program tarafından kullanılıyor. => {0} is used by another program.
Kısayol: => Shortcut:
Ctrl+Alt+V başka bir program tarafından kullanılıyor; sesli komut kolla veya simgeyle çalışır. => Ctrl+Alt+V is used by another program; voice works with the controller or the icon.
Klavye kısayolu: => Keyboard shortcut:
Tepsi menüsündeki 'Ayarlar…' ile değiştirebilirsiniz. => You can change it with 'Settings…' in the tray menu.
Kısayollar başlatılamadı: => Could not start the shortcuts:
Cam arka planı: => Glass background:
Cam: => Glass:
Sesli komut kapalı: => Voice is off:
Cam efekti kapalı: => Glass effect is off:
A başlat   ·   X menü   · => A start   ·   X menu   ·
Y konuş   · => Y speak   ·
B kapat => B close
Aramak için yazın   ·   Enter başlat   ·   Esc kapat => Type to search   ·   Enter start   ·   Esc close
Oyunlar yükleniyor… => Loading games…
Liste yüklenemedi: => Could not load the list:
Oyun listesi yüklenemedi: => Could not load the game list:
Riot ön ısıtma: => Riot warm-up:
Kapatılamadı: => Could not close:
Kapatılamadı => Could not close
Başlatılamadı ({0}): {1} => Could not start ({0}): {1}
Başlatılamadı: {0}\n{1} => Could not start: {0}\n{1}
{0} başlatılıyor… => Starting {0}…
İş tamamlama hatası: => Job error:
Klasör sorusu: => Folder question:
Zamanlayıcı hatası: => Timer error:
Ekle: => Add:
Sil: => Delete:
Mikrofon: => Microphone:
Kısayollar: => Shortcuts:
Süz: => Filter:
Tuş: => Key:
Fare: => Mouse:
Tık: => Click:
Sağ tık: => Right click:
Menü: => Menu:
Sürükle-bırak: => Drag and drop:
Oyun dosyası seç => Choose a game file
Oyun dosyaları (*.exe; *.lnk; *.iso; *.cso; *.chd)|*.exe;*.lnk;*.iso;*.cso;*.chd|Tüm dosyalar (*.*)|*.* => Game files (*.exe; *.lnk; *.iso; *.cso; *.chd)|*.exe;*.lnk;*.iso;*.cso;*.chd|All files (*.*)|*.*
Oyun ekle => Add a game
Gözat: => Browse:
Masaüstünde eklenebilecek yeni kısayol yok. => No new shortcuts to add on the desktop.
{0} oyunu ekle => Add {0} games
Ekle => Add
Masaüstü listesi: => Desktop list:
Sesli yanıt: => Spoken reply:
İptal edildi => Cancelled
Açık oyun => Running game
{0} saniye içinde {1}   ·   İptal: Esc veya B => {1} in {0} seconds   ·   Cancel: Esc or B
kapatılıyor => Closing
başlatılıyor => Starting
Mikrofon yok => No microphone
Sesle başlatılacak oyun yok => No games to start by voice
Sesli komut: => Voice:
Mikrofon açılamadı => Could not open the microphone
Bağlı olduğunu ve Windows iznini denetleyin. => Check that it is connected and allowed in Windows.
Dinleme başladı; öndeki: => Listening started; in front:
Dinliyorum… => Listening…
Oyun kapatılıyor… => Closing the game…
Ses: '{0}' güven {1:N2}, ses düzeyi {2}/1000, bozulma {3}/1000, {4} => Heard: '{0}' confidence {1:N2}, level {2}/1000, clipping {3}/1000, {4}
Ses gelmiyor => No sound
Ayarlar'dan mikrofonu değiştirin. => Change the microphone in Settings.
Anlaşılamadı => Not understood
Mikrofon sesi çok yüksek, bozuluyor. Windows ses ayarından kısın. => The microphone is too loud and distorts. Turn it down in Windows sound settings.
Örnek: "Play {0}", "Close" => Example: "Play {0}", "Close"
Başlat => Start
Oyuna geç => Go to game
Oyunu kapat => Close game
Listeden sil => Remove from list
Vazgeç => Cancel
Yalnızca listeden kalkar; oyun dosyaları silinmez. => It only leaves the list; the game files are not deleted.
Listeden gizlenir; tepsi menüsündeki 'Gizlenenleri göster…' ile geri gelir. Oyun dosyaları silinmez. => It is hidden from the list; 'Show hidden games…' in the tray menu brings it back. The game files are not deleted.
{0} silinsin mi? => Remove {0}?
Sil => Remove
Geri getirmek istediğiniz oyunları seçin. => Select the games to restore.
Gizlenen oyunlar => Hidden games
Önce listeden bir oyun seçin. => Select a game in the list first.
{0} oyun geri getirildi. => {0} games restored.
Geri getir: => Restore:
Gizlenen oyunlar geri getirildi. => The hidden games were restored.
Değiştirmek için kısayolun üstüne tıklayın. Kolda düğmeler kısa süre birlikte basılı tutulur. => Click a shortcut to change it. On the controller, hold the buttons together briefly.
Oyun klasörünü seçin => Choose your games folder
Oyun klasörü okunuyor… => Reading the games folder…
Oyun klasörü kaldırıldı. => Games folder removed.
Oyun klasörünüz var mı? => Do you have a games folder?
Oyun klasörü: => Games folder:
Kapalı => Off
Klasör seç… => Choose folder…
Kullanılamıyor => Not available
Kaydedildi. => Saved.
Ayarlar => Settings
Yeni kısayola basın. Vazgeçmek için Esc. => Press the new shortcut. Esc to cancel.
Tuşlara basın… => Press the keys…
Oyun kolu bulunamadı. Kolu bağlayıp yeniden deneyin. => No controller found. Connect it and try again.
Koldaki düğmelere birlikte basıp bırakın. => Press the controller buttons together and release them.
Düğmelere basın… => Press the buttons…
Mikrofon seçimi: => Microphone choice:
Kısayol yakalama: => Shortcut capture:
Menü teması: => Menu theme:
Oyun listesini aç => Open the game list
Ekle… => Add…
Ayarlar… => Settings…
Gizlenenleri göster… => Show hidden games…
Windows ile başlat => Start with Windows
Çıkış => Exit
Menü/aç: => Menu/open:
Menü/ekle: => Menu/add:
Menü/kısayollar: => Menu/settings:
Menü/gizlenenler: => Menu/hidden:
Windows ile başlatma kapatıldı. => Start with Windows is off.
Windows ile başlatma açıldı. => Start with Windows is on.
Menü/otomatik başlat: => Menu/autostart:
Ayar değiştirilemedi: => Could not change the setting:
Menü/çıkış: => Menu/exit:
Tepsi modu yalnızca Windows'ta çalışır. => Tray mode only works on Windows.
STA daire kurulamadı; tepsi başlatılamıyor. => Could not get an STA thread; the tray cannot start.
Tepsi modu STA gerektirir (powershell.exe -STA). => Tray mode needs STA (powershell.exe -STA).
UI hatası: => UI error:
Simge yüklenemedi: => Could not load the icon:
Tepsi tıklaması: => Tray click:
Tepsi başladı. => Tray started.
Tepsi hatası: => Tray error:
Tepsi kapandı. => Tray closed.
Bilinmeyen seçenek: {0}\nYardımcı için: gaming --help => Unknown option: {0}\nFor help: gaming --help
Bu oyunu başlat? (e/h): => Start this game? (y/n):
Numara veya ad (q = çıkış): => Number or name (q = quit):
Açık => Running
Listeden sil (Del) => Remove from list (Del)
Sesle başlat (Ctrl+Alt+V basılı tutun) => Start by voice (hold Ctrl+Alt+V)
Kapat (Esc) => Close (Esc)
Eklemek için buraya bırakın => Drop here to add
Dosya yolu => File path
Gözat… => Browse…
Oyun adı (isteğe bağlı) => Game name (optional)
Masaüstündeki kısayollar (Ctrl ile birden çok seçilir) => Desktop shortcuts (Ctrl selects several)
İptal => Cancel
Geri getir => Restore
Kapat => Close
Oyunlarınızı tek bir klasörde tutuyorsanız seçin. İçindeki oyunlar listeye gelir; klasöre eklenen ve silinen oyunlara göre liste kendiliğinden değişir. => If you keep your games in one folder, choose it. The games in it appear in the list, and the list follows what you add to or delete from the folder.
Başka yerdeki oyunları her zaman elle ekleyebilirsiniz. Bu seçim Ayarlar'dan değişir. => You can always add games from other places by hand. Change this choice in Settings.
Yok, tek tek ekleyeceğim => No, I will add them one by one
Oyun klasörü => Games folder
Kaldır => Remove
Klavye => Keyboard
Devre dışı => Turn off
Oyun kolu => Controller
Mikrofon (değiştirmek için tıklayın) => Microphone (click to change)
Varsayılana dön => Reset to default
Tamam => Done
Boş bırakılırsa dosya adından alınır => Taken from the file name if left empty
gaming    Ara: => gaming    Search:
gaming --add "C:\Yol\oyun.exe" => gaming --add "C:\Path\game.exe"
'@
$script:English = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::Ordinal)
foreach ($line in ($script:EnglishText -split "\r?\n")) {
    $cut = $line.IndexOf(' => ')
    if ($cut -gt 0) { $script:English[$line.Substring(0, $cut).Replace('\n', "`n")] = $line.Substring($cut + 4).Replace('\n', "`n") }
}

# Dil ortam değişkeninde tutulur: arka plandaki işler de aynı anda değişir.
function L([string]$Text) {
    if ($env:GAMING_LANG -ne 'en') { return $Text }
    $key = $Text.Trim()
    $en = ''
    if (-not $key -or -not $script:English.TryGetValue($key, [ref]$en)) { return $Text }
    return $Text.Replace($key, $en)
}

function Get-WindowsLang {
    if ((Get-UICulture).TwoLetterISOLanguageName -eq 'tr' -or (Get-Culture).TwoLetterISOLanguageName -eq 'tr') { return 'tr' }
    return 'en'
}

# '' = Windows'un diline göre.
function Set-Lang([string]$Lang) {
    if ($Lang -ne 'tr' -and $Lang -ne 'en') { $Lang = Get-WindowsLang }
    $env:GAMING_LANG = $Lang
}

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
    if ($null -ne $Object.PSObject.Properties[$Name]) {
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
    if ($null -eq $cfg.PSObject.Properties['manual']) {
        $cfg | Add-Member -NotePropertyName manual -NotePropertyValue @()
    }
    if ($null -eq $cfg.PSObject.Properties['directExes']) {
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
        if (-not $got) { throw (L "playtime.json kilitlenemedi (zaman aşımı).") }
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
        # Boş nesnede .Properties.Name StrictMode altında hata verir; dizinleyici vermez.
        if ($null -ne $data.games.PSObject.Properties[$Key]) {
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
        $ErrorMessage.Value = ((L 'Yol bulunamadı: {0}') -f $Path)
        return $false
    }
    $item = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($item.PSIsContainer) {
        $ErrorMessage.Value = ((L 'Bir klasör değil, bir .exe / .lnk / .bat / .iso / .cso dosyası verin: {0}') -f $Path)
        return $false
    }
    $ext = $item.Extension.ToLowerInvariant()
    if (@('.exe', '.lnk', '.bat', '.iso', '.cso', '.chd') -notcontains $ext) {
        $ErrorMessage.Value = ((L 'Desteklenen uzantılar: .exe, .lnk, .bat, .iso, .cso, .chd (gelen: {0})') -f $ext)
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

# Manifestler yerinde güncellenince (indirme bitince) klasör tarihi değişmez; dosyalara da bakılır.
function Get-ManifestSignature([string]$Dir, [string]$Filter) {
    $files = @(Get-ChildItem -LiteralPath $Dir -Filter $Filter -File -ErrorAction SilentlyContinue)
    $max = 0L
    foreach ($f in $files) { $max = [Math]::Max($max, $f.LastWriteTimeUtc.Ticks) }
    return "$($files.Count)|$max"
}

function Get-DiscoverySignature($Config) {
    $parts = New-Object System.Collections.Generic.List[string]
    $steam = Get-SteamRoot
    if ($steam) {
        foreach ($sa in (Get-SteamLibraryPaths $steam.Root)) {
            if (Test-Path -LiteralPath $sa) {
                $dirItem = Get-Item -LiteralPath $sa
                $parts.Add("$sa|$($dirItem.LastWriteTimeUtc.Ticks)|$(Get-ManifestSignature $sa 'appmanifest_*.acf')") | Out-Null
                $vdf = Join-Path $sa 'libraryfolders.vdf'
                if (Test-Path -LiteralPath $vdf) {
                    $parts.Add("vdf|$((Get-Item -LiteralPath $vdf).LastWriteTimeUtc.Ticks)") | Out-Null
                }
            }
        }
    }
    $epicDir = Get-EpicManifestDir
    if ($epicDir) {
        $parts.Add("epic|$((Get-Item -LiteralPath $epicDir).LastWriteTimeUtc.Ticks)|$(Get-ManifestSignature $epicDir '*.item')") | Out-Null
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
    if ($cached -and $cached.PSObject.Properties.Name -contains 'signature' -and $cached.signature -eq $signature -and $null -ne $cached.PSObject.Properties['games'] -and $null -ne $cached.games) {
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
    $all += Get-FolderGames ([string](Get-NoteProperty $config 'gamesDir' '')) $all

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
        return ((L '{0} dk') -f $mins)
    }
    $hours = $Minutes / 60.0
    $roundedInt = [Math]::Round($hours)
    if ([Math]::Abs($hours - $roundedInt) -lt 0.05) {
        return ((L '{0} sa') -f $roundedInt)
    }
    $one = [Math]::Round($hours, 1)
    if ($one -eq [Math]::Floor($one)) {
        return ((L '{0} sa') -f $([int]$one))
    }
    $s = $one.ToString('0.0', [cultureinfo]::InvariantCulture)
    return ((L '{0} sa') -f $s)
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
        throw (L "Steam bulunamadı (kayıt defteri yolu yok). Steam kurulu mu?")
    }
    if (Test-SteamRunning) { return }
    Write-Info (L "Steam sessiz başlatılıyor...")
    Start-Process -FilePath $steam.Exe -ArgumentList '-silent' | Out-Null
    $deadline = (Get-Date).AddSeconds(30)
    while (-not (Test-SteamRunning)) {
        if ((Get-Date) -gt $deadline) {
            throw (L "Steam 30 saniye içinde başlamadı.")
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

# Start-Process dizi argümanlarını tırnaklamadan birleştirir; boşluklu yollar bölünmesin diye
# Windows kurallarına göre tek komut satırı metni üretir.
function Join-ProcessArguments([string[]]$Arguments) {
    $parts = foreach ($a in $Arguments) {
        if ($a -ne '' -and $a -notmatch '[\s"]') { $a; continue }
        $e = [regex]::Replace($a, '(\\*)"', '$1$1\"')
        $e = [regex]::Replace($e, '(\\+)$', '$1$1')
        '"' + $e + '"'
    }
    return (@($parts) -join ' ')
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

    Start-Process -FilePath $psExe -ArgumentList (Join-ProcessArguments $argList) -WindowStyle Hidden -WorkingDirectory $script:AppDataDir | Out-Null
}

# Windows uyumluluk ayarında "yönetici olarak çalıştır" işareti var mı?
function Test-RunAsAdminFlag([string]$Exe) {
    foreach ($root in 'HKCU:', 'HKLM:') {
        $k = Get-Item -LiteralPath "$root\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers" -ErrorAction SilentlyContinue
        if ($k -and [string]$k.GetValue($Exe) -match 'RUNASADMIN') { return $true }
    }
    return $false
}

# İşaretli oyunu yönetici yetkisi olmadan açar: yönetici oyunu öne getiremez, izleyemez ve kapatamayız.
# Windows ayarı değişmez. Oyun gerçekten yönetici isterse (hata 740) $false döner, eski yol kullanılır.
function Start-WithoutAdmin([string]$Exe) {
    $i = New-Object System.Diagnostics.ProcessStartInfo $Exe
    $i.UseShellExecute = $false
    $i.WorkingDirectory = [System.IO.Path]::GetDirectoryName($Exe)
    $i.EnvironmentVariables['__COMPAT_LAYER'] = 'RunAsInvoker'
    try { [void][System.Diagnostics.Process]::Start($i); return $true } catch { return $false }
}

function Start-GameProcess([string]$Path) {
    $wd = [System.IO.Path]::GetDirectoryName($Path)
    $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    if ($ext -eq '.exe' -and (Test-RunAsAdminFlag $Path) -and (Start-WithoutAdmin $Path)) { return }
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
        '_commonredist', '_redist', 'redist', 'redistributables', 'vcredist', 'directx', 'dotnet', '__installer',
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
    if ($Game.Source -in 'Manual', 'Folder') {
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
using System.Linq;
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

# Launcher'dan açılan tarayıcı veya başka bir oyun gizlenmesin: alt süreç ancak
# launcher'ın kendi klasöründeyse (ve bir Steam oyunu değilse) yardımcı sayılır.
function Test-LauncherHelperPath([string]$Path, [string[]]$RootDirs) {
    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -match '(?i)\\steamapps\\common\\') { return $false }
    foreach ($d in @($RootDirs)) {
        if ($d -and $Path.StartsWith($d, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Get-LauncherTreePids($Game) {
    $roots = @()
    $rootDirs = @()
    $procs = @()
    try { $procs = @(Get-Process -ErrorAction SilentlyContinue) } catch { return @() }
    foreach ($p in $procs) {
        try {
            if ($script:HideOnlyFamily -eq 'riot' -and -not (Test-RiotFamilyProcessName $p.ProcessName)) { continue }
            if (Test-IsHidableLauncherProcess $p $Game) {
                $roots += [int]$p.Id
                if ($p.Path) { $rootDirs += ([System.IO.Path]::GetDirectoryName($p.Path) + '\') }
            }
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
        if ($roots -notcontains $id -and -not (Test-LauncherHelperPath $(try { $proc.Path } catch { '' }) $rootDirs)) { continue }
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
        Start-Process -FilePath $psExe -ArgumentList (Join-ProcessArguments $argList) -WindowStyle Hidden | Out-Null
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
        throw (L "Riot Client bulunamadı (RiotClientServices.exe).")
    }
    $product = Get-NoteProperty $Game 'Product' $null
    if (-not $product) { $product = Get-NoteProperty $Game 'AppId' $null }
    if ([string]::IsNullOrWhiteSpace($product)) {
        throw (L "Riot ürün kimliği eksik.")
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
        throw ((L 'Dosya bulunamadı: {0}') -f $iso)
    }
    $exe = Resolve-PpssppForGame $Game
    if (-not $exe) {
        throw (L "PPSSPP bulunamadı (PPSSPPWindows64.exe). Kayıt defteri, PATH ve yaygın klasörlere bakıldı.")
    }
    & $Inform ((L "Başlatılıyor (PPSSPP): {0}") -f $Game.Name) 'ok'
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
        & $inform ((L "Başlatılıyor (doğrudan): {0}") -f $Game.Name) 'ok'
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
            & $inform ((L "Başlatılıyor: {0}") -f $Game.Name) 'ok'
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
            & $inform ((L "Başlatılıyor: {0}") -f $Game.Name) 'ok'
            Start-Process $uri | Out-Null
            # Rockstar titles (RDR2 / GTA V) use this Epic silent URI only. A separate
            # Rockstar Launcher.exe start showed the Rockstar Sign In window, so it is gone.
            # RDR2.exe / GTA5.exe are never started alone (see Get-BestDirectExe).
            Start-PlaytimeTracker $Game
            Start-LauncherHideJob $Game
            try { [void](Hide-LauncherWindows $Game) } catch { }
        }
        'Riot' {
            & $inform ((L "Başlatılıyor: {0}") -f $Game.Name) 'ok'
            Invoke-RiotLaunch $Game -NoBlock:$NoBlock
            Start-PlaytimeTracker $Game
            Start-LauncherHideJob $Game
            try { [void](Hide-LauncherWindows $Game) } catch { }
        }
        'PSP' {
            Invoke-PspLaunch $Game $inform
        }
        { $_ -in 'Manual', 'Folder' } {
            $path = $Game.Path
            if (-not (Test-Path -LiteralPath $path)) {
                throw ((L 'Dosya bulunamadı: {0}') -f $path)
            }
            if (Test-PspExtension $path) {
                Invoke-PspLaunch $Game $inform
                return
            }
            & $inform ((L "Başlatılıyor: {0}") -f $Game.Name) 'ok'
            Start-GameProcess $path
            Start-PlaytimeTracker $Game
            Start-LauncherHideJob $Game
            try { [void](Hide-LauncherWindows $Game) } catch { }
        }
        default {
            throw ((L 'Bilinmeyen kaynak: {0}') -f $($Game.Source))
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
    if ($env:GAMING_LANG -eq 'en') {
        @'
gaming — lists and starts PC games.

Usage:
  gaming                         Opens the game list (most played first)
  gaming --add "<path>"          Adds a game by hand (.exe / .lnk / .bat / .iso / .cso / .chd)
  gaming --add C:\Games\Game 2\game.exe   A path with spaces also works without quotes (joined up to the next -- flag)
  gaming --add "<path>" --name "Name"
  gaming --hidden                Shows automatic games hidden (removed) from the list
  gaming --unhide <number|name|all>   Restores a hidden game
  gaming --tray                  Runs the tray app in this window (normally it starts hidden with Windows)
  gaming --remove <name|number>  Removes a game added by hand
  gaming --direct <name> "<exe>" Saves a direct exe (Steam / Epic / Riot / by hand)
  gaming --help                  Shows this help

Tray: click the icon at the bottom right to open the list; right-click it for Add…, Show hidden games…, Settings…, Start with Windows and Exit.

Shortcuts (while the tray runs): Ctrl+Alt+G, or View+Menu on a controller, opens the list. Change them in Settings… in the tray menu.
The main games folder and the language are set there too; the games in the folder appear in the list and leave it by themselves.
Controller: d-pad/left stick select, A start (or go to the running game), X menu (start / remove), hold Y and speak, B close, LB/RB scroll fast.
Voice: with Ctrl+Alt+V, or View+Y on a controller, say "Play Sekiro", "Launch Sekiro", "Close Sekiro" or "Close" (English recognition, offline).

List: ↑↓ select, Enter start, type to filter, D or Tab choose exe, q/Esc quit.
Where possible the game's exe is started directly (the launcher is skipped). Launcher windows are hidden; the game stays visible.
The list stays open after a game starts, so you can start another. Quit: q or Esc.
This does not bypass DRM.

To install or uninstall, see README.md or install.ps1 / uninstall.ps1.

Data: %APPDATA%\gaming  (config.json, playtime.json, cache.json, tray.log)
'@ | Write-Host
        return
    }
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

Tepsi: sağ alttaki simgeye tıklayınca liste açılır; sağ tık menüsünde Ekle…, Gizlenenleri göster…, Ayarlar…, Windows ile başlat, Çıkış var.

Kısayollar (tepsi açıkken): Ctrl+Alt+G veya oyun kolunda View+Menu listeyi açar. Tepsi menüsündeki Ayarlar… ile değişir.
Ana oyun klasörü ve dil de oradan seçilir; içindeki oyunlar listeye kendiliğinden gelir ve gider.
Kolda: yön tuşu/sol çubuk seç, A başlat (açıksa oyuna geç), X menü (başlat / sil), Y basılı tut ve konuş, B kapat, LB/RB hızlı kaydır.
Sesle: Ctrl+Alt+V veya kolda View+Y ile "Play Sekiro", "Launch Sekiro", "Close Sekiro", "Close" deyin (İngilizce tanıma, çevrimdışı).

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
    $Games = @($Games | Where-Object { $null -ne $_ })
    $pool = $Games
    if ($ManualOnly) { $pool = @($Games | Where-Object { $_.Source -eq 'Manual' }) }

    if ($Token -match '^\d+$') {
        $n = [int]$Token
        if ($n -ge 1 -and $n -le $Games.Count) {
            $g = $Games[$n - 1]
            if ($ManualOnly -and $g.Source -ne 'Manual') {
                return New-ResolveResult $null ((L "#{0} ({1}) elle eklenen bir oyun değil; Steam/Epic/Riot kayıtları buradan silinmez.") -f $n, $g.Name)
            }
            return New-ResolveResult $g $null
        }
        return New-ResolveResult $null ((L 'Listedeki numara geçersiz: {0}') -f $Token)
    }

    $exact = @($pool | Where-Object { $_.Name -eq $Token })
    if ($exact.Count -eq 1) { return New-ResolveResult $exact[0] $null }
    if ($exact.Count -gt 1) { return New-ResolveResult $null ((L 'Birden fazla tam eşleşme: ''{0}''') -f $Token) }

    $ci = @($pool | Where-Object { $_.Name -ieq $Token })
    if ($ci.Count -eq 1) { return New-ResolveResult $ci[0] $null }

    $part = @($pool | Where-Object { $_.Name -like "*$Token*" })
    if ($part.Count -eq 1) { return New-ResolveResult $part[0] $null }
    if ($part.Count -gt 1) {
        $names = ($part | ForEach-Object { $_.Name }) -join ', '
        return New-ResolveResult $null ((L 'Birden fazla eşleşme: {0}. Daha net bir ad yazın.') -f $names)
    }
    return New-ResolveResult $null ((L 'Oyun bulunamadı: {0}') -f $Token)
}

function Invoke-RemoveGame([string]$Token) {
    if ([string]::IsNullOrWhiteSpace($Token)) {
        throw (L "--remove için bir ad veya numara gerekir. Örnek: gaming --remove `"Oyun Adı`"")
    }
    $games = Sort-GamesByPlaytime (Add-PlaytimeToGames (Get-VisibleGames))
    $resolved = Resolve-GameByToken $games $Token -ManualOnly
    if ($resolved.Error) { throw $resolved.Error }
    $game = $resolved.Game
    [void](Remove-ManualGameByName ([string]$game.Name))
    Write-Ok ((L "Silindi: {0}") -f $game.Name)
}

function Invoke-SetDirect([string]$Token, [string]$ExePath) {
    if ([string]::IsNullOrWhiteSpace($Token) -or [string]::IsNullOrWhiteSpace($ExePath)) {
        throw (L "Kullanım: gaming --direct <ad> `"<exe yolu>`"")
    }
    $full = $ExePath
    try { $full = [System.IO.Path]::GetFullPath($ExePath) } catch { }
    if (-not (Test-Path -LiteralPath $full)) { throw ((L 'Exe bulunamadı: {0}') -f $full) }
    $item = Get-Item -LiteralPath $full
    if ($item.Extension -notmatch '^\.exe$') {
        throw ((L 'Doğrudan başlatma için bir .exe verin (gelen: {0}).') -f $($item.Extension))
    }

    $games = Sort-GamesByPlaytime (Add-PlaytimeToGames (Get-VisibleGames))
    $resolved = Resolve-GameByToken $games $Token
    if ($resolved.Error) { throw $resolved.Error }
    $game = $resolved.Game
    $config = Get-Config
    Set-DirectExe $config $game.Key $full
    Write-Ok ((L "Doğrudan exe kaydedildi: {0}") -f $game.Name)
    Write-Host "  $full" -ForegroundColor DarkGray
    Write-WarnMsg (L "Bazı oyunlar Steam / Epic / yayıncı başlatıcısı olmadan çalışmaz. Bu bir DRM aşımı değildir; oyun izin veriyorsa exe doğrudan açılır.")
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
        'Folder' { return 'Magenta' }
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
    if ($RunningMap.ContainsKey($key) -and $RunningMap[$key]) { return (L ' ● açık') }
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
        Write-WarnMsg (L "Hiç oyun bulunamadı.")
        Write-Host (L "Steam, Epic veya Riot kütüphanesi taranır. Elle eklemek için:")
        Write-Host (L '  gaming --add "C:\Yol\oyun.exe"') -ForegroundColor Cyan
        return
    }
    $layout = Get-ListLayout $Games
    $pad = '   '
    $header = ("{0}{1}  {2}  {3}  {4}" -f $pad, ('#'.PadLeft($layout.IdxW)), (L 'Oyun').PadRight($layout.NameW), (L 'Kaynak').PadRight($layout.SrcW), (L 'Süre'))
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
            Write-ErrMsg (L "Bu oyun için kurulum klasörü bulunamadı.")
            return $false
        }

        $cands = @(Get-InstallExeCandidates $install)
        $current = Get-NoteProperty $Game 'DirectExe' $null
        $recommended = Get-KnownDirectExe $install $Game.Name
        if (-not $recommended) { $recommended = Find-HeuristicMainExe $install $Game.Name }

        Write-Host ''
        Write-Host ((L "Exe seç: {0}") -f $Game.Name) -ForegroundColor Cyan
        Write-Host (L "  0  (varsayılan — kaydı sıfırla, otomatik yol)") -ForegroundColor DarkGray
        $i = 1
        $paths = @()
        foreach ($c in @($cands | Sort-Object Launcher, @{Expression='Length'; Descending=$true})) {
            $mark = ''
            if ($current -and $c.Path -ieq $current) { $mark = (L ' [kayıtlı]') }
            elseif ($recommended -and $c.Path -ieq $recommended) { $mark = (L ' [önerilen]') }
            $mb = [Math]::Round($c.Length / 1MB, 1)
            Write-Host ("  {0}  {1}  ({2} MB){3}" -f $i, $c.Rel, $mb, $mark)
            $paths += $c.Path
            $i++
        }
        if ($paths.Count -eq 0) {
            Write-WarnMsg (L "Klasörde uygun bir .exe bulunamadı.")
            return $false
        }
        Write-Host -NoNewline (L "Numara (Enter = iptal, 0 = sıfırla): ") -ForegroundColor Cyan
        $line = [Console]::ReadLine()
        if ($null -eq $line -or $line.Trim() -eq '') { return $false }
        $t = $line.Trim()
        if ($t -match '^(q|esc|iptal)$') { return $false }
        if ($t -eq '0' -or $t -match '^(r|reset|sifir|sıfır)') {
            $config = Get-Config
            Clear-DirectExe $config $Game.Key
            $Game.DirectExe = $null
            Write-Ok (L "Doğrudan exe kaydı silindi; otomatik yol kullanılacak.")
            return $true
        }
        if ($t -match '^\d+$') {
            $n = [int]$t
            if ($n -ge 1 -and $n -le $paths.Count) {
                $config = Get-Config
                Set-DirectExe $config $Game.Key $paths[$n - 1]
                $Game.DirectExe = $paths[$n - 1]
                Write-Ok ((L "Doğrudan exe: {0}") -f $paths[$n - 1])
                return $true
            }
        }
        Write-ErrMsg (L "Geçersiz seçim.")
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
    if (-not $foot) { $foot = (L 'Esc: listeye dön') }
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
            ((L '  {0} Launcher gizli başlatılıyor…') -f [char]0x25B8),
            ((L '  {0} Oyun yükleniyor… {1} sn') -f [char]0x25B8, $elapsed)
        )
        if (Test-GameProcessRunning $Game) {
            $lines = @(
                ((L '  {0} Launcher gizlendi') -f [char]0x2714),
                ((L '  {0} Oyun açıldı') -f [char]0x2714)
            )
            Write-ProgressScreen $Game.Name $lines (L 'Listeye dönülüyor…')
            try { [void](Hide-LauncherWindows $Game) } catch { }
            Start-Sleep -Milliseconds 800
            return
        }
        if ($elapsed -ge $timeoutSec) {
            $lines = @(
                ((L '  {0} Launcher gizli başlatıldı') -f [char]0x25B8),
                ((L '  Zaman aşımı: oyun süreci henüz görünmedi ({0} sn). Listeye dönülüyor.') -f $elapsed)
            )
            $product = [string](Get-NoteProperty $Game 'Product' '')
            $src = ''
            try { $src = [string]$Game.Source } catch { $src = '' }
            if ($src -eq 'Riot' -and $product -eq 'league_of_legends') {
                $lines += @(
                    (L '  İpucu: Riot Client içinde «Oturumu açık tut» açık olmalı.'),
                    (L '  Oturum kapalıysa sadece Riot Client açılır; oyunu başlatmaz.')
                )
            }
            Write-ProgressScreen $Game.Name $lines (L 'Oyun birazdan açılabilir; listeye dönebilirsiniz.')
            Start-Sleep -Milliseconds 2200
            return
        }
        Write-ProgressScreen $Game.Name $lines (L 'Esc: listeye dön')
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
    Write-Host (L "Numara veya ad, d <no> = exe seç, q = çıkış") -ForegroundColor DarkGray
    $view = $all
    while ($true) {
        Write-Host -NoNewline (L "Seçim: ") -ForegroundColor Cyan
        $line = [Console]::ReadLine()
        if ($null -eq $line) { return }
        $token = $line.Trim()
        if ($token -eq '') { continue }
        if ($token -match '^(q|quit|exit|çık|cikis)$') { return }
        if ($token -match '^(d|exe)\s+(.+)$' -or $token -eq 'd' -or $token -eq 'D') {
            $rest = $null
            if ($token -match '^(d|exe)\s+(.+)$') { $rest = $Matches[2] }
            if (-not $rest) {
                Write-Host -NoNewline (L "Hangi oyun (numara veya ad): ") -ForegroundColor Cyan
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
                    Write-Host ((L "{0} sonuç:") -f $filtered.Count) -ForegroundColor DarkGray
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
            Write-Host (L "Listeye dönüldü. Başka bir oyun seçebilirsiniz (q = çıkış).") -ForegroundColor DarkGray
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

            $header = (L 'gaming    Ara: ')
            if ($filter) { $header = (L 'gaming    Ara: ') + $filter }
            $colHead = '   {0}  {1}  {2}  {3}' -f ('#'.PadLeft($layout.IdxW)), (L 'Oyun').PadRight($layout.NameW), (L 'Kaynak').PadRight($layout.SrcW), (L 'Süre')
            $rule = New-Object string('-', [Math]::Min($width - 1, 60))
            $footer = (L '↑↓ seç   Enter başlat   yazarak süz   D/Tab exe   q/Esc çıkış')
            $selPrefix = Get-SelectedRowPrefix $true

            if ($needFull) {
                $sb = New-Object System.Text.StringBuilder
                Append-AnsiLineTo $sb 1 $header ($script:Esc + '[1;36m') $width
                Append-AnsiLineTo $sb 2 $colHead ($script:Esc + '[90m') $width
                Append-AnsiLineTo $sb 3 $rule ($script:Esc + '[90m') $width
                if ($view.Count -eq 0) {
                    Append-AnsiLineTo $sb $listTop (L '   (eşleşme yok)') ($script:Esc + '[90m') $width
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
    Write-Info (L "Oyunlar yükleniyor...")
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
            Write-WarnMsg (L "Etkileşimli liste kullanılamadı; klasik moda geçiliyor.")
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
# --- v6.2: kısayol / klasörden ana exe bulma ---------------------------------------

function Find-MainExeInFolder([string]$Dir, [string]$Name) {
    if (-not $Name) { $Name = [System.IO.Path]::GetFileName($Dir.TrimEnd('\', '/')) }
    $hit = Find-HeuristicMainExe $Dir $Name
    if ($hit) { return $hit }
    $big = @(Get-InstallExeCandidates $Dir | Where-Object { -not $_.Launcher } | Sort-Object Length -Descending)
    if ($big.Count -gt 0) { return $big[0].Path }
    return $null
}

# Kısayol, klasör veya dosyadan eklenecek asıl yolu bulur: { Path; Name; Error }.
# Parametreli kısayol olduğu gibi kalır: hedef exe tek başına aynı oyunu açmayabilir.
function Resolve-GameFile([string]$Path) {
    $r = [pscustomobject]@{ Path = $Path; Name = ''; Error = '' }
    if ([string]::IsNullOrWhiteSpace($Path)) { return $r }
    $ext = [System.IO.Path]::GetExtension($Path)
    $target = $Path
    if ($ext -ieq '.url' -and (Test-FileExistsSafe $Path)) {
        $r.Error = (L 'İnternet kısayolu eklenemez. Kurulu Steam ve Epic oyunları listeye kendiliğinden gelir.')
        return $r
    }
    if ($ext -ieq '.lnk' -and (Test-FileExistsSafe $Path)) {
        $r.Name = ([System.IO.Path]::GetFileNameWithoutExtension($Path) -replace '(?i)\s*-\s*(Kısayol|Shortcut)(\s*\(\d+\))?$', '').Trim()
        $sc = $null
        try { $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($Path) } catch { return $r }
        $target = [string]$sc.TargetPath
        if (-not $target) { $r.Error = (L 'Bu kısayol bir oyun dosyasını göstermiyor.'); return $r }
        if (-not (Test-Path -LiteralPath $target)) { $r.Error = ((L 'Kısayolun hedefi bulunamadı: {0}') -f $target); return $r }
        if ($sc.Arguments) { return $r }
    }
    if (Test-Path -LiteralPath $target -PathType Container) {
        if (-not $r.Name) { $r.Name = [System.IO.Path]::GetFileName($target.TrimEnd('\', '/')) }
        $main = Find-MainExeInFolder $target $r.Name
        if (-not $main) { $r.Error = (L 'Bu klasörde oyun dosyası (.exe) bulunamadı.'); return $r }
        $r.Path = $main
        return $r
    }
    if ($ext -ieq '.lnk') {
        # Kısayol launcher'ı gösteriyorsa yanındaki asıl oyunu seç.
        if ($target -match '\.exe$' -and (Test-LauncherishExeName ([System.IO.Path]::GetFileNameWithoutExtension($target)))) {
            $main = Find-HeuristicMainExe ([System.IO.Path]::GetDirectoryName($target)) $r.Name
            if ($main) { $target = $main }
        }
        $r.Path = $target
    }
    return $r
}

# --- v6.2: ana oyun klasörü -------------------------------------------------------
# config.json "gamesDir": yok = henüz sorulmadı, '' = kullanıcı istemedi, yol = izlenen klasör.
# İçindeki her klasör, .exe ve kısayol bir oyundur. Liste her yüklenişte klasörün o anki haline uyar.

function Test-GamesDirAsked { return ($null -ne (Get-Config).PSObject.Properties['gamesDir']) }
function Get-GamesDir { return [string](Get-NoteProperty (Get-Config) 'gamesDir' '') }

function Save-GamesDir([string]$Dir) {
    $c = Get-Config
    $c | Add-Member -NotePropertyName gamesDir -NotePropertyValue $Dir -Force
    Save-Config $c
}

# Seçilemeyecek klasörler için neden; uygunsa ''.
function Get-GamesDirProblem([string]$Dir) {
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return (L 'Klasör bulunamadı.') }
    $d = $Dir.TrimEnd('\')
    $bad = @($env:SystemDrive, $env:USERPROFILE, $env:ProgramFiles, ${env:ProgramFiles(x86)}, [Environment]::GetFolderPath('Desktop')) | Where-Object { $_ }
    if ($bad -contains $d -or "$d\".StartsWith($env:WINDIR + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
        return (L 'Bu klasörde oyun olmayan çok sayıda program var. Yalnızca oyunların bulunduğu bir klasör seçin.')
    }
    return ''
}

function Get-DirectGameExes([string]$Dir) {
    return @(Get-ChildItem -LiteralPath $Dir -File -Filter '*.exe' -ErrorAction SilentlyContinue | Where-Object { -not (Test-NonGameExeName $_.BaseName) })
}

function Get-GameSubDirs([string]$Dir) {
    return @(Get-ChildItem -LiteralPath $Dir -Directory -ErrorAction SilentlyContinue |
        Where-Object { -not (Test-IgnoredScanDir $_.Name) -and $_.Name -notmatch '(?i)^(bin|binaries|engine|win32|win64|x86|x64|\$.*)$' })
}

# Klasördeki oyun adayları: { Dir | File }. Exe'si olmayıp içinde birden çok oyun klasörü
# veya kısayol bulunan alt klasör (ör. "Aksiyon") gruptur; içindekiler ayrı ayrı alınır.
function Get-FolderEntries([string]$Root, [int]$Depth = 0) {
    $out = @()
    # Klasörün kendisi tek bir oyunsa bölme.
    $exes = @(Get-DirectGameExes $Root)
    if ($exes.Count -gt 0) {
        foreach ($m in 'UnityPlayer.dll', 'steam_api.dll', 'steam_api64.dll', 'Engine') {
            if (Test-Path -LiteralPath (Join-Path $Root $m)) { return @([pscustomobject]@{ Dir = $Root; File = '' }) }
        }
    }
    foreach ($f in $exes) { $out += [pscustomobject]@{ Dir = ''; File = $f.FullName } }
    foreach ($f in @(Get-ChildItem -LiteralPath $Root -File -Filter '*.lnk' -ErrorAction SilentlyContinue)) { $out += [pscustomobject]@{ Dir = ''; File = $f.FullName } }
    foreach ($d in @(Get-GameSubDirs $Root)) {
        $group = $false
        if ($Depth -lt 2 -and @(Get-DirectGameExes $d.FullName).Count -eq 0) {
            $games = @(Get-GameSubDirs $d.FullName | Where-Object { @(Get-DirectGameExes $_.FullName).Count -gt 0 })
            $links = @(Get-ChildItem -LiteralPath $d.FullName -File -Filter '*.lnk' -ErrorAction SilentlyContinue)
            $group = ($games.Count -ge 2 -or $links.Count -gt 0)
        }
        if ($group) { $out += @(Get-FolderEntries $d.FullName ($Depth + 1)) } else { $out += [pscustomobject]@{ Dir = $d.FullName; File = '' } }
    }
    return $out
}

# Oyun klasörünün asıl exe'si. Klasör değişmedikçe önbellekten gelir; yeni kopyalanan veya
# exe'si bulunamayan klasör arada bir yeniden aranır.
function Get-CachedMainExe([string]$Dir, $Cache) {
    $now = [datetime]::UtcNow
    $last = [System.IO.Directory]::GetLastWriteTimeUtc($Dir)
    $subs = @(Get-ChildItem -LiteralPath $Dir -Directory -ErrorAction SilentlyContinue)
    foreach ($s in $subs) { if ($s.LastWriteTimeUtc -gt $last) { $last = $s.LastWriteTimeUtc } }
    $stamp = "$($subs.Count)|$($last.Ticks)"
    $c = $Cache.Map[$Dir]
    if ($null -ne $c) {
        $age = ($now - [datetime]::new([long]$c.at, 'Utc')).TotalSeconds
        $settled = ([datetime]::new([long]$c.at, 'Utc') - $last).TotalMinutes -gt 10
        $limit = if (-not $settled) { 15 } elseif ($c.exe) { [double]::MaxValue } else { 300 }
        if ($c.stamp -eq $stamp -and $age -ge 0 -and $age -lt $limit -and (-not $c.exe -or (Test-FileExistsSafe $c.exe))) { return [string]$c.exe }
    }
    $exe = [string](Find-MainExeInFolder $Dir '')
    $Cache.Map[$Dir] = [pscustomobject]@{ dir = $Dir; stamp = $stamp; at = $now.Ticks; exe = $exe }
    $Cache.Dirty = $true
    return $exe
}

# İki kayıt aynı oyun mu: aynı exe veya biri diğerinin klasöründe.
function Test-SameFolderGame($FolderGame, $Other) {
    $dir = [string]$FolderGame.FolderDir
    foreach ($n in 'Exe', 'Path', 'InstallDir') {
        $p = [string](Get-NoteProperty $Other $n '')
        if (-not $p) { continue }
        if ($p -ieq [string]$FolderGame.Exe) { return $true }
        if ($dir -and "$($p.TrimEnd('\'))\".StartsWith("$dir\", [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# $Known: başka yoldan zaten listede olan oyunlar; onlar ikinci kez eklenmez.
function Get-FolderGames([string]$Root, $Known = @()) {
    if (-not $Root -or -not (Test-Path -LiteralPath $Root -PathType Container)) { return @() }
    $Root = $Root.TrimEnd('\')
    if ($Root.EndsWith(':')) { $Root += '\' }
    $path = Join-Path $script:AppDataDir 'folder-cache.json'
    $cache = @{ Map = @{}; Dirty = $false }
    $saved = Read-JsonFile $path
    foreach ($e in @(Get-NoteProperty $saved 'dirs' @())) { if ($null -ne $e) { $cache.Map[[string]$e.dir] = $e } }
    $out = @(); $used = @{}
    foreach ($e in @(Get-FolderEntries $Root)) {
        $launch = ''; $name = ''
        if ($e.Dir) {
            $launch = Get-CachedMainExe $e.Dir $cache
            $name = [System.IO.Path]::GetFileName($e.Dir.TrimEnd('\')) -replace '_', ' '
        } else {
            $r = Resolve-GameFile $e.File
            if ($r.Error) { continue }
            $launch = $r.Path; $name = $r.Name
            if (-not $name) { $name = Get-DefaultGameNameFromPath $launch }
        }
        if (-not $launch) { continue }
        $exe = Resolve-ShortcutTarget $launch
        if ($exe -notmatch '(?i)\.(exe|bat)$' -or $exe.StartsWith($env:WINDIR + '\', [System.StringComparison]::OrdinalIgnoreCase) -or
            (Test-NonGameExeName ([System.IO.Path]::GetFileNameWithoutExtension($exe)))) { continue }
        if ($used.ContainsKey($exe)) { continue }
        $src = if ($e.Dir) { $e.Dir } else { $e.File }
        $g = [pscustomobject]@{
            Key        = 'folder:' + $src.Substring([Math]::Min($src.Length, $Root.Length)).TrimStart('\')
            Name       = $name
            Source     = 'Folder'
            AppId      = $null
            Exe        = $exe
            InstallDir = [System.IO.Path]::GetDirectoryName($exe)
            Path       = $launch
            FolderDir  = [string]$e.Dir
        }
        if ($e.Dir) { $g.InstallDir = $e.Dir }
        if ($g.Key -eq 'folder:') { $g.Key += $name }
        if (@($Known | Where-Object { Test-SameFolderGame $g $_ }).Count -gt 0) { continue }
        # Kısayol, aynı klasördeki bir oyunu gösteriyorsa tek kayıt kalsın.
        if (@($out | Where-Object { (Test-SameFolderGame $_ $g) -or (Test-SameFolderGame $g $_) }).Count -gt 0) { continue }
        $used[$exe] = $true
        $out += $g
    }
    if ($cache.Dirty) {
        try { Write-JsonFile $path ([pscustomobject]@{ dirs = @($cache.Map.Values | Where-Object { Test-Path -LiteralPath $_.dir }) }) } catch { }
    }
    return $out
}

# Bırakılan klasörde birden çok oyun varsa her birinin klasörünü/dosyasını verir.
function Expand-GameFolder([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return @($Path) }
    # Kendi exe'si olan klasör tek oyundur; içinde en az iki oyun klasörü daha varsa değildir.
    if (@(Get-DirectGameExes $Path).Count -gt 0 -and
        @(Get-GameSubDirs $Path | Where-Object { @(Get-DirectGameExes $_.FullName).Count -gt 0 }).Count -lt 2) { return @($Path) }
    $g = @(Get-FolderGames $Path)
    if ($g.Count -lt 2) { return @($Path) }
    return @($g | ForEach-Object { if ($_.FolderDir) { $_.FolderDir } else { $_.Path } })
}

function Test-LooksLikeGame([string]$Exe) {
    if ($Exe -match '(?i)\\(games?|oyunlar?|steamapps)\\') { return $true }
    $dir = [System.IO.Path]::GetDirectoryName($Exe)
    foreach ($f in @('UnityPlayer.dll', 'steam_api.dll', 'steam_api64.dll', 'Engine\Binaries')) {
        if (Test-Path -LiteralPath (Join-Path $dir $f)) { return $true }
    }
    return $false
}

# Masaüstündeki (kullanıcı + ortak) eklenebilir kısayollar; oyuna benzeyenler önce, zaten ekli olanlar hariç.
function Get-DesktopShortcuts([string[]]$Dirs = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory'))) {
    $have = @((Get-Config).manual | ForEach-Object { [string]$_.path })
    $out = @()
    foreach ($d in $Dirs) {
        if (-not $d -or -not (Test-Path -LiteralPath $d)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue)) {
            if ($f.Extension -notin '.lnk', '.exe') { continue }
            $g = Resolve-GameFile $f.FullName
            if ($g.Error) { continue }
            $exe = Resolve-ShortcutTarget $g.Path
            if ($exe -notmatch '\.(exe|bat|iso|cso|chd)$' -or $exe.StartsWith($env:WINDIR + '\', [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            if ([System.IO.Path]::GetFileName($exe) -match '(?i)^(unins|setup|install)') { continue }
            if ($have -contains $g.Path) { continue }
            $n = $g.Name
            if (-not $n) { $n = $f.BaseName }
            $out += [pscustomobject]@{ Name = $n; File = $f.FullName; Target = $exe; Game = [bool](Test-LooksLikeGame $exe) }
        }
    }
    return @($out | Sort-Object @{ Expression = 'Game'; Descending = $true }, Name)
}

function Add-GameFromPath([string]$Path, [string]$Name) {
    $mk = {
        param([bool]$Ok, [string]$Status, [string]$Message, [string]$GameName, [string]$FullPath, [string]$Existing)
        return [pscustomobject]@{ Ok = $Ok; Status = $Status; Message = $Message; Name = $GameName; Path = $FullPath; ExistingName = $Existing }
    }
    $full = Resolve-UserPath $Path
    if ([string]::IsNullOrWhiteSpace($full)) {
        return (& $mk $false 'invalid' (L 'Dosya yolu boş.') '' '' '')
    }
    try { $full = [System.IO.Path]::GetFullPath($full) } catch { }
    $src = Resolve-GameFile $full
    if ($src.Error) { return (& $mk $false 'invalid' $src.Error '' $full '') }
    $full = $src.Path
    if ([string]::IsNullOrWhiteSpace($Name)) { $Name = $src.Name }
    $err = $null
    if (-not (Test-SupportedLaunchPath $full ([ref]$err))) {
        return (& $mk $false 'invalid' ([string]$err) '' $full '')
    }

    if ([string]::IsNullOrWhiteSpace($Name)) {
        $Name = Get-DefaultGameNameFromPath $full
    }
    $Name = ([string]$Name).Trim()
    if ([string]::IsNullOrWhiteSpace($Name)) {
        return (& $mk $false 'invalid' (L 'Oyun adı boş olamaz.') '' $full '')
    }

    $config = Get-Config
    $manual = @($config.manual)
    foreach ($item in $manual) {
        if ([string]$item.name -eq $Name) {
            return (& $mk $false 'duplicate-name' ((L "Bu ad zaten kayıtlı: {0}.") -f $Name) $Name $full ([string]$item.name))
        }
        if ([string]$item.path -ieq $full) {
            return (& $mk $false 'duplicate-path' ((L "Bu yol zaten kayıtlı ({0}).") -f $item.name) $Name $full ([string]$item.name))
        }
    }
    $entry = [pscustomobject]@{ name = $Name; path = $full }
    $config.manual = @($manual + $entry)
    Save-Config $config
    return (& $mk $true 'added' ((L "Eklendi: {0}") -f $Name) $Name $full '')
}

# Ekle penceresindeki canlı geri bildirim (yazdıkça çağrılır).
function Test-AddPathStatus([string]$Text) {
    $p = Resolve-UserPath $Text
    if ([string]::IsNullOrWhiteSpace($p)) {
        return [pscustomobject]@{ Ok = $false; State = 'empty'; Message = ''; Path = '' }
    }
    $src = Resolve-GameFile $p
    if ($src.Error) { return [pscustomobject]@{ Ok = $false; State = 'unsupported'; Message = ('✗ ' + $src.Error); Path = $p } }
    if (-not (Test-FileExistsSafe $src.Path)) {
        return [pscustomobject]@{ Ok = $false; State = 'missing'; Message = (L '✗ Yol bulunamadı'); Path = $p }
    }
    $found = (L '✓ Dosya bulundu')
    if ($src.Path -ine $p) { $found = (L '✓ Ana dosya: ') + $src.Path }
    $name = $src.Name
    $p = $src.Path
    if (-not $name) { $name = Get-DefaultGameNameFromPath $p }
    $err = $null
    if (-not (Test-SupportedLaunchPath $p ([ref]$err))) {
        return [pscustomobject]@{ Ok = $false; State = 'unsupported'; Message = (L '✗ Desteklenmeyen dosya türü (.exe .lnk .iso .cso .chd)'); Path = $p }
    }
    return [pscustomobject]@{ Ok = $true; State = 'ok'; Message = $found; Path = $p; Name = $name }
}

function Invoke-AddGame([string]$Path, [string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw (L "--add için bir yol gerekir. Örnek: gaming --add `"C:\Games\oyun.exe`"")
    }
    $r = Add-GameFromPath $Path $Name
    if ($r.Status -eq 'duplicate-path') {
        Write-WarnMsg ((L "Bu yol zaten kayıtlı ({0}).") -f $r.ExistingName)
        return
    }
    if ($r.Status -eq 'duplicate-name') {
        throw ((L "{0} Farklı bir ad için --name kullanın veya önce --remove ile silin.") -f $r.Message)
    }
    if (-not $r.Ok) { throw $r.Message }
    Write-Ok $r.Message
    Write-Host "  $($r.Path)" -ForegroundColor DarkGray
    if ((Test-PspExtension $r.Path) -and -not (Find-PpssppExe)) {
        Write-WarnMsg (L "PPSSPP bulunamadı; bu oyun PPSSPP kurulunca açılır.")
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
    $Games = @($Games | Where-Object { $null -ne $_ })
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
        # Oyun ana klasörde de duruyorsa silinince oradan geri gelmesin.
        foreach ($g in @(Get-FolderGames (Get-GamesDir) | Where-Object { Test-SameFolderGame $_ $Game })) { [void](Add-HiddenGame $g) }
        return [pscustomobject]@{ Ok = $true; Mode = 'removed'; Name = $name; Message = ((L "Silindi: {0}") -f $name) }
    }
    if (Add-HiddenGame $Game) {
        return [pscustomobject]@{ Ok = $true; Mode = 'hidden'; Name = $name; Message = ((L "Listeden gizlendi: {0}") -f $name) }
    }
    return [pscustomobject]@{ Ok = $false; Mode = 'none'; Name = $name; Message = ((L "Gizlenemedi: {0}") -f $name) }
}

# --unhide için: numara (gizli listedeki sıra), tam/kısmi ad, ya da hepsi.
function Resolve-HiddenToken($List, [string]$Token) {
    $items = @($List)
    $t = ([string]$Token).Trim()
    if ($t -match '^(hepsi|hepsini|all|\*)$') { return $items }
    if ($t -match '^\d+$') {
        $n = [int]$t
        if ($n -ge 1 -and $n -le $items.Count) { return @($items[$n - 1]) }
        throw ((L 'Gizli listedeki numara geçersiz: {0}') -f $t)
    }
    $exact = @($items | Where-Object { [string]$_.name -ieq $t })
    if ($exact.Count -eq 1) { return $exact }
    $part = @($items | Where-Object { ([string]$_.name).IndexOf($t, [System.StringComparison]::CurrentCultureIgnoreCase) -ge 0 })
    if ($part.Count -eq 1) { return $part }
    if ($part.Count -gt 1) { throw ((L "Birden fazla eşleşme: {0}. Daha net bir ad yazın.") -f (($part | ForEach-Object { $_.name }) -join ', ')) }
    throw ((L 'Gizli listede bulunamadı: {0}') -f $t)
}

function Invoke-ShowHidden {
    $list = @(Get-HiddenList)
    if ($list.Count -eq 0) {
        Write-Host (L "Gizlenmiş oyun yok.")
        return
    }
    Write-Info (L "Gizlenen oyunlar (geri getirmek için: gaming --unhide <numara|ad|hepsi>):")
    for ($i = 0; $i -lt $list.Count; $i++) {
        Write-Host ("  {0,3}  {1}  [{2}]" -f ($i + 1), $list[$i].name, $list[$i].source)
    }
}

function Invoke-UnhideGame([string]$Token) {
    if ([string]::IsNullOrWhiteSpace($Token)) {
        throw (L "--unhide için bir numara, ad veya 'hepsi' gerekir. Liste: gaming --hidden")
    }
    $list = @(Get-HiddenList)
    if ($list.Count -eq 0) { Write-Host (L "Gizlenmiş oyun yok."); return }
    $picked = @(Resolve-HiddenToken $list $Token)
    $n = Remove-HiddenKeys @($picked | ForEach-Object { [string]$_.key })
    Write-Ok ((L "Geri getirildi: {0}") -f (($picked | ForEach-Object { $_.name }) -join ', '))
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
        // InitPropVariantFromString bir DLL işlevi değil, yalnızca C++ başlığında; elle kurulur.
        PropVariant pv = new PropVariant();
        pv.vt = 31; // VT_LPWSTR; belleği PropVariantClear bırakır
        pv.p1 = Marshal.StringToCoTaskMemUni(value);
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
        Write-TrayLog ((L "Görev çubuğu kimliği derlenemedi (simge PowerShell'e düşebilir): ") + $_.Exception.Message)
        return
    }
    try {
        $hr = [GamingShell]::SetAppId($script:TrayAppId)
        if ($hr -ne 0) { Write-TrayLog ((L "SetCurrentProcessExplicitAppUserModelID hata kodu: ") + $hr) }
    } catch { Write-TrayLog ((L "AppUserModelID ayarlanamadı: ") + $_.Exception.Message) }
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
    } catch { Write-TrayLog ((L "Pencere kimliği ayarlanamadı: ") + $_.Exception.Message) }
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
    'launch'  { if (-not (Switch-ToRunningGame $Arg)) { Invoke-LaunchGame $Arg -Quiet } }
    'front'   { Wait-GameFront $Arg }
    'close'   {
        $g = $Arg.Game
        if ($null -eq $g) { $g = Find-GameToClose $Arg.Games $Arg.Front }
        Stop-RunningGame $g
    }
    'probe'   { 'ok' }
    default   { throw "Bilinmeyen iş: $Work" }
}
'@

function New-TrayPool {
    $pool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, 5)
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
'@

function Initialize-TrayNative {
    if ('GamingTrayDarkColors' -as [type]) { $script:T.Native = $true; return }
    try {
        Add-Type -TypeDefinition $script:TrayNativeSource -ReferencedAssemblies @('System.Windows.Forms', 'System.Drawing') -ErrorAction Stop
        $script:T.Native = $true
    } catch {
        $script:T.Native = $false
        Write-TrayLog ((L "Yerel yardımcılar derlenemedi (koyu menü kapalı): ") + $_.Exception.Message)
    }
}

function Initialize-TrayColors {
    $script:T.C = @{
        Text = [System.Drawing.Color]::FromArgb(242, 242, 242)
        Menu = [System.Drawing.Color]::FromArgb(44, 44, 44)
    }
}

function Show-TrayBalloon([string]$Title, [string]$Text, [bool]$IsError) {
    $t = $script:T
    if ($null -eq $t.Notify) { return }
    try {
        $icon = [System.Windows.Forms.ToolTipIcon]::Info
        if ($IsError) { $icon = [System.Windows.Forms.ToolTipIcon]::Warning }
        $t.Notify.ShowBalloonTip(4000, $Title, $Text, $icon)
    } catch { Write-TrayLog ((L "Balon gösterilemedi: ") + $_.Exception.Message) }
}

# --- v6.2: kısayol ayarları (klavye + oyun kolu) -------------------------------
# settings.json: { "hotkey": "Ctrl+Alt+G", "pad": "View+Menu", "mic": "", "lang": "tr|en" }   Boş metin = kapalı.

$script:DefaultHotkey = 'Ctrl+Alt+G'
$script:DefaultPad = 'View+Menu'

function Get-SettingsPath { return (Join-Path $script:AppDataDir 'settings.json') }

function Get-HotkeyKeyMap {
    $m = [ordered]@{}
    foreach ($i in 65..90) { $m[[string][char]$i] = $i }
    foreach ($i in 0..9) { $m["$i"] = 48 + $i; $m["Num$i"] = 96 + $i }
    foreach ($i in 1..24) { $m["F$i"] = 111 + $i }
    $m['Space'] = 32; $m['PageUp'] = 33; $m['PageDown'] = 34; $m['End'] = 35; $m['Home'] = 36
    $m['Left'] = 37; $m['Up'] = 38; $m['Right'] = 39; $m['Down'] = 40; $m['Insert'] = 45
    return $m
}

# "Ctrl+Alt+G" -> { Ok; Text; Mods; Vk; Error }. Mods: Alt=1, Ctrl=2, Shift=4 (RegisterHotKey).
function ConvertTo-HotkeySpec([string]$Text) {
    $r = [pscustomobject]@{ Ok = $false; Text = ''; Mods = 0; Vk = 0; Error = '' }
    $map = Get-HotkeyKeyMap
    $mods = 0; $key = $null
    foreach ($part in ($Text -split '\+')) {
        $p = $part.Trim()
        if ($p -ieq 'Ctrl') { $mods = $mods -bor 2 }
        elseif ($p -ieq 'Alt') { $mods = $mods -bor 1 }
        elseif ($p -ieq 'Shift') { $mods = $mods -bor 4 }
        elseif ($null -eq $key -and $map.Contains($p)) { $key = @($map.Keys | Where-Object { $_ -ieq $p })[0] }
        else { $r.Error = (L 'Harf, rakam, F1–F24 veya yön tuşlarından birini kullanın.'); return $r }
    }
    if ($null -eq $key) { $r.Error = (L 'Ctrl / Alt / Shift yanında bir tuş daha gerekir.'); return $r }
    if (($mods -band 3) -eq 0 -and $key -notmatch '^F\d+$') {
        $r.Error = (L 'Ctrl veya Alt ekleyin; yoksa bu tuş normal yazmayı engeller.'); return $r
    }
    # Türkçe klavyede AltGr = Ctrl+Alt: @, €, ₺, {, [ gibi karakterler yazılamaz olurdu.
    if ($mods -eq 3 -and $key -match '^([QETASI]|\d)$') {
        $r.Error = ((L 'Ctrl+Alt+{0}, AltGr+{1} ile aynıdır ve özel karakter yazmayı engeller.') -f $key, $key); return $r
    }
    $names = @()
    if ($mods -band 2) { $names += 'Ctrl' }
    if ($mods -band 1) { $names += 'Alt' }
    if ($mods -band 4) { $names += 'Shift' }
    $r.Text = (@($names) + $key) -join '+'
    $r.Mods = $mods; $r.Vk = [int]$map[$key]; $r.Ok = $true
    return $r
}

function Get-PadButtonMap {
    return [ordered]@{
        'View' = 0x20; 'Menu' = 0x10; 'Xbox' = 0x400; 'LB' = 0x100; 'RB' = 0x200; 'LS' = 0x40; 'RS' = 0x80
        'Yukarı' = 1; 'Aşağı' = 2; 'Sol' = 4; 'Sağ' = 8; 'A' = 0x1000; 'B' = 0x2000; 'X' = 0x4000; 'Y' = 0x8000
    }
}

function ConvertTo-PadText([int]$Mask) {
    $map = Get-PadButtonMap
    return (@($map.Keys | Where-Object { $Mask -band $map[$_] }) -join '+')
}

function ConvertTo-PadSpec([string]$Text) {
    $r = [pscustomobject]@{ Ok = $false; Text = ''; Mask = 0; Error = '' }
    $map = Get-PadButtonMap
    $mask = 0; $count = 0
    foreach ($part in ($Text -split '\+')) {
        $p = $part.Trim()
        if (-not $map.Contains($p)) { $r.Error = ((L 'Bilinmeyen kol düğmesi: {0}') -f $p); return $r }
        if (-not ($mask -band $map[$p])) { $mask = $mask -bor $map[$p]; $count++ }
    }
    if ($count -lt 2 -and $mask -ne 0x400) {
        $r.Error = (L 'Oyunda yanlışlıkla açılmasın diye en az iki düğmeye birlikte basın.'); return $r
    }
    $r.Mask = $mask; $r.Text = ConvertTo-PadText $mask; $r.Ok = $true
    return $r
}

function Get-TraySettings {
    $s = [pscustomobject]@{ hotkey = $script:DefaultHotkey; pad = $script:DefaultPad; mic = ''; lang = '' }
    $d = Read-JsonFile (Get-SettingsPath)
    if ($null -eq $d) { return $s }
    $s.mic = [string](Get-NoteProperty $d 'mic' '')
    $s.lang = [string](Get-NoteProperty $d 'lang' '')
    foreach ($n in @('hotkey', 'pad')) {
        if ($null -eq $d.PSObject.Properties[$n]) { continue }
        $v = [string]$d.$n
        if ($v -eq '') { $s.$n = ''; continue }
        $spec = if ($n -eq 'pad') { ConvertTo-PadSpec $v } else { ConvertTo-HotkeySpec $v }
        if ($spec.Ok) { $s.$n = $spec.Text }
    }
    return $s
}

function Save-TraySettings($Settings) { Write-JsonFile (Get-SettingsPath) $Settings }

# --- v6.2: açık oyuna geçiş ------------------------------------------------------

function Get-GameProcessIds($Game) {
    if (Test-PspGame $Game) {
        return @(Get-CimInstance Win32_Process -Filter "Name LIKE 'PPSSPPWindows%'" -ErrorAction SilentlyContinue |
            Where-Object { Test-PspGameRunningIn $Game @([string]$_.CommandLine) } | ForEach-Object { [int]$_.ProcessId })
    }
    $ids = @()
    foreach ($n in @(Get-KnownGameProcessNames $Game)) {
        $ids += @(Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object { [int]$_.Id })
    }
    if ($ids.Count -eq 0) {
        $ids += @(Get-MatchingGameProcesses -Exe (Get-NoteProperty $Game 'Exe' '') -InstallDir (Get-NoteProperty $Game 'InstallDir' '') |
            ForEach-Object { [int]$_.ProcessId })
    }
    return $ids
}

# Oyun zaten açıksa ikinci kopya başlatmak yerine penceresini öne getirir.
function Switch-ToRunningGame($Game) {
    if (-not ('GamingInputHost' -as [type])) { return $false }
    $ids = @(Get-GameProcessIds $Game)
    if ($ids.Count -eq 0) { return $false }
    return [GamingWindows]::FocusProcess([int[]]$ids)
}

# --- v6.2: açık oyunu kapatma ------------------------------------------------------

# Başka programların da durduğu klasör (Masaüstü, oyun ana klasörü, sürücü kökü...):
# buradaki bir oyunda yalnızca kendi exe'si kapatılır.
function Test-SharedDir([string]$Dir) {
    if (-not $Dir) { return $true }
    $d = $Dir.TrimEnd('\')
    if ($d -match '^[A-Za-z]:$' -or "$d\".StartsWith($env:WINDIR + '\', [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    $shared = @($env:USERPROFILE, (Join-Path $env:USERPROFILE 'Downloads'), $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:LOCALAPPDATA, $env:APPDATA, (Get-GamesDir))
    foreach ($n in 'Desktop', 'CommonDesktopDirectory', 'MyDocuments') { $shared += [Environment]::GetFolderPath($n) }
    return (@($shared | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') }) -contains $d)
}

# Yalnızca dosya yolu oyuna ait olan süreçler; ada göre eşleşme kapatmak için yeterli değildir.
function Get-ClosableProcessIds($Game) {
    if (Test-PspGame $Game) { return @(Get-GameProcessIds $Game) }
    $dir = [string](Get-NoteProperty $Game 'InstallDir' '')
    if (Test-SharedDir $dir) { $dir = '' }
    $ids = @()
    foreach ($n in 'Exe', 'DirectExe', 'WatchExe') {
        $exe = [string](Get-NoteProperty $Game $n '')
        if ($exe -and [System.IO.Path]::IsPathRooted($exe)) { $ids += @(Get-MatchingGameProcesses $exe $dir | ForEach-Object { [int]$_.ProcessId }) }
    }
    if ($ids.Count -eq 0 -and $dir) { $ids += @(Get-MatchingGameProcesses '' $dir | ForEach-Object { [int]$_.ProcessId }) }
    return @($ids | Select-Object -Unique)
}

# "Close" / "Close game": öndeki oyun; öndeki pencere oyun değilse açık olan tek oyun.
function Find-GameToClose($Games, [int]$ProcessId) {
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue
    if ($p -and $p.ExecutablePath) {
        foreach ($g in @($Games)) {
            $dir = [string](Get-NoteProperty $g 'InstallDir' '')
            if ($p.ExecutablePath -ieq [string](Get-NoteProperty $g 'Exe' '')) { return $g }
            if (-not (Test-SharedDir $dir) -and $p.ExecutablePath.StartsWith($dir.TrimEnd('\') + '\', [System.StringComparison]::OrdinalIgnoreCase)) { return $g }
        }
    }
    # Yolu okunamayan (yönetici) oyun: ada göre bul ki doğru mesaj verilsin.
    if ($p -and -not $p.ExecutablePath) {
        foreach ($g in @($Games)) { if (@(Get-GameProcessIds $g) -contains $ProcessId) { return $g } }
    }
    $open = @($Games | Where-Object { @(Get-ClosableProcessIds $_).Count -gt 0 })
    if ($open.Count -eq 1) { return $open[0] }
    if ($open.Count -gt 1) { throw (L 'Birden çok oyun açık. "Close" ve oyunun adını söyleyin.') }
    throw (L 'Açık bir oyun bulunamadı.')
}

# Önce normal kapatır; süre dolunca hâlâ duruyorsa zorla kapatır. Dönüş: kullanıcıya mesaj.
function Stop-RunningGame($Game, [int]$WaitSeconds = 8) {
    $ids = @(Get-ClosableProcessIds $Game)
    if ($ids.Count -eq 0) {
        if (@(Get-GameProcessIds $Game).Count -gt 0) { throw ((L '{0} yönetici olarak çalışıyor; Windows kapatmaya izin vermiyor. Oyunu buradan başlatırsanız kapatılabilir.') -f $($Game.Name)) }
        return ((L "{0} zaten açık değil.") -f $Game.Name)
    }
    $asked = $false
    foreach ($p in @(Get-Process -Id $ids -ErrorAction SilentlyContinue)) {
        try { if ($p.CloseMainWindow()) { $asked = $true } } catch { }
    }
    if (-not $asked) { $WaitSeconds = 1 }
    $end = (Get-Date).AddSeconds($WaitSeconds)
    while ((Get-Date) -lt $end) {
        Start-Sleep -Milliseconds 300
        if (@(Get-Process -Id $ids -ErrorAction SilentlyContinue).Count -eq 0) { break }
    }
    # Yeniden sorgula: bu arada numarası başka programa geçmiş bir süreç kapatılmasın.
    $left = @(Get-ClosableProcessIds $Game)
    if ($left.Count -eq 0) { return ((L "{0} kapatıldı.") -f $Game.Name) }
    foreach ($i in $left) { try { Stop-Process -Id $i -Force -ErrorAction Stop } catch { } }
    Start-Sleep -Milliseconds 700
    if (@(Get-ClosableProcessIds $Game).Count -gt 0) { throw (L 'Windows izin vermedi; oyun yönetici olarak çalışıyor olabilir.') }
    return ((L "{0} zorla kapatıldı.") -f $Game.Name)
}

# Başlatılan oyunu öne getirir ve tam ekran penceresini görev çubuğuna bildirir.
# Arka plandan başlayan oyun öne geçemezse çerçevesiz tam ekranda görev çubuğu üstte kalır.
# Kullanıcı bu sırada listeyi açarsa veya başka oyun başlatırsa (FrontTicket) bırakır.
function Wait-GameFront($Game) {
    if (-not ('GamingWindows' -as [type])) { return }
    $ticket = [GamingWindows]::FrontTicket
    $deadline = (Get-Date).AddSeconds(90)
    $seen = $null; $tries = @{}; $marked = @{}
    while ((Get-Date) -lt $deadline -and [GamingWindows]::FrontTicket -eq $ticket) {
        $ids = @(Get-GameProcessIds $Game)
        $h = [IntPtr]::Zero
        if ($ids.Count -gt 0) { $h = [GamingWindows]::MainWindow([int[]]$ids) }
        if ($h -ne [IntPtr]::Zero) {
            if ($null -eq $seen) { $seen = Get-Date }
            $k = [string]$h
            if ([int]$tries[$k] -lt 6) {
                if ([GamingWindows]::ForceForeground($h)) { $tries[$k] = 6 } else { $tries[$k] = 1 + [int]$tries[$k] }
            }
            if (-not $marked[$k] -and [GamingWindows]::CoversMonitor($h)) {
                [void][GamingWindows]::ForceForeground($h)
                [GamingWindows]::MarkFullscreen($h)
                $marked[$k] = $true
            }
            # Açılış ekranından asıl pencereye geçiş için bir süre daha bak.
            if (((Get-Date) - $seen).TotalSeconds -gt 25) { return }
        }
        Start-Sleep -Milliseconds 400
    }
}

# --- v6.2: yerel giriş katmanı (RegisterHotKey + XInput) -------------------------

$script:TrayVoiceSource = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Speech.AudioFormat;
using System.Speech.Recognition;
using System.Threading;

// Seçilen mikrofondan 16 kHz mono ses akışı. Ses yalnızca bellekten geçer, kaydedilmez.
public sealed class GamingMic : Stream
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct Caps { public ushort Mid, Pid; public uint Version; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name; public uint Formats; public ushort Channels, Reserved; }
    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    private struct Format { public ushort Tag, Channels; public uint Rate, Bytes; public ushort Align, Bits, Extra; }
    [StructLayout(LayoutKind.Sequential)]
    private struct Header { public IntPtr Data; public int Length, Recorded; public IntPtr User; public int Flags, Loops; public IntPtr Next, Reserved; }
    [DllImport("winmm.dll")] private static extern int waveInGetNumDevs();
    [DllImport("winmm.dll", CharSet = CharSet.Unicode)] private static extern int waveInGetDevCapsW(IntPtr id, out Caps c, int size);
    [DllImport("winmm.dll")] private static extern int waveInOpen(out IntPtr h, int id, ref Format f, IntPtr cb, IntPtr inst, int flags);
    [DllImport("winmm.dll")] private static extern int waveInPrepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] private static extern int waveInUnprepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] private static extern int waveInAddBuffer(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] private static extern int waveInStart(IntPtr h);
    [DllImport("winmm.dll")] private static extern int waveInReset(IntPtr h);
    [DllImport("winmm.dll")] private static extern int waveInClose(IntPtr h);
    [DllImport("winmm.dll")] private static extern int waveInMessage(IntPtr h, int msg, out int id, out int flags);

    private const int Count = 8, Size = 1600; // 50 ms
    private static readonly int HeaderSize = Marshal.SizeOf(typeof(Header));
    private readonly IntPtr[] headers = new IntPtr[Count];
    private readonly Queue<byte> data = new Queue<byte>();
    private readonly object gate = new object();
    private readonly Thread pump;
    private IntPtr handle;
    private volatile bool stop, ended;
    private double level = 2400;
    // 0-1000: yükseltmeden önce duyulan en yüksek ses.
    public int Peak { get; private set; }
    private int loud, total, skip = 9600;
    // Tavana vuran (bozulan) örneklerin binde oranı; açılıştaki çıt sesi sayılmaz.
    public int Clipped { get { return total == 0 ? 0 : (int)(loud * 1000L / total); } }

    public static string[] Names()
    {
        List<string> r = new List<string>();
        for (int i = 0; i < waveInGetNumDevs(); i++) { Caps c; r.Add(waveInGetDevCapsW((IntPtr)i, out c, Marshal.SizeOf(typeof(Caps))) == 0 ? c.Name : ""); }
        return r.ToArray();
    }

    // Windows'un varsayılan mikrofonunun sırası.
    public static int DefaultIndex()
    {
        int id, flags;
        return waveInMessage((IntPtr)(-1), 0x2015, out id, out flags) == 0 ? id : -1;
    }

    // Test: hazır ses, mikrofon gibi Finish'e kadar açık kalan akıştan verilir.
    public GamingMic(byte[] pcm) { Feed(pcm, pcm.Length); }

    // -1 = Windows varsayılanı.
    public GamingMic(int device)
    {
        Format f = new Format();
        f.Tag = 1; f.Channels = 1; f.Rate = 16000; f.Bits = 16; f.Align = 2; f.Bytes = 32000;
        int e = waveInOpen(out handle, device, ref f, IntPtr.Zero, IntPtr.Zero, 0);
        if (e != 0) throw new InvalidOperationException("waveInOpen " + e);
        for (int i = 0; i < Count; i++)
        {
            Header h = new Header();
            h.Data = Marshal.AllocHGlobal(Size);
            h.Length = Size;
            headers[i] = Marshal.AllocHGlobal(HeaderSize);
            Marshal.StructureToPtr(h, headers[i], false);
            waveInPrepareHeader(handle, headers[i], HeaderSize);
            waveInAddBuffer(handle, headers[i], HeaderSize);
        }
        waveInStart(handle);
        pump = new Thread(Pump);
        pump.IsBackground = true;
        pump.Start();
    }

    // Kısık mikrofonu yükseltir: hedef, son duyulan en yüksek sese göre ayarlanır.
    private void Feed(byte[] b, int length)
    {
        int top = 0;
        int hot = 0;
        for (int i = 0; i + 1 < length; i += 2)
        {
            int a = Math.Abs((int)BitConverter.ToInt16(b, i));
            top = Math.Max(top, a);
            if (a > 32000) hot++;
        }
        if (skip > 0) skip -= length;
        else if (top > 1500) { loud += hot; total += length / 2; }
        level = Math.Max(Math.Max(level * 0.98, top), 1200);
        double gain = Math.Max(1, Math.Min(10, 12000 / level));
        lock (gate)
        {
            Peak = Math.Max(Peak, top * 1000 / 32768);
            for (int i = 0; i + 1 < length; i += 2)
            {
                int v = Math.Max(-32768, Math.Min(32767, (int)(BitConverter.ToInt16(b, i) * gain)));
                data.Enqueue((byte)v);
                data.Enqueue((byte)(v >> 8));
            }
            Monitor.PulseAll(gate);
        }
    }

    private void Pump()
    {
        int n = 0;
        byte[] b = new byte[Size];
        while (!stop)
        {
            Header h = (Header)Marshal.PtrToStructure(headers[n], typeof(Header));
            if ((h.Flags & 1) == 0) { Thread.Sleep(10); continue; }
            Marshal.Copy(h.Data, b, 0, h.Recorded);
            Feed(b, h.Recorded);
            waveInAddBuffer(handle, headers[n], HeaderSize);
            n = (n + 1) % Count;
        }
        waveInReset(handle);
        foreach (IntPtr p in headers)
        {
            Header h = (Header)Marshal.PtrToStructure(p, typeof(Header));
            waveInUnprepareHeader(handle, p, HeaderSize);
            Marshal.FreeHGlobal(h.Data);
            Marshal.FreeHGlobal(p);
        }
        waveInClose(handle);
        lock (gate) { ended = true; Monitor.PulseAll(gate); }
    }

    // Mikrofonu kapatır; okunan akış elindekini verip biter.
    public void Finish()
    {
        stop = true;
        if (pump == null) lock (gate) { ended = true; Monitor.PulseAll(gate); }
    }

    public override int Read(byte[] buffer, int offset, int count)
    {
        lock (gate)
        {
            while (data.Count < count && !ended) Monitor.Wait(gate, 200);
            int n = Math.Min(count, data.Count);
            for (int i = 0; i < n; i++) buffer[offset + i] = data.Dequeue();
            return n;
        }
    }
    protected override void Dispose(bool disposing) { Finish(); base.Dispose(disposing); }
    public override bool CanRead { get { return true; } }
    public override bool CanSeek { get { return false; } }
    public override bool CanWrite { get { return false; } }
    public override long Length { get { return -1; } }
    public override long Position { get { return 0; } set { } }
    public override long Seek(long o, SeekOrigin w) { return 0; }
    public override void SetLength(long v) { }
    public override void Write(byte[] b, int o, int c) { }
    public override void Flush() { }
}

// Windows'un çevrimdışı İngilizce ses tanıması. Mikrofon yalnızca Start ile bitiş arasında açıktır.
public sealed class GamingVoice : IDisposable
{
    private readonly SpeechRecognitionEngine engine;
    private volatile bool done;
    private GamingMic mic;
    public int Peak { get { return mic == null ? 0 : mic.Peak; } }
    public int Clipped { get { return mic == null ? 0 : mic.Clipped; } }
    public string Text = "";
    public double Confidence;
    public string Error = "";
    public bool Listening { get; private set; }
    // Sonuç bir kez alınır.
    public bool TakeResult()
    {
        if (!done) return false;
        done = false;
        Listening = false;
        if (mic != null) mic.Finish();
        try { engine.SetInputToNull(); } catch (InvalidOperationException) { }
        return true;
    }

    public static string FindCulture()
    {
        foreach (RecognizerInfo r in SpeechRecognitionEngine.InstalledRecognizers())
            if (r.Culture.TwoLetterISOLanguageName == "en") return r.Culture.Name;
        return "";
    }

    public GamingVoice()
    {
        engine = new SpeechRecognitionEngine(new CultureInfo(FindCulture()));
        // Aksanlı söz elenmesin; düşük güveni program sorarak çözer.
        engine.UpdateRecognizerSetting("CFGConfidenceRejectionThreshold", 0);
        engine.InitialSilenceTimeout = TimeSpan.FromSeconds(6);
        engine.BabbleTimeout = TimeSpan.FromSeconds(8);
        engine.EndSilenceTimeout = TimeSpan.FromMilliseconds(350);
        engine.RecognizeCompleted += delegate(object s, RecognizeCompletedEventArgs e)
        {
            if (e.Error != null) Error = e.Error.Message;
            if (!e.Cancelled && e.Result != null) { Text = e.Result.Text; Confidence = e.Result.Confidence; }
            done = true;
        };
    }

    public void Start(string[] names, string[] openNames, GamingMic source)
    {
        if (Listening) return;
        Text = ""; Error = ""; Confidence = 0; done = false;
        CultureInfo en = engine.RecognizerInfo.Culture;
        GrammarBuilder play = new GrammarBuilder(new Choices("play", "launch", "lunch")), close = new GrammarBuilder(new Choices("close", "cloze"));
        play.Culture = close.Culture = en;
        play.Append(new Choices(names));
        // Yalnızca oyunun adı: bu seçenek olmazsa motor adı "close <ad>" kalıbına da uydurabilir.
        GrammarBuilder only = new GrammarBuilder(new Choices(names));
        only.Culture = en;
        List<string> what = new List<string>(openNames);
        what.Add("game");
        what.Add("the game");
        close.Append(new GrammarBuilder(new Choices(what.ToArray())), 0, 1); // tek başına "close" da olur
        GrammarBuilder g = new GrammarBuilder(new Choices(play, close, only));
        g.Culture = en;
        engine.UnloadAllGrammars();
        engine.LoadGrammar(new Grammar(g));
        mic = source;
        engine.SetInputToAudioStream(mic, new SpeechAudioFormatInfo(16000, AudioBitsPerSample.Sixteen, AudioChannel.Mono));
        engine.RecognizeAsync(RecognizeMode.Single);
        Listening = true;
    }

    // Söylenen kısım çözülür, sonra mikrofon kapanır.
    public void Stop()
    {
        GamingMic m = mic;
        if (Listening) ThreadPool.QueueUserWorkItem(delegate { Thread.Sleep(250); m.Finish(); });
    }

    public void Cancel()
    {
        if (!Listening) return;
        mic.Finish();
        engine.RecognizeAsyncCancel();
        Text = "";
        done = true;
        TakeResult();
    }

    public void Dispose() { engine.Dispose(); }
}
'@

$script:TrayInputSource = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class GamingRow : System.ComponentModel.INotifyPropertyChanged
{
    public event System.ComponentModel.PropertyChangedEventHandler PropertyChanged;
    public object Game { get; set; }
    public string Number { get; set; }
    public string Name { get; set; }
    public string Source { get; set; }
    public string Time { get; set; }
    public string Letter { get; set; }
    public string Detail { get; set; }
    public object Icon { get; set; }
    public string Tint { get; set; }
    private string status = "";
    public string Status
    {
        get { return status; }
        set
        {
            if (status == value) return;
            status = value;
            if (PropertyChanged != null) PropertyChanged(this, new System.ComponentModel.PropertyChangedEventArgs("Status"));
        }
    }
}

// Düğme durumundan eylem üretir; donanımdan bağımsızdır (testler doğrudan çağırır).
public sealed class GamingPadLogic
{
    public int Combo;
    public bool Capture, Cancel;
    private int prev, captured, navDir;
    private long comboSince = -1, askSince = -1, navNext;
    private bool comboFired, talk, askFired;

    public List<string> Step(int b, int stickY, long now, bool active)
    {
        List<string> acts = new List<string>();
        int pressed = b & ~prev;
        prev = b;
        if (Capture)
        {
            captured |= b;
            if (b == 0 && captured != 0)
            {
                acts.Add("capture:" + captured);
                captured = 0;
                Capture = false;
            }
            return acts;
        }
        captured = 0;
        if (Cancel && pressed == 0x2000) { Cancel = false; acts.Add("voicecancel"); return acts; }
        // Listede Y, her yerde View+Y: basılıyken dinlenir.
        bool ask = (b & 0x8020) == 0x8020;
        if (!ask) { askSince = -1; askFired = false; }
        else if (askSince < 0) askSince = now;
        else if (!askFired && !talk && now - askSince >= 250) { askFired = true; talk = true; acts.Add("voice"); }
        if (talk && (b & 0x8000) == 0) { talk = false; acts.Add("voiceend"); }

        bool combo = Combo != 0 && (b & Combo) == Combo;
        if (combo)
        {
            if (comboSince < 0) comboSince = now;
            if (!comboFired && now - comboSince >= 250) { comboFired = true; acts.Add("toggle"); }
        }
        else { comboSince = -1; comboFired = false; }

        int dir = 0;
        if ((b & 1) != 0 || stickY > 16000) dir = -1;
        else if ((b & 2) != 0 || stickY < -16000) dir = 1;
        if (!active || combo) { navDir = dir; navNext = now + 380; return acts; }

        if (dir != navDir)
        {
            navDir = dir;
            navNext = now + 380;
            if (dir != 0) acts.Add(dir < 0 ? "up" : "down");
        }
        else if (dir != 0 && now >= navNext) { navNext = now + 90; acts.Add(dir < 0 ? "up" : "down"); }

        // Yalnızca tek başına basılan düğme: birleşimlerin parçası eylem başlatmasın.
        if (pressed != 0 && pressed == b)
        {
            if (b == 0x100) acts.Add("pageup");
            else if (b == 0x200) acts.Add("pagedown");
            else if (b == 0x1000) acts.Add("launch");
            else if (b == 0x2000) acts.Add("close");
            else if (b == 0x4000) acts.Add("menu");
            else if (b == 0x8000) { talk = true; acts.Add("voice"); }
        }
        return acts;
    }
}

public sealed class GamingInputHost : NativeWindow, IDisposable
{
    [StructLayout(LayoutKind.Sequential)]
    private struct PadState { public uint Packet; public ushort Buttons; public byte LT; public byte RT; public short LX; public short LY; public short RX; public short RY; public uint Pad; }

    // Sıra no 100 = XInputGetStateEx: Xbox düğmesini de bildirir. Yoksa resmi işlev kullanılır.
    [DllImport("xinput1_4.dll", EntryPoint = "#100")]
    private static extern int GetStateEx(int index, out PadState state);
    [DllImport("xinput1_4.dll", EntryPoint = "XInputGetState")]
    private static extern int GetState(int index, out PadState state);
    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr hwnd, int id, uint mods, uint vk);
    [DllImport("user32.dll")]
    private static extern bool UnregisterHotKey(IntPtr hwnd, int id);
    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();

    public readonly GamingPadLogic Logic = new GamingPadLogic();
    public Action<string> OnAction;
    public IntPtr ListHandle;
    public bool PadConnected { get; private set; }

    private readonly Timer timer = new Timer();
    private readonly bool[] slots = new bool[4];
    private readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
    private long nextScan;
    private bool useEx = true, registered, talkKey, talkOn, keysBefore;
    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int key);

    // Ctrl+Alt+V: basılı tutulduğu sürece dinlenir.
    // Geri sayım sırasında Esc ve kolda B iptal eder.
    public void SetCancel(bool on)
    {
        Logic.Cancel = on;
        UnregisterHotKey(Handle, 3);
        if (on) RegisterHotKey(Handle, 3, 0x4000, 0x1B);
    }

    public bool EnableTalkKey() { talkOn = RegisterHotKey(Handle, 2, 0x4003, 0x56); return talkOn; }

    public GamingInputHost()
    {
        CreateHandle(new CreateParams());
        timer.Interval = 50;
        timer.Tick += delegate { Poll(); };
        timer.Start();
    }

    public bool SetHotkey(int mods, int vk)
    {
        if (registered) { UnregisterHotKey(Handle, 1); registered = false; }
        if (vk == 0) return true;
        registered = RegisterHotKey(Handle, 1, (uint)mods | 0x4000, (uint)vk); // 0x4000 = basılı tutunca yineleme yok
        return registered;
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x0312)
        {
            int id = (int)m.WParam;
            if (id == 2) { talkKey = true; Fire("voice"); } else if (id == 3) Fire("voicecancel"); else Fire("toggle");
            return;
        }
        base.WndProc(ref m);
    }

    private void Fire(string action) { if (OnAction != null) OnAction(action); }

    private bool Read(int i, out PadState s)
    {
        if (useEx)
        {
            try { return GetStateEx(i, out s) == 0; }
            catch (EntryPointNotFoundException) { useEx = false; }
        }
        return GetState(i, out s) == 0;
    }

    private void Poll()
    {
        try
        {
            // Bazı oyunlar genel kısayolları kapatır (RIDEV_NOHOTKEYS): tuşlara doğrudan da bakılır.
            bool keys = talkOn && GetAsyncKeyState(0x56) < 0 && GetAsyncKeyState(0x11) < 0 && GetAsyncKeyState(0x12) < 0;
            if (keys && !keysBefore && !talkKey) { talkKey = true; Fire("voice"); }
            keysBefore = keys;
            if (talkKey && GetAsyncKeyState(0x56) >= 0) { talkKey = false; Fire("voiceend"); }
            long now = clock.ElapsedMilliseconds;
            // Boş yuvaları sormak pahalıdır: 2 saniyede bir.
            bool scan = now >= nextScan;
            if (scan) nextScan = now + 2000;
            int buttons = 0, y = 0;
            bool any = false;
            for (int i = 0; i < 4; i++)
            {
                if (!slots[i] && !scan) continue;
                PadState s;
                slots[i] = Read(i, out s);
                if (!slots[i]) continue;
                any = true;
                buttons |= s.Buttons;
                if (Math.Abs((int)s.LY) > Math.Abs(y)) y = s.LY;
            }
            PadConnected = any;
            bool active = ListHandle != IntPtr.Zero && GetForegroundWindow() == ListHandle;
            int want = (any && (active || Logic.Capture)) ? 15 : 50;
            if (timer.Interval != want) timer.Interval = want;
            foreach (string a in Logic.Step(buttons, y, now, active)) Fire(a);
        }
        catch (DllNotFoundException) { timer.Stop(); }
        catch (EntryPointNotFoundException) { timer.Stop(); }
    }

    public void Dispose()
    {
        timer.Dispose();
        SetHotkey(0, 0);
        UnregisterHotKey(Handle, 2);
        UnregisterHotKey(Handle, 3);
        DestroyHandle();
    }
}

// Windows'un klasör seçme penceresi. Vazgeçilirse boş metin.
public static class GamingFolderPicker
{
    [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IFileDialog
    {
        [PreserveSig] int Show(IntPtr owner);
        void SetFileTypes(uint n, IntPtr types); void SetFileTypeIndex(uint i); void GetFileTypeIndex(out uint i);
        void Advise(IntPtr events, out uint cookie); void Unadvise(uint cookie);
        void SetOptions(uint o); void GetOptions(out uint o);
        void SetDefaultFolder(IShellItem i); void SetFolder(IShellItem i); void GetFolder(out IShellItem i); void GetCurrentSelection(out IShellItem i);
        void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string s); void GetFileName(out IntPtr s);
        void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string s); void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string s); void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string s);
        void GetResult(out IShellItem i);
    }
    [ComImport, Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IShellItem
    {
        void BindToHandler(IntPtr bc, ref Guid h, ref Guid r, out IntPtr v); void GetParent(out IShellItem p);
        void GetDisplayName(uint kind, [MarshalAs(UnmanagedType.LPWStr)] out string name);
    }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    private static extern void SHCreateItemFromParsingName(string path, IntPtr bc, ref Guid iid, out IShellItem item);

    public static string Pick(IntPtr owner, string title, string start)
    {
        IFileDialog d = (IFileDialog)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7")));
        try
        {
            uint o;
            d.GetOptions(out o);
            d.SetOptions(o | 0x20 | 0x40);
            d.SetTitle(title);
            if (!string.IsNullOrEmpty(start) && System.IO.Directory.Exists(start))
            {
                Guid iid = typeof(IShellItem).GUID;
                IShellItem from;
                SHCreateItemFromParsingName(start, IntPtr.Zero, ref iid, out from);
                d.SetFolder(from);
            }
            if (d.Show(owner) != 0) return "";
            IShellItem r;
            string path;
            d.GetResult(out r);
            r.GetDisplayName(0x80058000, out path);
            return path;
        }
        finally { Marshal.ReleaseComObject(d); }
    }
}

public static class GamingWindows
{
    private delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)]
    private struct MonitorInfo { public int Size; public Rect Full, Work; public uint Flags; }
    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr h, out Rect r);
    [DllImport("user32.dll")] private static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] private static extern bool ShowWindowAsync(IntPtr h, int cmd);
    [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern void mouse_event(uint flags, int dx, int dy, uint data, UIntPtr extra);
    [DllImport("user32.dll")] private static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] private static extern bool GetMonitorInfo(IntPtr m, ref MonitorInfo info);
    [ComImport, Guid("602D4995-B13A-429b-A66E-1935E44F4317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ITaskbarList2
    {
        void HrInit(); void AddTab(IntPtr h); void DeleteTab(IntPtr h); void ActivateTab(IntPtr h); void SetActiveAlt(IntPtr h);
        void MarkFullscreenWindow(IntPtr h, [MarshalAs(UnmanagedType.Bool)] bool on);
    }

    public static volatile int FrontTicket;

    [DllImport("dwmapi.dll")] private static extern int DwmFlush();
    // Gizlenen pencere ekrandan gerçekten kalksın (iki kare).
    public static void WaitForDesktop() { DwmFlush(); DwmFlush(); }

    [DllImport("user32.dll")] private static extern IntPtr GetShellWindow();
    [DllImport("user32.dll", EntryPoint = "GetWindowThreadProcessId")] private static extern uint WindowPid(IntPtr h, out uint pid);
    [DllImport("user32.dll", EntryPoint = "GetWindowLongW")] private static extern int GetStyle(IntPtr h, int i);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongW")] private static extern int SetStyle(IntPtr h, int i, int v);
    // Tıklanınca bile odak almaz, Alt+Tab'da görünmez.
    public static void NoActivate(IntPtr h) { SetStyle(h, -20, GetStyle(h, -20) | 0x08000000 | 0x80); }
    public static int ForegroundPid() { uint p; WindowPid(GetForegroundWindow(), out p); return (int)p; }

    // Önde masaüstü dışında tam ekran bir pencere (oyun) var mı?
    public static bool FullscreenInFront()
    {
        IntPtr h = GetForegroundWindow();
        uint a, b;
        WindowPid(h, out a);
        WindowPid(GetShellWindow(), out b);
        return h != IntPtr.Zero && a != b && CoversMonitor(h);
    }

    public static bool CoversMonitor(IntPtr h)
    {
        Rect r;
        MonitorInfo m = new MonitorInfo();
        m.Size = Marshal.SizeOf(typeof(MonitorInfo));
        if (IsIconic(h) || !GetWindowRect(h, out r) || !GetMonitorInfo(MonitorFromWindow(h, 2), ref m)) return false;
        return r.L <= m.Full.L && r.T <= m.Full.T && r.R >= m.Full.R && r.B >= m.Full.B;
    }

    // Kabuğa "bu pencere tam ekran" der; görev çubuğu onun altına iner.
    public static void MarkFullscreen(IntPtr h)
    {
        ITaskbarList2 bar = (ITaskbarList2)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("56FDF344-FD6D-11d0-958A-006097C9A090")));
        try { bar.HrInit(); bar.MarkFullscreenWindow(h, true); }
        finally { Marshal.ReleaseComObject(bar); }
    }

    // Windows, öne geçme hakkını son girdiyi alan sürece verir; oyun kolu bundan sayılmaz.
    // Sıfır mesafeli fare girdisi imleci oynatmadan bu hakkı sağlar.
    public static bool ForceForeground(IntPtr h)
    {
        if (GetForegroundWindow() == h) return true;
        mouse_event(1, 0, 0, 0, UIntPtr.Zero);
        SetForegroundWindow(h);
        return GetForegroundWindow() == h;
    }

    public static IntPtr MainWindow(int[] pids)
    {
        HashSet<int> set = new HashSet<int>(pids);
        IntPtr best = IntPtr.Zero;
        long bestArea = -1;
        EnumWindows(delegate(IntPtr h, IntPtr l)
        {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (!set.Contains((int)pid) || !IsWindowVisible(h) || GetWindow(h, 4) != IntPtr.Zero) return true;
            Rect r;
            GetWindowRect(h, out r);
            long area = IsIconic(h) ? 1 : (long)(r.R - r.L) * (r.B - r.T);
            if (area > bestArea) { bestArea = area; best = h; }
            return true;
        }, IntPtr.Zero);
        return bestArea > 0 ? best : IntPtr.Zero;
    }

    public static bool FocusProcess(int[] pids)
    {
        IntPtr best = MainWindow(pids);
        if (best == IntPtr.Zero) return false;
        if (IsIconic(best)) ShowWindowAsync(best, 9);
        ForceForeground(best);
        return true;
    }
}
'@

# Bir kısayolu uygular ve hata metnini döndürür ('' = tamam).
function Set-TrayHotkey([string]$Text) {
    $h = $script:T.Input
    if ($null -eq $h) { return (L 'Kısayol katmanı başlatılamadı (tray.log).') }
    if ($Text -eq '') { [void]$h.SetHotkey(0, 0); return '' }
    $s = ConvertTo-HotkeySpec $Text
    if (-not $s.Ok) { return $s.Error }
    if (-not $h.SetHotkey($s.Mods, $s.Vk)) { return ((L '{0} başka bir program tarafından kullanılıyor.') -f $($s.Text)) }
    return ''
}

function Set-TrayPad([string]$Text) {
    $h = $script:T.Input
    if ($null -eq $h) { return (L 'Kısayol katmanı başlatılamadı (tray.log).') }
    if ($Text -eq '') { $h.Logic.Combo = 0; return '' }
    $s = ConvertTo-PadSpec $Text
    if (-not $s.Ok) { return $s.Error }
    $h.Logic.Combo = $s.Mask
    return ''
}

function Initialize-TrayInput {
    $t = $script:T
    $t.Settings = Get-TraySettings
    try {
        $t.Input = New-Object GamingInputHost
        $t.Input.OnAction = [Action[string]]{
            param($a)
            try { Invoke-TrayInputAction $a } catch { Write-TrayLog ((L "Kısayol: ") + $_.Exception.Message) }
        }
        [void](Set-TrayPad $t.Settings.pad)
        if ($t.VoiceOk -and -not $t.Input.EnableTalkKey()) { Write-TrayLog (L 'Ctrl+Alt+V başka bir program tarafından kullanılıyor; sesli komut kolla veya simgeyle çalışır.') }
        $err = Set-TrayHotkey $t.Settings.hotkey
        if ($err) {
            Write-TrayLog ((L "Klavye kısayolu: ") + $err)
            Show-TrayBalloon 'gaming' ($err + (L "`nTepsi menüsündeki 'Ayarlar…' ile değiştirebilirsiniz.")) $true
        }
    } catch { Write-TrayLog ((L "Kısayollar başlatılamadı: ") + $_.Exception.Message) }
}

function Invoke-TrayInputAction([string]$Action) {
    $t = $script:T
    if ($Action -like 'capture:*') { Complete-PadCapture ([int]$Action.Substring(8)); return }
    if ($Action -eq 'voicecancel') { Stop-VoicePlan; return }
    if ($t.DialogOpen) { return }
    if ($Action -eq 'voice') { Start-TrayVoice; return }
    if ($Action -eq 'voiceend') { Stop-TrayVoice; return }
    if ($Action -eq 'toggle') {
        if ($t.Form.IsVisible -and $t.Form.IsActive) { Hide-TrayList } else { Show-TrayList }
        return
    }
    if ($t.MenuOpen) {
        $n = $t.MenuList.Items.Count
        switch ($Action) {
            'up'     { $t.MenuList.SelectedIndex = [Math]::Max(0, $t.MenuList.SelectedIndex - 1) }
            'down'   { $t.MenuList.SelectedIndex = [Math]::Min($n - 1, $t.MenuList.SelectedIndex + 1) }
            'launch' { Invoke-TrayMenuItem }
            { $_ -in 'close', 'menu' } { Close-TrayMenuPanel }
        }
        return
    }
    switch ($Action) {
        'up'       { Move-TraySelection -1 }
        'down'     { Move-TraySelection 1 }
        'pageup'   { Move-TraySelection -5 }
        'pagedown' { Move-TraySelection 5 }
        'launch'   { Invoke-TrayLaunchSelected }
        'menu'     { Open-TrayRowMenu }
        'close'    { Hide-TrayList }
    }
}

# --- v6.2: Liquid Glass (WPF + piksel gölgelendirici) ----------------------------
# Pencerenin arkasındaki ekran saniyede birkaç kez alınır, buzlanır ve kenarda bükülür.

# Cam gölgelendiricisi Vitral'den uyarlandı ve WPF için değiştirildi (bkz. THIRD-PARTY.md):
#   smooth-compose / liquid.hlsl, https://github.com/1iFabi/vitral, MIT, (c) 2026 Smooth contributors
#   puw_notch, https://github.com/erikpuw/puw_notch, MIT, (c) 2026 erikpuw
#   AndroidLiquidGlass, https://github.com/Kyant0/AndroidLiquidGlass, Apache 2.0, (c) 2025 Kyant
$script:LiquidShader = @'
sampler2D clearTex : register(s0);
sampler2D frostTex : register(s1);
float2 size : register(c0);
float radius : register(c1);
static const float3 TINT = float3(0.30, 0.42, 0.72);

float edgeOf(float2 lp, float r) {
    float2 h = size * 0.5;
    r = min(r, min(h.x, h.y));
    float2 q = abs(lp - h) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float lum(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }
float3 frost(float2 p) { return tex2Dlod(frostTex, float4(saturate(p / size), 0, 0)).rgb; }
float3 clearAt(float2 p) { return tex2Dlod(clearTex, float4(saturate(p / size), 0, 0)).rgb; }

float4 main(float2 uv : TEXCOORD) : COLOR {
    float2 p = uv * size;
    float d = edgeOf(p, radius);
    float halfSide = min(size.x, size.y) * 0.5;
    float deep = min(halfSide * 0.72, 26.0);
    float soft = max(radius, deep) * 1.2;
    float e = 0.75;
    float2 g = float2(edgeOf(p + float2(e, 0), soft) - edgeOf(p - float2(e, 0), soft),
                      edgeOf(p + float2(0, e), soft) - edgeOf(p - float2(0, e), soft));
    float len = length(g);
    float2 n = len > 1e-4 ? g / max(len, 1e-4) : float2(0, 1);
    // Kenarda ışık bükülür, ortada cam düzdür.
    float x = saturate(-d / deep);
    float bend = 1.0 - sqrt(max((2.0 - x) * x, 0.0));
    float2 way = n * bend * min(halfSide * 1.5, 60.0);
    float2 q = p - way;
    float2 prism = way * 0.06;
    float3 mist = float3(frost(q + prism).r, frost(q).g, frost(q - prism).b);
    // Kenarda bükülme görünsün diye daha az buzlu kopya; yazı ikisinde de okunmaz.
    float3 rim = float3(clearAt(q + prism).r, clearAt(q).g, clearAt(q - prism).b);
    float3 col = lerp(mist, rim, bend);
    col = saturate(lerp(lum(col).xxx, col, 1.25));

    float l = lum(frost(q));
    float over = max(l - 0.3, 0.0);
    float keep = (l * (1.0 + 0.18 * saturate(1.0 - l / 0.7)) - over * 0.86) / max(l, 0.01);
    col *= keep;
    // Koyu cam.
    col = col * 0.48 + TINT * (0.035 + 0.03 * (1.0 - l));

    float at = dot(n, float2(-0.6, -0.8));
    float2 f = p / size;
    float nearC = saturate(1.0 - (f.x * 0.75 + f.y * 0.5));
    float farC = saturate(1.0 - ((1.0 - f.x) * 0.75 + (1.0 - f.y) * 0.5));
    float enter = pow(saturate(at), 1.5) * nearC * nearC * 1.5;
    float leave = pow(saturate(-at), 1.5) * farC * farC * 1.5;
    float streak = enter + 0.8 * leave;
    float3 light = lerp(float3(1, 1, 1), TINT, 0.15);
    float depth = -d;
    float curve = saturate(1.0 - depth / 11.0);
    float3 beside = frost(p + n * 10.0);
    col += beside * beside * curve * curve * 0.3;
    col += lerp(TINT, light, 0.35) * curve * curve * (0.35 * enter + leave) * 0.5;
    float3 film = 0.5 + 0.5 * cos(6.2832 * (depth * 0.16 + dot(f, float2(0.9, 0.6)) + float3(0.0, 0.33, 0.67)));
    col += (film - 0.35) * smoothstep(0.8, 2.2, depth) * saturate(1.0 - depth / 6.5) * (0.15 + streak) * 0.14;
    float sheen = pow(saturate(1.0 - f.y * 1.5 - f.x * 0.35), 2.0);
    col += light * sheen * 0.07 * (1.0 - 0.7 * l);
    float swell = saturate(streak);
    float outer = smoothstep(-(1.1 + 1.8 * swell), -0.5, d);
    col = lerp(col, light, outer * saturate(0.3 + streak * 1.1));
    float a = saturate(0.5 - d);
    return float4(saturate(col) * a, a);
}
'@

$script:TrayGlassSource = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;

public class GamingLiquid : ShaderEffect
{
    public static readonly DependencyProperty InputProperty = RegisterPixelShaderSamplerProperty("Input", typeof(GamingLiquid), 0);
    public static readonly DependencyProperty FrostProperty = RegisterPixelShaderSamplerProperty("Frost", typeof(GamingLiquid), 1);
    public static readonly DependencyProperty PaneSizeProperty = DependencyProperty.Register("PaneSize", typeof(System.Windows.Point), typeof(GamingLiquid), new UIPropertyMetadata(new System.Windows.Point(1, 1), PixelShaderConstantCallback(0)));
    public static readonly DependencyProperty RadiusProperty = DependencyProperty.Register("Radius", typeof(double), typeof(GamingLiquid), new UIPropertyMetadata(24.0, PixelShaderConstantCallback(1)));
    private static PixelShader shader;

    public GamingLiquid(System.Windows.Point size, double radius, ImageSource frost)
    {
        PixelShader = shader;
        UpdateShaderValue(InputProperty);
        PaneSize = size;
        Radius = radius;
        SetFrost(frost);
        UpdateShaderValue(PaneSizeProperty);
        UpdateShaderValue(RadiusProperty);
    }
    public System.Windows.Point PaneSize { get { return (System.Windows.Point)GetValue(PaneSizeProperty); } set { SetValue(PaneSizeProperty, value); } }
    public double Radius { get { return (double)GetValue(RadiusProperty); } set { SetValue(RadiusProperty, value); } }
    public void SetFrost(ImageSource s) { SetValue(FrostProperty, new ImageBrush(s)); }

    [ComImport, Guid("8BA5FB08-5195-40e2-AC58-0D989C3A0102"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IBlob { [PreserveSig] IntPtr Pointer(); [PreserveSig] IntPtr Size(); }
    [DllImport("d3dcompiler_47.dll", CharSet = CharSet.Ansi)]
    private static extern int D3DCompile(byte[] src, IntPtr size, string name, IntPtr defines, IntPtr include, string entry, string target, uint f1, uint f2, out IBlob code, out IBlob errors);

    private static byte[] Bytes(IBlob b) { byte[] r = new byte[(int)b.Size()]; Marshal.Copy(b.Pointer(), r, 0, r.Length); return r; }

    // Boş metin = hazır; aksi halde neden kullanılamadığı.
    public static string Prepare(string hlsl)
    {
        if (shader != null) return "";
        if (!RenderCapability.IsPixelShaderVersionSupported(3, 0)) return "Ekran kartı ps_3_0 desteklemiyor.";
        byte[] src = Encoding.ASCII.GetBytes(hlsl);
        IBlob code, err;
        int hr = D3DCompile(src, (IntPtr)src.Length, "liquid", IntPtr.Zero, IntPtr.Zero, "main", "ps_3_0", 0x8000, 0, out code, out err);
        if (hr < 0) return err != null ? Encoding.ASCII.GetString(Bytes(err)) : "D3DCompile " + hr;
        PixelShader ps = new PixelShader();
        ps.SetStreamSource(new MemoryStream(Bytes(code)));
        ps.Freeze();
        shader = ps;
        return "";
    }
}

public static class GamingBackdrop
{
    private const int Down = 4, LiveMs = 250;
    private static BitmapSource clear, frost;
    private static Rectangle area;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern uint PrivateExtractIcons(string file, int index, int cx, int cy, IntPtr[] icons, uint[] ids, uint count, uint flags);
    [DllImport("user32.dll")]
    private static extern bool DestroyIcon(IntPtr h);
    [DllImport("user32.dll")]
    private static extern bool SetWindowDisplayAffinity(IntPtr h, uint mode);
    [DllImport("dwmapi.dll")]
    private static extern int DwmFlush();
    [DllImport("user32.dll")] private static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] private static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("user32.dll")] private static extern short GetAsyncKeyState(int key);
    [DllImport("gdi32.dll")] private static extern int SetStretchBltMode(IntPtr dc, int mode);
    [DllImport("gdi32.dll")] private static extern bool StretchBlt(IntPtr to, int x, int y, int w, int h, IntPtr from, int sx, int sy, int sw, int sh, int op);

    // PrintScreen veya Win+Shift(+S): kullanıcı ekran görüntüsü alıyor.
    private static bool Snapping()
    {
        return GetAsyncKeyState(0x2C) != 0 || (GetAsyncKeyState(0x10) < 0 && (GetAsyncKeyState(0x5B) < 0 || GetAsyncKeyState(0x5C) < 0));
    }

    private static byte[] Pixels(Bitmap b, out int stride)
    {
        BitmapData d = b.LockBits(new Rectangle(0, 0, b.Width, b.Height), ImageLockMode.ReadOnly, System.Drawing.Imaging.PixelFormat.Format32bppRgb);
        stride = d.Stride;
        byte[] p = new byte[stride * b.Height];
        Marshal.Copy(d.Scan0, p, 0, p.Length);
        b.UnlockBits(d);
        return p;
    }

    private static void Box(byte[] src, byte[] dst, int w, int h, int stride, int step, int line, int count, int lines, int r)
    {
        for (int y = 0; y < lines; y++)
            for (int c = 0; c < 3; c++)
            {
                int o = y * line + c, sum = 0;
                for (int i = -r; i <= r; i++) sum += src[o + Math.Max(0, Math.Min(count - 1, i)) * step];
                for (int x = 0; x < count; x++)
                {
                    dst[o + x * step] = (byte)(sum / (2 * r + 1));
                    sum += src[o + Math.Min(count - 1, x + r + 1) * step] - src[o + Math.Max(0, x - r) * step];
                }
            }
    }

    private class Shot { public Rectangle Area; public BitmapSource Clear, Frost; }

    private static void Blur(byte[] s, int w, int h, int stride, int r)
    {
        byte[] t = new byte[s.Length];
        for (int i = 0; i < 3; i++)
        {
            Box(s, t, w, h, stride, 4, stride, w, h, r);
            Box(t, s, w, h, stride, stride, 4, h, w, r);
        }
    }

    private static BitmapSource Freeze(byte[] p, int w, int h, int stride)
    {
        BitmapSource b = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgr32, null, p, stride);
        b.Freeze();
        return b;
    }

    // hide: çekim sırasında görüntüden çıkarılacak kendi penceremiz.
    private static byte[] Grab(IntPtr hide, Rectangle r, out int w, out int h, out int stride)
    {
        w = Math.Max(1, r.Width / Down); h = Math.Max(1, r.Height / Down);
        using (Bitmap small = new Bitmap(w, h, System.Drawing.Imaging.PixelFormat.Format32bppRgb))
        {
            try
            {
                if (hide != IntPtr.Zero)
                {
                    if (!SetWindowDisplayAffinity(hide, 0x11)) throw new InvalidOperationException("Pencere çekimden çıkarılamadı.");
                    DwmFlush(); DwmFlush();
                }
                // Küçültme tek adımda ekran sürücüsünde yapılır; pencere daha kısa süre gizli kalır.
                using (Graphics g = Graphics.FromImage(small))
                {
                    IntPtr screen = GetDC(IntPtr.Zero), to = g.GetHdc();
                    try { SetStretchBltMode(to, 4); StretchBlt(to, 0, 0, w, h, screen, r.X, r.Y, r.Width, r.Height, 0x00CC0020); }
                    finally { g.ReleaseHdc(to); ReleaseDC(IntPtr.Zero, screen); }
                }
            }
            finally { if (hide != IntPtr.Zero) SetWindowDisplayAffinity(hide, 0); }
            return Pixels(small, out stride);
        }
    }

    private static Shot Make(Rectangle r, byte[] s, int w, int h, int stride)
    {
        Shot o = new Shot();
        o.Area = r;
        Blur(s, w, h, stride, 2);
        o.Clear = Freeze(s, w, h, stride);
        Blur(s, w, h, stride, 6);
        o.Frost = Freeze(s, w, h, stride);
        return o;
    }

    private static void Use(Shot o) { area = o.Area; clear = o.Clear; frost = o.Frost; }

    public static void Capture()
    {
        int w, h, stride;
        Rectangle r = System.Windows.Forms.SystemInformation.VirtualScreen;
        byte[] s = Grab(IntPtr.Zero, r, out w, out h, out stride);
        Use(Make(r, s, w, h, stride));
    }

    public static string LiveError = "";

    // Pencere görünür olduğu sürece camı tazeler. İş arka planda yapılır; ekran aynıysa çizilmez.
    public static void Attach(Window win, System.Windows.Shapes.Rectangle pane, double radius)
    {
        int turn = 0;
        win.IsVisibleChanged += delegate
        {
            int mine = Interlocked.Increment(ref turn);
            if (!win.IsVisible) return;
            IntPtr h = new System.Windows.Interop.WindowInteropHelper(win).Handle;
            Thread th = new Thread(delegate()
            {
                byte[] last = null;
                int wait = LiveMs;
                try
                {
                    while (true)
                    {
                        // Ekran görüntüsü alınırken 2 sn dokunma ki pencere görüntüde çıksın.
                        for (int left = wait; left > 0; left -= 20)
                        {
                            Thread.Sleep(20);
                            if (Snapping()) left = 2000;
                            if (Thread.VolatileRead(ref turn) != mine) return;
                        }
                        int w, ht, stride;
                        Rectangle r = System.Windows.Forms.SystemInformation.VirtualScreen;
                        byte[] s = Grab(h, r, out w, out ht, out stride);
                        if (last != null && last.Length == s.Length && Same(last, s)) { wait = LiveMs * 2; continue; }
                        wait = LiveMs;
                        last = (byte[])s.Clone();
                        Shot o = Make(r, s, w, ht, stride);
                        pane.Dispatcher.BeginInvoke(new Action(delegate
                        {
                            if (Thread.VolatileRead(ref turn) != mine) return;
                            Use(o);
                            Apply(pane, radius);
                        }));
                    }
                }
                // Pencere kapandıysa veya çekim olmazsa son görüntü kalır.
                catch (Exception e) { if (Thread.VolatileRead(ref turn) == mine) LiveError = e.Message; }
            });
            th.IsBackground = true;
            th.Priority = ThreadPriority.BelowNormal;
            th.Start();
        };
    }

    private static bool Same(byte[] a, byte[] b)
    {
        for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
        return true;
    }

    private static BitmapSource Cut(BitmapSource s, double x, double y, double w, double h)
    {
        int cw = Math.Max(1, Math.Min(s.PixelWidth, (int)Math.Round(w))), ch = Math.Max(1, Math.Min(s.PixelHeight, (int)Math.Round(h)));
        int cx = Math.Max(0, Math.Min(s.PixelWidth - cw, (int)Math.Round(x))), cy = Math.Max(0, Math.Min(s.PixelHeight - ch, (int)Math.Round(y)));
        CroppedBitmap c = new CroppedBitmap(s, new Int32Rect(cx, cy, cw, ch));
        c.Freeze();
        return c;
    }

    // Camın arkasına, pencerenin ekrandaki yerine denk gelen parçayı koyar.
    public static bool Apply(System.Windows.Shapes.Rectangle pane, double radius)
    {
        if (clear == null || pane.ActualWidth < 1 || PresentationSource.FromVisual(pane) == null) return false;
        System.Windows.Point a = pane.PointToScreen(new System.Windows.Point(0, 0));
        System.Windows.Point b = pane.PointToScreen(new System.Windows.Point(pane.ActualWidth, pane.ActualHeight));
        double x = a.X - area.X, y = a.Y - area.Y, w = b.X - a.X, h = b.Y - a.Y;
        pane.Fill = new ImageBrush(Cut(clear, x / Down, y / Down, w / Down, h / Down));
        BitmapSource f = Cut(frost, x / Down, y / Down, w / Down, h / Down);
        GamingLiquid fx = pane.Effect as GamingLiquid;
        if (fx == null) pane.Effect = new GamingLiquid(new System.Windows.Point(pane.ActualWidth, pane.ActualHeight), radius, f);
        else fx.SetFrost(f);
        return true;
    }

    public static ImageSource FileIcon(string file)
    {
        IntPtr[] h = new IntPtr[1];
        uint n = PrivateExtractIcons(file, 0, 64, 64, h, new uint[1], 1, 0);
        if (n == 0 || n == 0xFFFFFFFF || h[0] == IntPtr.Zero) return null;
        try
        {
            BitmapSource s = System.Windows.Interop.Imaging.CreateBitmapSourceFromHIcon(h[0], Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
            s.Freeze();
            return s;
        }
        finally { DestroyIcon(h[0]); }
    }
}
'@

$script:GlassShell = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="__TITLE__" Width="__W__" Height="__H__"
        WindowStyle="None" AllowsTransparency="True" ResizeMode="NoResize" WindowStartupLocation="CenterScreen"
        Background="Transparent" Foreground="#F2F5FF" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" UseLayoutRounding="True">
  <Window.Resources>
    <SolidColorBrush x:Key="Pill" Color="#FF7FB5FF"/>
    <SolidColorBrush x:Key="Line" Color="#2EFFFFFF"/>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="#F2F5FF"/><Setter Property="Background" Value="#1EFFFFFF"/>
      <Setter Property="Padding" Value="18,0"/><Setter Property="Height" Value="38"/><Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Grid>
          <Border CornerRadius="13" Background="{TemplateBinding Background}"/>
          <Border x:Name="h" CornerRadius="13" Background="#22FFFFFF" Opacity="0"/>
          <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="h" Property="Opacity" Value="1"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="h" Property="Opacity" Value="1"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="h" Property="Background" Value="#40FFFFFF"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Main" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="{StaticResource Pill}"/><Setter Property="Foreground" Value="#0A1830"/><Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Icon" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/><Setter Property="FontSize" Value="19"/><Setter Property="Background" Value="Transparent"/>
      <Setter Property="Width" Value="48"/><Setter Property="Height" Value="42"/><Setter Property="Padding" Value="0"/><Setter Property="Margin" Value="5,0"/>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Foreground" Value="#F2F5FF"/><Setter Property="CaretBrush" Value="White"/><Setter Property="Height" Value="42"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TextBox">
        <Border x:Name="b" CornerRadius="14" Background="#40000000" BorderBrush="{StaticResource Line}" BorderThickness="1">
          <Grid Margin="14,0">
            <TextBlock x:Name="cue" Text="{TemplateBinding Tag}" Opacity="0.55" VerticalAlignment="Center" IsHitTestVisible="False" Visibility="Collapsed"/>
            <ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center"/>
          </Grid>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="Text" Value=""><Setter TargetName="cue" Property="Visibility" Value="Visible"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#907FB5FF"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/><Setter Property="MinWidth" Value="6"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Track x:Name="PART_Track" IsDirectionReversed="True">
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="2" Margin="2,0,0,0" Background="#50FFFFFF"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
        </Track>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ListBox">
      <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Foreground" Value="#F2F5FF"/>
      <Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Disabled"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
    </Style>
    <Style TargetType="ListBoxItem">
      <Setter Property="FontSize" Value="16"/><Setter Property="Opacity" Value="0.6"/>
      <Setter Property="Foreground" Value="#F2F5FF"/><Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Border Margin="0,0,0,2" Padding="12,0" MinHeight="44" Background="Transparent"><ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <MultiDataTrigger>
            <MultiDataTrigger.Conditions>
              <Condition Binding="{Binding IsMouseOver, RelativeSource={RelativeSource Self}}" Value="True"/>
              <Condition Binding="{Binding IsSelected, RelativeSource={RelativeSource Self}}" Value="False"/>
              <Condition Binding="{Binding SelectionMode, RelativeSource={RelativeSource AncestorType=ListBox}}" Value="Extended"/>
            </MultiDataTrigger.Conditions>
            <Setter Property="FontSize" Value="21"/><Setter Property="Opacity" Value="0.9"/>
            <MultiDataTrigger.EnterActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetProperty="FontSize" From="17" To="21" Duration="0:0:0.12" FillBehavior="Stop"/></Storyboard></BeginStoryboard></MultiDataTrigger.EnterActions>
          </MultiDataTrigger>
          <Trigger Property="IsSelected" Value="True">
            <Setter Property="FontSize" Value="21"/><Setter Property="Opacity" Value="1"/><Setter Property="FontWeight" Value="SemiBold"/>
            <Trigger.EnterActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetProperty="FontSize" From="17" To="21" Duration="0:0:0.12" FillBehavior="Stop"/></Storyboard></BeginStoryboard></Trigger.EnterActions>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid Margin="26">
    <Border CornerRadius="24" Background="#FF0B0E16" Margin="2"><Border.Effect><DropShadowEffect BlurRadius="26" ShadowDepth="4" Direction="270" Opacity="0.65"/></Border.Effect></Border>
    <Border x:Name="Solid" CornerRadius="24" Background="#FF141824" BorderBrush="#50FFFFFF" BorderThickness="1"/>
    <Rectangle x:Name="Pane"/>
    <Grid Margin="18,16,18,16">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <TextBlock x:Name="Head" Text="__TITLE__" FontSize="17" FontWeight="SemiBold" HorizontalAlignment="Center" Margin="0,2,0,16"/>
      <Grid Grid.Row="1">__BODY__</Grid>
    </Grid>
  </Grid>
</Window>
'@

$script:GlassListBody = @'
<Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
<Image x:Name="Logo" Height="46" Margin="0,2,0,12" HorizontalAlignment="Center" RenderOptions.BitmapScalingMode="HighQuality"/>
<TextBox x:Name="Search" Grid.Row="1">
  <TextBox.Style><Style TargetType="TextBox" BasedOn="{StaticResource {x:Type TextBox}}">
    <Setter Property="Margin" Value="0,0,0,10"/>
    <Style.Triggers><Trigger Property="Text" Value="">
      <Setter Property="Height" Value="0"/><Setter Property="Opacity" Value="0"/><Setter Property="Margin" Value="0"/>
    </Trigger></Style.Triggers>
  </Style></TextBox.Style>
</TextBox>
<ListBox x:Name="List" Grid.Row="2">
  <ListBox.ItemTemplate><DataTemplate>
    <Grid Height="54">
      <Grid.ColumnDefinitions><ColumnDefinition Width="52"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <Border x:Name="Tile" Width="38" Height="38" HorizontalAlignment="Left" CornerRadius="10" Background="{Binding Tint}" Visibility="Collapsed">
        <TextBlock Text="{Binding Letter}" Foreground="White" FontSize="17" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
      <Border Width="38" Height="38" HorizontalAlignment="Left" CornerRadius="10" RenderOptions.BitmapScalingMode="HighQuality"><Border.Background><ImageBrush ImageSource="{Binding Icon}"/></Border.Background></Border>
      <TextBlock Grid.Column="1" Text="{Binding Name}" FontWeight="SemiBold" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
      <TextBlock Grid.Column="2" Text="{Binding Detail}" FontSize="13" Opacity="0.7" Margin="12,0,0,0" VerticalAlignment="Center"/>
      <Ellipse x:Name="Run" Grid.Column="3" Width="9" Height="9" Margin="12,0,2,0" Fill="#FF35D07F" Stroke="#60000000" StrokeThickness="0.5" ToolTip="Açık"/>
    </Grid>
    <DataTemplate.Triggers>
      <DataTrigger Binding="{Binding Status}" Value=""><Setter TargetName="Run" Property="Visibility" Value="Collapsed"/></DataTrigger>
      <DataTrigger Binding="{Binding Icon}" Value="{x:Null}"><Setter TargetName="Tile" Property="Visibility" Value="Visible"/></DataTrigger>
    </DataTemplate.Triggers>
  </DataTemplate></ListBox.ItemTemplate>
</ListBox>
<Border Grid.Row="3" Height="1" Background="{StaticResource Line}" Margin="4,10,4,8"/>
<StackPanel Grid.Row="4">
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
    <Button x:Name="Add" Style="{StaticResource Icon}" Content="&#xE710;" ToolTip="Oyun ekle"/>
    <Button x:Name="Delete" Style="{StaticResource Icon}" Content="&#xE74D;" ToolTip="Listeden sil (Del)"/>
    <Button x:Name="Mic" Style="{StaticResource Icon}" Content="&#xE720;" ToolTip="Sesle başlat (Ctrl+Alt+V basılı tutun)"/>
    <Button x:Name="Keys" Style="{StaticResource Icon}" Content="&#xE713;" ToolTip="Ayarlar"/>
    <Button x:Name="Hide" Style="{StaticResource Icon}" Content="&#xE711;" ToolTip="Kapat (Esc)"/>
  </StackPanel>
  <TextBlock x:Name="Hint" FontSize="12" Opacity="0.62" HorizontalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,6,0,0"/>
</StackPanel>
<Border x:Name="MenuHost" Grid.RowSpan="5" CornerRadius="24" Margin="-18,-16" Background="#8C05070D" Visibility="Collapsed">
  <Border Width="320" CornerRadius="20" Background="#F2131826" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="14" HorizontalAlignment="Center" VerticalAlignment="Center">
    <StackPanel>
      <TextBlock x:Name="MenuTitle" FontSize="16" FontWeight="SemiBold" TextAlignment="Center" TextWrapping="Wrap" Margin="4,4,4,10"/>
      <TextBlock x:Name="MenuText" FontSize="13" Opacity="0.75" TextAlignment="Center" TextWrapping="Wrap" Margin="4,0,4,12"/>
      <ListBox x:Name="MenuList"/>
    </StackPanel>
  </Border>
</Border>
<Border x:Name="DropZone" Grid.RowSpan="5" CornerRadius="16" Background="#D0101A30" BorderBrush="{StaticResource Pill}" BorderThickness="2" IsHitTestVisible="False" Visibility="Collapsed">
  <TextBlock Text="Eklemek için buraya bırakın" FontSize="20" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
</Border>
'@

$script:GlassAddBody = @'
<StackPanel>
  <TextBlock Text="Dosya yolu" Margin="4,4,0,6"/>
  <DockPanel><Button x:Name="Browse" Content="Gözat…" DockPanel.Dock="Right" Height="40" Margin="8,0,0,0"/><TextBox x:Name="Path"/></DockPanel>
  <TextBlock x:Name="Status" Margin="4,6,0,0" MinHeight="20" FontSize="13" TextTrimming="CharacterEllipsis"/>
  <TextBlock Text="Oyun adı (isteğe bağlı)" Margin="4,8,0,6"/>
  <TextBox x:Name="GameName" Tag="Boş bırakılırsa dosya adından alınır"/>
  <TextBlock x:Name="Err" Margin="4,8,0,0" Foreground="#FFFF9C94" TextWrapping="Wrap"/>
  <TextBlock x:Name="DeskTitle" Text="Masaüstündeki kısayollar (Ctrl ile birden çok seçilir)" Margin="4,8,0,8"/>
  <ListBox x:Name="Desk" SelectionMode="Extended" Height="184" Margin="0,0,-8,0"/>
</StackPanel>
<StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Bottom">
  <Button x:Name="Ok" Content="Ekle" Style="{StaticResource Main}" IsDefault="True" IsEnabled="False"/><Button x:Name="Cancel" Content="İptal" Margin="0" IsCancel="True"/>
</StackPanel>
'@

$script:GlassHiddenBody = @'
<Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
<TextBlock x:Name="Info" Margin="4,0,0,10"/>
<ListBox x:Name="List" Grid.Row="1" SelectionMode="Extended" Margin="0,0,-8,10"/>
<StackPanel Grid.Row="2" Orientation="Horizontal" HorizontalAlignment="Right">
  <Button x:Name="Restore" Content="Geri getir" Style="{StaticResource Main}"/><Button x:Name="Cancel" Content="Kapat" Margin="0" IsCancel="True"/>
</StackPanel>
'@

$script:GlassToastBody = @'
<StackPanel VerticalAlignment="Center">
  <TextBlock x:Name="Title1" FontSize="18" FontWeight="SemiBold" TextAlignment="Center" TextTrimming="CharacterEllipsis"/>
  <TextBlock x:Name="Text1" FontSize="13" Opacity="0.75" TextAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,4,0,0"/>
</StackPanel>
'@

$script:GlassFolderBody = @'
<StackPanel>
  <TextBlock TextWrapping="Wrap" TextAlignment="Center" Margin="8,0,8,0" LineHeight="21" Text="Oyunlarınızı tek bir klasörde tutuyorsanız seçin. İçindeki oyunlar listeye gelir; klasöre eklenen ve silinen oyunlara göre liste kendiliğinden değişir."/>
  <TextBlock TextWrapping="Wrap" TextAlignment="Center" Margin="8,10,8,0" Opacity="0.65" FontSize="13" Text="Başka yerdeki oyunları her zaman elle ekleyebilirsiniz. Bu seçim Ayarlar'dan değişir."/>
  <TextBlock x:Name="Err" TextWrapping="Wrap" TextAlignment="Center" Margin="8,10,8,0" Foreground="#FFFF9A8A" FontSize="13"/>
</StackPanel>
<StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Bottom">
  <Button x:Name="Skip" Content="Yok, tek tek ekleyeceğim"/><Button x:Name="Pick" Content="Klasör seç…" Margin="0" Style="{StaticResource Main}"/>
</StackPanel>
'@

$script:GlassKeysBody = @'
<StackPanel>
  <TextBlock Text="Oyun klasörü" FontWeight="SemiBold" Margin="4,2,0,6"/>
  <DockPanel><Button x:Name="DirOff" Content="Kaldır" DockPanel.Dock="Right" Height="42" Margin="8,0,0,0"/><Button x:Name="DirSet" Height="42" Margin="0" FontWeight="SemiBold"/></DockPanel>
  <TextBlock Text="Klavye" FontWeight="SemiBold" Margin="4,18,0,6"/>
  <DockPanel><Button x:Name="KeyOff" Content="Devre dışı" DockPanel.Dock="Right" Height="42" Margin="8,0,0,0"/><Button x:Name="KeySet" Height="42" Margin="0" FontWeight="SemiBold"/></DockPanel>
  <TextBlock Text="Oyun kolu" FontWeight="SemiBold" Margin="4,18,0,6"/>
  <DockPanel><Button x:Name="PadOff" Content="Devre dışı" DockPanel.Dock="Right" Height="42" Margin="8,0,0,0"/><Button x:Name="PadSet" Height="42" Margin="0" FontWeight="SemiBold"/></DockPanel>
  <TextBlock Text="Mikrofon (değiştirmek için tıklayın)" FontWeight="SemiBold" Margin="4,18,0,6"/>
  <Button x:Name="MicSet" Height="42" Margin="0" FontWeight="SemiBold"/>
  <TextBlock x:Name="Info" Margin="4,16,4,0" TextWrapping="Wrap" Opacity="0.75"/>
</StackPanel>
<Button x:Name="LangSet" HorizontalAlignment="Left" VerticalAlignment="Bottom" ToolTip="Türkçe / English"/>
<StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Bottom">
  <Button x:Name="Defaults" Content="Varsayılana dön"/><Button x:Name="Done" Content="Tamam" Margin="0" Style="{StaticResource Main}"/>
</StackPanel>
'@

function New-GlassWindow([string]$Title, [int]$W, [int]$H, [string]$Body, [switch]$Bare) {
    # +52: gölge için camın çevresindeki boşluk.
    $x = $script:GlassShell.Replace('__TITLE__', $Title).Replace('__W__', "$($W + 52)").Replace('__H__', "$($H + 52)").Replace('__BODY__', $Body)
    $x = [regex]::Replace($x, '(?<=\b(?:Text|Content|ToolTip|Tag)=")[^"{&]+(?=")', [System.Text.RegularExpressions.MatchEvaluator]{ param($m) L $m.Value })
    $win = [System.Windows.Markup.XamlReader]::Parse($x)
    if ($Bare) { $win.FindName('Head').Visibility = 'Collapsed' }
    $iconPath = Get-TrayIconPath
    if ($iconPath) { try { $win.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([uri]$iconPath, 'None', 'OnLoad') } catch { } }
    $win.Add_SourceInitialized({ param($s, $e) Set-TrayWindowIdentity (New-Object System.Windows.Interop.WindowInteropHelper($s)) })
    $win.Add_Loaded({ param($s, $e) Update-GlassPane $s })
    if ($script:T.Liquid) { [GamingBackdrop]::Attach($win, $win.FindName('Pane'), 24) }
    $win.Add_LocationChanged({ param($s, $e) if ($s.IsLoaded) { Update-GlassPane $s } })
    $win.Add_MouseLeftButtonDown({ param($s, $e) if (-not ($script:T.MenuOpen -and $s -eq $script:T.Form)) { try { $s.DragMove() } catch { } } })
    return $win
}

# Pencere görünmeden ÖNCE çağrılır; yoksa ekran görüntüsünde kendisi çıkar.
function Save-GlassBackdrop {
    if (-not $script:T.Liquid) { return }
    try { [GamingBackdrop]::Capture() } catch { Write-TrayLog ((L "Cam arka planı: ") + $_.Exception.Message) }
}

function Update-GlassPane($Window) {
    if (-not $script:T.Liquid) { return }
    try {
        if ([GamingBackdrop]::Apply($Window.FindName('Pane'), 24)) { $Window.FindName('Solid').Visibility = 'Collapsed' }
    } catch { Write-TrayLog ((L "Cam: ") + $_.Exception.Message) }
}

# WPF ve yerel türleri yükler; gölgelendirici olmazsa pencereler düz koyu zeminle açılır.
function Initialize-TrayUi {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing, PresentationFramework, PresentationCore, WindowsBase, WindowsFormsIntegration, System.Xaml
    if (-not ('GamingInputHost' -as [type])) {
        Add-Type -TypeDefinition $script:TrayInputSource -ReferencedAssemblies System.Windows.Forms
    }
    $script:T.VoiceOk = $false
    try {
        Add-Type -AssemblyName System.Speech
        if (-not ('GamingVoice' -as [type])) { Add-Type -TypeDefinition $script:TrayVoiceSource -ReferencedAssemblies System.Speech }
        $script:T.VoiceOk = ([GamingVoice]::FindCulture() -ne '')
    } catch { Write-TrayLog ((L "Sesli komut kapalı: ") + $_.Exception.Message) }
    $script:T.Liquid = $false
    try {
        if (-not ('GamingLiquid' -as [type])) {
            Add-Type -TypeDefinition $script:TrayGlassSource -ReferencedAssemblies System.Windows.Forms, System.Drawing, PresentationFramework, PresentationCore, WindowsBase, System.Xaml
        }
        $err = [GamingLiquid]::Prepare($script:LiquidShader)
        if ($err) { Write-TrayLog ((L "Cam efekti kapalı: ") + $err) } else { $script:T.Liquid = $true }
    } catch { Write-TrayLog ((L "Cam efekti kapalı: ") + $_.Exception.Message) }
}

# Kalıcı (modal) pencere açar. Aynı anda tek pencere: açıksa onu öne getirir ve $false döner.
function Show-GlassDialog($Window) {
    $t = $script:T
    $t.DialogOpen = $true
    $t.Dialog = $Window
    $back = $false
    try {
        # Liste camın arkasında karışıklık yapmasın: pencere açıkken gizlenir, sonra geri gelir.
        $back = $t.Form.IsVisible
        if ($back) {
            Hide-TrayList
            [GamingWindows]::WaitForDesktop()
        }
        $Window.Topmost = $true
        Save-GlassBackdrop
        [void]$Window.ShowDialog()
    } finally {
        $t.DialogOpen = $false
        $t.Dialog = $null
        if ($back -and -not $t.Exiting) {
            [GamingWindows]::WaitForDesktop()
            Show-TrayList
        }
    }
}

function Test-DialogBusy {
    $t = $script:T
    if (-not $t.DialogOpen) { return $false }
    try { [void]$t.Dialog.Activate() } catch { }
    return $true
}

# --- Tepsi: liste penceresi ----------------------------------------------------

function Get-TraySourceTint([string]$Source) {
    switch ($Source) {
        'Steam' { return '#B02F7FE0' }
        'Epic' { return '#B0B88A2E' }
        'Riot' { return '#B0CC4444' }
        'PSP' { return '#B02A9DAA' }
        default { return '#B0935AC8' }
    }
}

function Set-TrayStatus([string]$Text, [int]$Seconds) {
    $t = $script:T
    if ($null -eq $t.Hint) { return }
    if ([string]::IsNullOrEmpty($Text)) {
        $t.StatusUntil = $null
        $t.HintPad = ($null -ne $t.Input -and $t.Input.PadConnected)
        if ($t.HintPad) { $t.Hint.Text = (L 'A başlat   ·   X menü   ·   ') + $(if ($t.VoiceOk) { (L 'Y konuş   ·   ') }) + (L 'B kapat') }
        else { $t.Hint.Text = (L 'Aramak için yazın   ·   Enter başlat   ·   Esc kapat') }
        return
    }
    $t.Hint.Text = $Text
    $t.StatusUntil = (Get-Date).AddSeconds($Seconds)
}

function Get-TrayRunningText([string]$Key) {
    $r = $script:T.Running
    if ($null -ne $r -and $r.ContainsKey($Key) -and $r[$Key]) { return (L '● açık') }
    return ''
}

function Update-TrayRunning {
    $g = $script:T.Grid
    if ($null -eq $g) { return }
    foreach ($row in $g.Items) { $row.Status = Get-TrayRunningText ([string]$row.Game.Key) }
}

function Select-TrayRow([int]$Index) {
    $g = $script:T.Grid
    $g.SelectedIndex = $Index
    if ($Index -ge 0) { $g.ScrollIntoView($g.SelectedItem) }
}

# Oyunun kendi exe simgesi; yoksa $null (harfli kutu gösterilir). Bir kez okunur.
function Get-TrayGameIcon($Game) {
    $cache = $script:T.Icons
    foreach ($n in @('DirectExe', 'Exe')) {
        $exe = [string](Get-NoteProperty $Game $n '')
        if (-not $exe) { continue }
        if (-not $cache.ContainsKey($exe)) {
            $cache[$exe] = $null
            try { if (Test-FileExistsSafe $exe) { $cache[$exe] = [GamingBackdrop]::FileIcon($exe) } } catch { }
        }
        if ($null -ne $cache[$exe]) { return $cache[$exe] }
    }
    return $null
}

# Listeyi (süzgece göre) yeniden doldurur. -Keep: önceki seçimi (anahtar) korur.
function Update-TrayGrid([switch]$Keep) {
    $t = $script:T
    $g = $t.Grid
    if ($null -eq $g) { return }
    $selKey = $null
    if ($Keep -and $null -ne $g.SelectedItem) { $selKey = [string]$g.SelectedItem.Game.Key }
    # Sayı yazıldıysa tam listedeki o numaralı oyun en üstte ve seçili gelir (Get-TrayFilteredGames).
    $items = @(Get-TrayFilteredGames $t.Games ([string]$t.Search.Text).Trim())
    $g.Items.Clear()
    $pick = 0
    foreach ($it in $items) {
        $game = $it.Game
        $name = [string]$game.Name
        $row = New-Object GamingRow
        $row.Game = $game
        $row.Number = [string]$it.Number
        $row.Name = $name
        $row.Letter = $name.Substring(0, [Math]::Min(1, $name.Length)).ToUpper()
        $row.Source = [string]$game.Source
        $row.Icon = Get-TrayGameIcon $game
        $row.Tint = Get-TraySourceTint ([string]$game.Source)
        $row.Time = [string](Get-NoteProperty $game 'PlayLabel' '')
        $row.Detail = @(@($row.Source, $row.Time) | Where-Object { $_ -and $_ -notin 'Manual', 'Folder' }) -join '  ·  '
        $row.Status = Get-TrayRunningText ([string]$game.Key)
        $idx = $g.Items.Add($row)
        if ($selKey -and ([string]$game.Key -eq $selKey)) { $pick = $idx }
    }
    if ($g.Items.Count -gt 0) { Select-TrayRow $pick }
}

function Move-TraySelection([int]$Delta) {
    $g = $script:T.Grid
    if ($null -eq $g -or $g.Items.Count -eq 0) { return }
    Select-TrayRow ([Math]::Max(0, [Math]::Min($g.Items.Count - 1, $g.SelectedIndex + $Delta)))
}

function Show-TrayList {
    $t = $script:T
    $f = $t.Form
    if ($null -eq $f) { return }
    if (Test-DialogBusy) { return }
    [GamingWindows]::FrontTicket++
    $t.Search.Text = ''
    if ($t.MenuOpen) { Close-TrayMenuPanel }
    Update-TrayGrid -Keep
    $t.MouseAt = [System.Windows.Forms.Cursor]::Position
    if (-not $f.IsVisible) {
        Save-GlassBackdrop
        $f.Show()
        Update-GlassPane $f
    }
    if ($f.WindowState -eq [System.Windows.WindowState]::Minimized) { $f.WindowState = [System.Windows.WindowState]::Normal }
    $h = (New-Object System.Windows.Interop.WindowInteropHelper($f)).Handle
    if ($null -ne $t.Input) { $t.Input.ListHandle = $h }
    # Başka pencerenin arkasında kalmasın: kısa süre Topmost + öne getir.
    $f.Topmost = $true
    $f.Topmost = $false
    [void]$f.Activate()
    [void][GamingWindows]::ForceForeground($h)
    [void]$t.Search.Focus()
    Start-TrayReload
    $t.LastRunning = [datetime]::MinValue
}

function Hide-TrayList {
    $f = $script:T.Form
    if ($null -ne $script:T.Voice -and $script:T.Voice.Listening) {
        $script:T.Voice.Cancel()
        Set-VoiceLook $false
        Hide-VoiceToast
    }
    if ($null -ne $f) { $f.Hide() }
}

function Get-TraySelectedGame {
    $g = $script:T.Grid
    if ($null -eq $g -or $null -eq $g.SelectedItem) { return $null }
    return $g.SelectedItem.Game
}

function Invoke-TrayLaunchSelected {
    $game = Get-TraySelectedGame
    if ($null -eq $game) { return }
    Start-TrayLaunch $game
    Hide-TrayList
}

# -Force: sürüyor olsa bile yeni yükleme başlat (silme/ekleme sonrası). Eski yüklemelerin sonucu atılır (LoadGen).
function Start-TrayReload([switch]$Force) {
    $t = $script:T
    if ($t.Loading -and -not $Force) { return }
    $t.Loading = $true
    $t.LoadGen = 1 + [int]$t.LoadGen
    if ($null -eq $t.LoadedAt) { Set-TrayStatus (L 'Oyunlar yükleniyor…') 60 }
    $script:TrayJobs += (Start-TrayJob $t.Pool 'load' $t.LoadGen $script:SelfPath)
}

function Start-TrayLaunch($Game) {
    $t = $script:T
    $key = [string]$Game.Key
    foreach ($j in @($script:TrayJobs)) {
        if ($j.Work -eq 'launch' -and [string]$j.Arg.Key -eq $key) { return }
    }
    $script:TrayJobs += (Start-TrayJob $t.Pool 'launch' $Game $script:SelfPath)
    [GamingWindows]::FrontTicket++
    $script:TrayJobs += (Start-TrayJob $t.Pool 'front' $Game $script:SelfPath)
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
                Write-TrayLog ((L "Liste yüklenemedi: ") + $Res.Error)
                Set-TrayStatus '' 0
                Show-TrayBalloon 'gaming' ((L "Oyun listesi yüklenemedi: ") + $Res.Error) $true
            } else {
                if ($null -eq $t.LoadedAt) { Set-TrayStatus '' 0 }
                $t.LoadedAt = Get-Date
                # Yalnızca değişince çiz: otomatik yenileme seçimi ve kaydırmayı bozmasın.
                $sig = @($Res.Output | ForEach-Object { '{0}|{1}|{2}|{3}' -f $_.Key, $_.Name, $_.PlayLabel, $_.Path }) -join "`n"
                if ($sig -cne $t.GamesSig) {
                    $t.GamesSig = $sig
                    $t.Games = @($Res.Output)
                    Update-TrayGrid -Keep
                }
                if (-not $t.PrewarmDone) {
                    $t.PrewarmDone = $true
                    # v5 kuralı: Riot oyunu kuruluysa ve istemci açık değilse gizli ön ısıtma.
                    try { [void](Invoke-RiotPrewarm $t.Games) } catch { Write-TrayLog ((L "Riot ön ısıtma: ") + $_.Exception.Message) }
                }
            }
        }
        'running' {
            $t.RunningBusy = $false
            if (-not $Res.Error) {
                foreach ($o in $Res.Output) {
                    if ($o -is [hashtable]) { $t.Running = $o; $t.RunningAt = $job.Started; Update-TrayRunning; break }
                }
            }
        }
        'close' {
            $msg = $(if ($Res.Error) { (L 'Kapatılamadı: ') + $Res.Error } else { [string]@($Res.Output)[0] })
            Write-TrayLog $msg
            Set-TrayStatus $msg 6
            if ($Res.Error) { Show-VoiceToast (L 'Kapatılamadı') $Res.Error 6; if ([GamingWindows]::FullscreenInFront()) { Invoke-VoiceSay 'Could not close the game' -Always } } else { Show-VoiceToast $msg '' 3 }
            $t.LastRunning = [datetime]::MinValue
        }
        'launch' {
            if ($Res.Error) {
                $nm = [string](Get-NoteProperty $job.Arg 'Name' '')
                Write-TrayLog ((L "Başlatılamadı ({0}): {1}") -f $nm, $Res.Error)
                Show-TrayBalloon 'gaming' ((L "Başlatılamadı: {0}`n{1}") -f $nm, $Res.Error) $true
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
                Show-TrayBalloon 'gaming' ((L "{0} başlatılıyor…") -f [string](Get-NoteProperty $j.Arg 'Name' '')) $false
            }
            $pending += $j
            continue
        }
        $res = Receive-TrayJob $j
        try { Complete-TrayJob $res } catch { Write-TrayLog ((L "İş tamamlama hatası: ") + $_.Exception.Message) }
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
        Complete-TrayVoice
        Update-VoicePlan
        if (-not $t.DirAsked -and $null -ne $t.LoadedAt -and -not $t.DialogOpen) {
            $t.DirAsked = $true
            # Zamanlayıcının içinde değil, hemen ardından açılır.
            if (-not (Test-GamesDirAsked)) {
                [void]$t.Form.Dispatcher.BeginInvoke([Action]{ try { Show-GamesDirQuestion } catch { Write-TrayLog ((L "Klasör sorusu: ") + $_.Exception.Message) } })
            }
        }
        $padNow = ($null -ne $t.Input -and $t.Input.PadConnected)
        if (($null -ne $t.StatusUntil -and (Get-Date) -gt $t.StatusUntil) -or
            ($null -eq $t.StatusUntil -and $padNow -ne $t.HintPad)) { Set-TrayStatus '' 0 }
        if ($t.Form.IsVisible -and -not $t.Loading -and $null -ne $t.LoadedAt -and ((Get-Date) - $t.LoadedAt).TotalSeconds -gt 4) { Start-TrayReload }
        if ($t.Form.IsVisible -and -not $t.RunningBusy -and @($t.Games).Count -gt 0 -and
            ((Get-Date) - $t.LastRunning).TotalSeconds -gt 3) {
            $t.RunningBusy = $true
            $t.LastRunning = Get-Date
            $script:TrayJobs += (Start-TrayJob $t.Pool 'running' @($t.Games) $script:SelfPath)
        }
    } catch {
        Write-TrayLog ((L "Zamanlayıcı hatası: ") + $_.Exception.Message)
    }
}

function New-TrayListForm {
    $t = $script:T
    $f = New-GlassWindow 'gaming' 600 560 $script:GlassListBody -Bare
    $t.Search = $f.FindName('Search')
    $t.Grid = $f.FindName('List')
    $t.Hint = $f.FindName('Hint')
    $t.MenuList = $f.FindName('MenuList')
    Enable-GlassDrop $f
    $iconPath = Get-TrayIconPath
    if ($iconPath) {
        try {
            $dec = [System.Windows.Media.Imaging.BitmapDecoder]::Create([uri]$iconPath, 'None', 'OnLoad')
            $f.FindName('Logo').Source = @($dec.Frames | Sort-Object PixelWidth -Descending)[0]
        } catch { Write-TrayLog ("Logo: " + $_.Exception.Message) }
    }

    $f.FindName('Add').Add_Click({ try { Show-AddGameDialog } catch { Write-TrayLog ((L "Ekle: ") + $_.Exception.Message) } })
    $f.FindName('Delete').Add_Click({ try { Invoke-TrayDeleteSelected } catch { Write-TrayLog ((L "Sil: ") + $_.Exception.Message) } })
    if (-not $t.VoiceOk) { $f.FindName('Mic').Visibility = 'Collapsed' }
    $f.FindName('Mic').Add_Click({ try { if ($null -ne $script:T.Voice -and $script:T.Voice.Listening) { Stop-TrayVoice -Now } else { Start-TrayVoice } } catch { Write-TrayLog ((L "Mikrofon: ") + $_.Exception.Message) } })
    $f.FindName('Keys').Add_Click({ try { Show-ShortcutDialog } catch { Write-TrayLog ((L "Kısayollar: ") + $_.Exception.Message) } })
    $f.FindName('Hide').Add_Click({ Hide-TrayList })

    $t.Search.Add_TextChanged({ try { Update-TrayGrid } catch { Write-TrayLog ((L "Süz: ") + $_.Exception.Message) } })
    $f.Add_PreviewKeyDown({
        param($s, $e)
        try {
            $box = $script:T.Search
            $key = [string]$e.Key
            if ($key -eq 'System' -and [string]$e.SystemKey -eq 'F10') { $key = 'Apps' }
            $done = $true
            switch ($key) {
                'Down' { Invoke-TrayInputAction 'down' }
                'Up' { Invoke-TrayInputAction 'up' }
                { $_ -in 'Next', 'PageDown' } { Invoke-TrayInputAction 'pagedown' }
                { $_ -in 'Prior', 'PageUp' } { Invoke-TrayInputAction 'pageup' }
                'Escape' { if (-not $script:T.MenuOpen -and $box.Text) { $box.Text = '' } else { Invoke-TrayInputAction 'close' } }
                'Apps' { Invoke-TrayInputAction 'menu' }
                { $_ -in 'Return', 'Enter' } {
                    # Tab ile bir düğmeye gelindiyse Enter o düğmenindir.
                    if (-not $script:T.MenuOpen -and $e.OriginalSource -is [System.Windows.Controls.Button]) { $done = $false } else { Invoke-TrayInputAction 'launch' }
                }
                'Delete' {
                    # Metin kutusunda silinecek karakter yoksa Delete = seçili oyunu sil.
                    if ($script:T.MenuOpen) { }
                    elseif ($box.SelectionLength -eq 0 -and $box.SelectionStart -ge $box.Text.Length) { Invoke-TrayDeleteSelected } else { $done = $false }
                }
                default { $done = $script:T.MenuOpen }
            }
            if ($done) { $e.Handled = $true }
        } catch { Write-TrayLog ((L "Tuş: ") + $_.Exception.Message) }
    })
    foreach ($l in $t.Grid, $t.MenuList) {
        $l.Add_PreviewMouseMove({
            param($s, $e)
            try { Select-TrayHover $s $e.OriginalSource } catch { Write-TrayLog ((L "Fare: ") + $_.Exception.Message) }
        })
    }
    # Tek sol tık başlatır. Basış burada tutulur ki pencere sürüklenmesin.
    $t.Grid.Add_PreviewMouseLeftButtonDown({
        param($s, $e)
        $row = $e.OriginalSource.DataContext
        $script:T.PressKey = ''
        if ($row -is [GamingRow]) { $script:T.PressKey = [string]$row.Game.Key; $e.Handled = $true }
    })
    $t.Grid.Add_PreviewMouseLeftButtonUp({
        param($s, $e)
        try {
            $row = $e.OriginalSource.DataContext
            $key = $script:T.PressKey
            $script:T.PressKey = ''
            if ($key -and $row -is [GamingRow] -and [string]$row.Game.Key -eq $key) {
                $script:T.Grid.SelectedItem = $row
                Invoke-TrayLaunchSelected
            } else { [void]$script:T.Search.Focus() }
        } catch { Write-TrayLog ((L "Tık: ") + $_.Exception.Message) }
    })
    $t.Grid.Add_PreviewMouseRightButtonUp({
        param($s, $e)
        try {
            $row = $e.OriginalSource.DataContext
            if ($row -is [GamingRow]) { $script:T.Grid.SelectedItem = $row; Open-TrayRowMenu }
        } catch { Write-TrayLog ((L "Sağ tık: ") + $_.Exception.Message) }
    })
    # Menü: öğeye tıklama çalıştırır, dışına tıklama kapatır.
    $f.FindName('MenuHost').Add_MouseLeftButtonUp({
        param($s, $e)
        try {
            $hit = [System.Windows.Controls.ItemsControl]::ContainerFromElement($script:T.MenuList, $e.OriginalSource)
            if ($hit) { $script:T.MenuList.SelectedItem = $hit; Invoke-TrayMenuItem }
            elseif ($e.OriginalSource -eq $s) { Close-TrayMenuPanel }
            [void]$script:T.Search.Focus()
        } catch { Write-TrayLog ((L "Menü: ") + $_.Exception.Message) }
    })
    $f.Add_Closing({
        param($s, $e)
        if (-not $script:T.Exiting) { $e.Cancel = $true; $s.Hide() }
    })
    # WinForms ileti döngüsünde WPF penceresinin klavye girdisi alması için gerekir.
    [System.Windows.Forms.Integration.ElementHost]::EnableModelessKeyboardInterop($f)
    return $f
}

# --- Tepsi: "Oyun ekle" penceresi ----------------------------------------------

# Bırakılan veya topluca seçilen dosyaları ekler, sonucu tek bildirimde gösterir.
function Add-TrayFiles([string[]]$Files) {
    $added = @(); $failed = @()
    foreach ($f in @($Files | ForEach-Object { Expand-GameFolder $_ })) {
        $r = Add-GameFromPath $f ''
        if ($r.Ok) { $added += $r.Name } else { $failed += ('{0}: {1}' -f [System.IO.Path]::GetFileName($f), $r.Message) }
    }
    if ($added.Count -gt 0) {
        Set-TrayStatus ((L 'Eklendi: ') + ($added -join ', ')) 6
        Start-TrayReload -Force
    }
    if ($failed.Count -gt 0) {
        Set-TrayStatus $failed[0] 8
        Show-TrayBalloon 'gaming' ((L "Eklenemedi:`n") + ($failed -join "`n")) $true
    }
}

# Pencerenin her yerine dosya, kısayol veya klasör bırakılabilir.
function Enable-GlassDrop($Window) {
    $Window.AllowDrop = $true
    $Window.Add_PreviewDragOver({
        param($s, $e)
        if (-not $e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { return }
        $e.Effects = $e.AllowedEffects -band [System.Windows.DragDropEffects]'Copy, Link'
        $e.Handled = $true
        $z = $s.FindName('DropZone')
        if ($z) { $z.Visibility = 'Visible' }
    })
    $Window.Add_PreviewDragLeave({
        param($s, $e)
        $z = $s.FindName('DropZone')
        if ($z) { $z.Visibility = 'Collapsed' }
    })
    $Window.Add_PreviewDrop({
        param($s, $e)
        try {
            $z = $s.FindName('DropZone')
            if ($z) { $z.Visibility = 'Collapsed' }
            $files = $e.Data.GetData([System.Windows.DataFormats]::FileDrop)
            if (-not $files) { return }
            $e.Handled = $true
            Add-TrayFiles ([string[]]$files)
            if ($s -eq $script:T.Dialog) { $s.Close() }
        } catch { Write-TrayLog ((L "Sürükle-bırak: ") + $_.Exception.Message) }
    })
}

function Update-AddDialogState {
    $t = $script:T
    $st = Test-AddPathStatus $t.AddPath.Text
    $t.AddStatus.Text = $st.Message
    $t.AddStatus.Foreground = $(if ($st.Ok) { '#FF9CF0B4' } else { '#FFFF9C94' })
    $t.AddBtn.IsEnabled = [bool]$st.Ok
    $t.AddErr.Text = ''
    if (-not $t.AddNameEdited) {
        $t.AddSuppress = $true
        try {
            if ($st.Ok) { $t.AddName.Text = $st.Name } else { $t.AddName.Text = '' }
        } finally { $t.AddSuppress = $false }
    }
}

function Show-AddFilePicker {
    $t = $script:T
    $ofd = New-Object Microsoft.Win32.OpenFileDialog
    $ofd.Title = (L 'Oyun dosyası seç')
    $ofd.Filter = (L 'Oyun dosyaları (*.exe; *.lnk; *.iso; *.cso; *.chd)|*.exe;*.lnk;*.iso;*.cso;*.chd|Tüm dosyalar (*.*)|*.*')
    # .lnk seçilirse kısayolun kendisi dönsün (hedefi değil): --add .lnk'i zaten destekler.
    $ofd.DereferenceLinks = $false
    try {
        $cur = Resolve-UserPath $t.AddPath.Text
        if ($cur) {
            $d = [System.IO.Path]::GetDirectoryName($cur)
            if ($d -and [System.IO.Directory]::Exists($d)) { $ofd.InitialDirectory = $d }
        }
    } catch { }
    if ($ofd.ShowDialog($t.Dialog)) { $t.AddPath.Text = $ofd.FileName }
}

function Show-AddGameDialog {
    $t = $script:T
    if (Test-DialogBusy) { return }
    $t.AddResult = $null
    $t.AddNameEdited = $false
    $t.AddSuppress = $false
    $dlg = New-GlassWindow (L 'Oyun ekle') 600 590 $script:GlassAddBody
    Enable-GlassDrop $dlg
    $t.AddPath = $dlg.FindName('Path')
    $t.AddName = $dlg.FindName('GameName')
    $t.AddStatus = $dlg.FindName('Status')
    $t.AddErr = $dlg.FindName('Err')
    $t.AddBtn = $dlg.FindName('Ok')

    $t.AddPath.Add_TextChanged({ try { Update-AddDialogState } catch { Write-TrayLog ("Ekle/yol: " + $_.Exception.Message) } })
    $t.AddName.Add_TextChanged({
        if (-not $script:T.AddSuppress) { $script:T.AddNameEdited = ($script:T.AddName.Text.Trim().Length -gt 0) }
    })
    $dlg.FindName('Browse').Add_Click({ try { Show-AddFilePicker } catch { Write-TrayLog ((L "Gözat: ") + $_.Exception.Message) } })
    $t.AddBtn.Add_Click({
        try {
            $tt = $script:T
            if ($tt.Desk.SelectedItems.Count -gt 1) {
                Add-TrayFiles @($tt.Desk.SelectedItems | ForEach-Object { [string]$_.Tag })
                $tt.Dialog.Close()
                return
            }
            $r = Add-GameFromPath $tt.AddPath.Text $tt.AddName.Text
            if ($r.Ok) { $tt.AddResult = $r; $tt.Dialog.Close() } else { $tt.AddErr.Text = $r.Message }
        } catch {
            Write-TrayLog ((L "Ekle: ") + $_.Exception.Message)
            $script:T.AddErr.Text = $_.Exception.Message
        }
    })
    $t.Desk = $dlg.FindName('Desk')
    foreach ($s in @(Get-DesktopShortcuts)) {
        $li = New-Object System.Windows.Controls.ListBoxItem
        $li.Content = $s.Name
        $li.ToolTip = $s.Target
        $li.Tag = $s.File
        [void]$t.Desk.Items.Add($li)
    }
    if ($t.Desk.Items.Count -eq 0) { $dlg.FindName('DeskTitle').Text = (L 'Masaüstünde eklenebilecek yeni kısayol yok.') }
    $t.Desk.Add_SelectionChanged({
        try {
            $tt = $script:T
            $n = $tt.Desk.SelectedItems.Count
            $tt.AddPath.IsEnabled = ($n -le 1)
            $tt.AddName.IsEnabled = ($n -le 1)
            $tt.AddBtn.Content = $(if ($n -gt 1) { ((L '{0} oyunu ekle') -f $n) } else { (L 'Ekle') })
            if ($n -eq 1) {
                $tt.AddNameEdited = $false
                $tt.AddPath.Text = [string]$tt.Desk.SelectedItem.Tag
                Update-AddDialogState
            } elseif ($n -gt 1) { $tt.AddBtn.IsEnabled = $true }
        } catch { Write-TrayLog ((L "Masaüstü listesi: ") + $_.Exception.Message) }
    })
    [void]$t.AddPath.Focus()
    Show-GlassDialog $dlg
    if ($null -ne $t.AddResult) {
        Show-TrayBalloon 'gaming' ((L "Eklendi: {0}") -f $t.AddResult.Name) $false
        # Yeni oyun listeye gelsin.
        Start-TrayReload -Force
    }
}

# --- Tepsi: sesli komut bildirimi ---------------------------------------------------
# Ekranın üst ortasında küçük cam şerit. Odağı almaz; oyun önde kalır.

function Show-VoiceToast([string]$Title, [string]$Text, [double]$Seconds) {
    $t = $script:T
    if ($null -eq $t.Toast) {
        $w = New-GlassWindow 'gaming' 440 88 $script:GlassToastBody -Bare
        $w.ShowActivated = $false; $w.ShowInTaskbar = $false; $w.Topmost = $true; $w.Focusable = $false
        $w.WindowStartupLocation = 'Manual'
        $w.Add_SourceInitialized({ param($s, $e) [GamingWindows]::NoActivate((New-Object System.Windows.Interop.WindowInteropHelper($s)).Handle) })
        $w.Add_PreviewMouseLeftButtonDown({ param($s, $e) $e.Handled = $true; Stop-VoicePlan })
        $t.Toast = $w
    }
    $w = $t.Toast
    $w.FindName('Title1').Text = $Title
    $w.FindName('Text1').Text = $Text
    $t.ToastUntil = (Get-Date).AddSeconds($Seconds)
    if (-not $w.IsVisible) {
        $a = [System.Windows.SystemParameters]::WorkArea
        $w.Left = $a.Left + ($a.Width - $w.Width) / 2
        $w.Top = $a.Top
        Save-GlassBackdrop
        $w.Show()
        Update-GlassPane $w
    }
    # Sonradan öne geçen tam ekran oyunun da üstünde kalsın.
    $w.Topmost = $false
    $w.Topmost = $true
}

function Hide-VoiceToast { if ($null -ne $script:T.Toast) { $script:T.Toast.Hide() } }

# Tam ekran oyun şeridi gizleyebilir: orada sonuç sesle de söylenir. Komutlar gibi İngilizce;
# yalnızca dinleme bittikten sonra konuşur ki mikrofon kendi sesimizi almasın.
function Invoke-VoiceSay([string]$Text, [switch]$Always) {
    $t = $script:T
    if (-not $t.VoiceQuiet -and -not $Always) { return }
    try {
        if ($null -eq $t.Speaker) {
            $s = New-Object System.Speech.Synthesis.SpeechSynthesizer
            $v = @($s.GetInstalledVoices() | Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.TwoLetterISOLanguageName -eq 'en' })
            if ($v.Count -eq 0) { $s.Dispose(); return }
            $s.SelectVoice($v[0].VoiceInfo.Name)
            $t.Speaker = $s
        }
        $t.Speaker.SpeakAsyncCancelAll()
        [void]$t.Speaker.SpeakAsync($Text)
    } catch { Write-TrayLog ((L 'Sesli yanıt: ') + $_.Exception.Message) }
}

function Stop-VoiceSay { try { if ($script:T.Speaker) { $script:T.Speaker.SpeakAsyncCancelAll() } } catch { } }

# Anlaşılan komut: 5 saniye sonra uygulanır. Esc, kolda B, şeride tıklama veya yeniden dinleme bozar.
function Start-VoicePlan([bool]$Close, $Game, [int]$Front) {
    $t = $script:T
    $t.VoicePlan = [pscustomobject]@{ Close = $Close; Game = $Game; Front = $Front; At = (Get-Date).AddSeconds(5); Shown = 0 }
    if ($null -ne $t.Input) { $t.Input.SetCancel($true) }
    Invoke-VoiceSay ('{0} {1} in 5 seconds' -f $(if ($Close) { 'Closing' } else { 'Starting' }), $(if ($Game) { $Game.Name } else { 'the game' }))
    Update-VoicePlan
}

function Clear-VoicePlan {
    $t = $script:T
    $t.VoicePlan = $null
    if ($null -ne $t.Input) { $t.Input.SetCancel($false) }
}

function Stop-VoicePlan {
    if ($null -eq $script:T.VoicePlan) { return }
    Clear-VoicePlan
    Show-VoiceToast (L 'İptal edildi') '' 1.5
    Invoke-VoiceSay 'Cancelled'
}

function Update-VoicePlan {
    $t = $script:T
    $p = $t.VoicePlan
    if ($null -eq $p) {
        if ($null -ne $t.ToastUntil -and (Get-Date) -gt $t.ToastUntil) { $t.ToastUntil = $null; Hide-VoiceToast }
        return
    }
    $left = [int][Math]::Ceiling(($p.At - (Get-Date)).TotalSeconds)
    if ($left -gt 0) {
        if ($left -eq $p.Shown) { return }
        $p.Shown = $left
        $what = $(if ($p.Game) { [string]$p.Game.Name } else { (L 'Açık oyun') })
        Show-VoiceToast $what ((L "{0} saniye içinde {1}   ·   İptal: Esc veya B") -f $left, $(if ($p.Close) { (L 'kapatılıyor') } else { (L 'başlatılıyor') })) 10
        return
    }
    Clear-VoicePlan
    Hide-VoiceToast
    if ($p.Close) { Start-TrayClose $p.Game $p.Front; return }
    Start-TrayLaunch $p.Game
    if ($t.Form.IsVisible) { Hide-TrayList }
}

# --- Tepsi: sesli komut -----------------------------------------------------------
# "Play / Launch <oyun>", "<oyun>", "Close <oyun>", "Close". Dinleme: Ctrl+Alt+V, kolda View+Y (listede Y) veya simge.
# Liste açılmaz: üstteki şerit gösterir, tam ekran oyunda işaret sesleri çalar ve sonuç sesle söylenir.

# Söylenebilecek adlar -> oyun. "Sekiro - Shadows Die Twice" için "Sekiro" da olur; iki oyuna uyan kısa ad atılır.
function Get-VoiceNames($Games) {
    $full = @{}; $short = @{}
    foreach ($g in @($Games)) {
        $n = [string]$g.Name
        foreach ($p in 'şsh', 'Şsh', 'çch', 'Çch', 'ıi', 'İi', 'ğg', 'Ğg', 'üu', 'Üu', 'öo', 'Öo') { $n = $n.Replace([string]$p[0], $p.Substring(1)) }
        $n = $n -creplace '(?<=[A-Za-z])(?=\d)', ' '
        $clean = { param($s) ((($s -creplace "[^A-Za-z0-9' ]", ' ') -replace '\s+', ' ')).Trim() }
        $all = & $clean $n
        if (-not $all) { continue }
        if (-not $full.ContainsKey($all)) { $full[$all] = $g }
        $head = & $clean (($n -split '\s+[-–]\s+|:')[0])
        foreach ($s in @($head, ($head -replace '\s+\d+$', ''), ($all -replace '\s+\d+$', '')) | Select-Object -Unique) {
            if (-not $s -or $s -ieq $all) { continue }
            if ($short.ContainsKey($s) -and $short[$s] -ne $g) { $short[$s] = $null } else { $short[$s] = $g }
        }
    }
    # Türkçe okunuşa yakın yazım: "Sekiro" -> "Sehkeeroh". İngilizce okunuşla birlikte denenir.
    foreach ($s in @($full.Keys) + @($short.Keys)) {
        $say = $s.ToLowerInvariant() -creplace 'i', 'ee' -creplace 'e(?!e)(?<!ee)', 'eh' -creplace 'o', 'oh' -creplace 'a', 'ah' -creplace 'u', 'oo'
        if ($say -ceq $s.ToLowerInvariant() -or $full.ContainsKey($say) -or $short.ContainsKey($say)) { continue }
        if ($full.ContainsKey($s)) { $full[$say] = $full[$s] } elseif ($null -ne $short[$s]) { $full[$say] = $short[$s] }
    }
    foreach ($s in $short.Keys) { if ($null -ne $short[$s] -and -not $full.ContainsKey($s)) { $full[$s] = $short[$s] } }
    return $full
}

function Invoke-VoiceSound([string]$Name) {
    if (-not $script:T.VoiceQuiet) { return }
    try { (New-Object System.Media.SoundPlayer (Join-Path $env:WINDIR "Media\Speech $Name.wav")).Play() } catch { }
}

function Set-VoiceLook([bool]$On) {
    $b = $script:T.Form.FindName('Mic')
    if ($On) { $b.Foreground = $script:T.Form.FindResource('Pill') } else { $b.ClearValue([System.Windows.Controls.Control]::ForegroundProperty) }
}

# Ayarlardaki mikrofonun sırası; takılı değilse Windows varsayılanı.
function Get-VoiceMic {
    $names = @([GamingMic]::Names())
    $i = -1
    if ($script:T.Settings -and $script:T.Settings.mic) { $i = [Array]::IndexOf($names, [string]$script:T.Settings.mic) }
    if ($i -lt 0) { $i = [GamingMic]::DefaultIndex() }
    $n = (L 'Mikrofon yok')
    if ($i -ge 0 -and $i -lt $names.Count) {
        # Windows adı 31 harfte keser.
        $n = $names[$i]
        if ($n.Contains('(') -and -not $n.EndsWith(')')) { $n += '…)' }
    }
    return [pscustomobject]@{ Index = $i; Name = $n; Count = $names.Count }
}

# $Source: yalnızca test için hazır ses.
function Start-TrayVoice($Source = $null) {
    $t = $script:T
    if (-not $t.VoiceOk -or $t.DialogOpen) { return }
    if ($null -ne $t.Voice -and $t.Voice.Listening) { return }
    $t.VoiceFront = [GamingWindows]::ForegroundPid()
    $t.VoiceQuiet = (-not $t.Form.IsVisible -and [GamingWindows]::FullscreenInFront())
    $t.VoiceAt = Get-Date
    $t.VoiceHeard = $null
    if ($null -ne $t.VoicePlan) { Clear-VoicePlan }
    Stop-VoiceSay
    if ($t.MenuOpen) { Close-TrayMenuPanel }
    $t.VoiceMap = Get-VoiceNames $t.Games
    if ($t.VoiceMap.Count -eq 0) { Show-VoiceToast (L 'Sesle başlatılacak oyun yok') '' 3; Invoke-VoiceSay 'No games in the list'; return }
    try {
        if ($null -eq $t.Voice) { $t.Voice = New-Object GamingVoice }
        $names = [string[]]@($t.VoiceMap.Keys)
        $t.VoiceMic = 'test'
        if ($null -eq $Source) {
            $mic = Get-VoiceMic
            $t.VoiceMic = $mic.Name
            $Source = New-Object GamingMic ([int]$mic.Index)
        }
        $t.Voice.Start($names, $names, $Source)
    } catch {
        Write-TrayLog ((L "Sesli komut: ") + $_.Exception.Message)
        Invoke-VoiceSound 'Misrecognition'
        Show-VoiceToast (L 'Mikrofon açılamadı') (L 'Bağlı olduğunu ve Windows iznini denetleyin.') 5
        Invoke-VoiceSay 'Microphone not available'
        return
    }
    Write-TrayLog ((L 'Dinleme başladı; öndeki: ') + [string](Get-Process -Id $t.VoiceFront -ErrorAction SilentlyContinue).ProcessName)
    # Söz bitene kadar hangi oyunların açık olduğu öğrenilir.
    if ($t.Pool -and -not $t.RunningBusy) {
        $t.RunningBusy = $true
        $t.LastRunning = Get-Date
        $script:TrayJobs += (Start-TrayJob $t.Pool 'running' @($t.Games) $script:SelfPath)
    }
    Set-VoiceLook $true
    Invoke-VoiceSound 'On'
    $say = @($t.Games)[0]
    $say = @($t.VoiceMap.Keys | Where-Object { $t.VoiceMap[$_] -eq $say -and $say.Name -like "$_*" } | Sort-Object Length) + @($t.VoiceMap.Keys)
    Show-VoiceToast (L 'Dinliyorum…') ('"Play {0}"   ·   "Close"' -f $say[0]) 15
}

# Kısa dokunuşta dinleme sürer ve söz bitince kendiliğinden kapanır; basılı tutmada bırakınca biter.
function Stop-TrayVoice([switch]$Now) {
    $t = $script:T
    if ($null -ne $t.Voice -and ($Now -or ((Get-Date) - $t.VoiceAt).TotalMilliseconds -gt 500)) { $t.Voice.Stop() }
}

function Start-TrayClose($Game, [int]$Front = 0) {
    $t = $script:T
    if (@($script:TrayJobs | Where-Object { $_.Work -eq 'close' }).Count -gt 0) { return }
    [GamingWindows]::FrontTicket++
    Set-TrayStatus (L 'Oyun kapatılıyor…') 15
    $script:TrayJobs += (Start-TrayJob $t.Pool 'close' ([pscustomobject]@{ Game = $Game; Games = @($t.Games); Front = $Front }) $script:SelfPath)
}

# Anlaşılan komutu oyunun gerçek durumuyla karşılaştırır: yapılacak iş yoksa geri saymadan söyler.
function Resolve-VoiceHeard {
    $t = $script:T
    $h = $t.VoiceHeard
    if ($null -eq $h) { return }
    # Tarama sürüyorsa kısa süre bekle; gelmezse durum bilinmiyor sayılır ve geri sayım yapılır.
    if ($t.RunningBusy -and ((Get-Date) - $h.At).TotalSeconds -lt 2) { return }
    $t.VoiceHeard = $null
    $known = ($null -ne $t.Running -and $t.RunningAt -ge $t.VoiceAt.AddSeconds(-3))
    $open = $(if (-not $known) { $null } elseif ($h.Game) { [bool]$t.Running[[string]$h.Game.Key] } else { @($t.Running.Values | Where-Object { $_ }).Count -gt 0 })
    if ($h.Close) {
        if (@($script:TrayJobs | Where-Object { $_.Work -eq 'close' }).Count -gt 0) { Show-VoiceToast (L 'Oyun kapatılıyor…') '' 3; return }
        if ($open -eq $false) {
            $msg = $(if ($h.Game) { (L '{0} zaten açık değil.') -f $h.Game.Name } else { (L 'Açık bir oyun bulunamadı.') })
            Write-TrayLog $msg
            Show-VoiceToast $msg '' 3
            Invoke-VoiceSay $(if ($h.Game) { '{0} is not running' -f $h.Game.Name } else { 'No game is running' })
            return
        }
    } elseif ($open) {
        # Yeni kopya açılmaz, penceresi öne gelir; beklemeye gerek yok.
        $msg = (L '{0} zaten açık.') -f $h.Game.Name
        Write-TrayLog $msg
        Show-VoiceToast $msg '' 3
        Invoke-VoiceSay ('{0} is already running' -f $h.Game.Name)
        Start-TrayLaunch $h.Game
        if ($t.Form.IsVisible) { Hide-TrayList }
        return
    }
    Start-VoicePlan $h.Close $h.Game $h.Front
}

# Zamanlayıcıdan çağrılır: söz bittiyse komutu çözer.
function Complete-TrayVoice {
    $t = $script:T
    Resolve-VoiceHeard
    if ($null -eq $t.Voice -or -not $t.Voice.TakeResult()) { return }
    Set-VoiceLook $false
    if ($t.Voice.Error) { Write-TrayLog ((L "Sesli komut: ") + $t.Voice.Error) }
    $conf = $t.Voice.Confidence
    $clip = $t.Voice.Clipped
    Write-TrayLog ((L "Ses: '{0}' güven {1:N2}, ses düzeyi {2}/1000, bozulma {3}/1000, {4}") -f $t.Voice.Text, $conf, $t.Voice.Peak, $clip, $t.VoiceMic)
    $verb, $name = ([string]$t.Voice.Text) -split ' ', 2
    $close = ($verb -in 'close', 'cloze')
    $front = ($close -and (-not $name -or $name -in 'game', 'the game'))
    # Fiilsiz oyun adı = başlat.
    $bare = ($t.Voice.Text -and $t.VoiceMap.ContainsKey([string]$t.Voice.Text))
    if ($bare) { $close = $false; $front = $false; $name = [string]$t.Voice.Text }
    $game = $null
    if ($name) { $game = $t.VoiceMap[$name] }
    # Kapatma ilerleme kaybettirebilir: orada biraz daha emin olmak gerekir.
    # Tek başına ad, gürültüyle daha kolay karışır.
    $need = $(if ($bare) { 0.3 } elseif ($close) { 0.25 } else { 0.05 })
    if ($t.Voice.Peak -lt 8) {
        Invoke-VoiceSound 'Misrecognition'
        Show-VoiceToast (L 'Ses gelmiyor') (L "Ayarlar'dan mikrofonu değiştirin.") 4
        Invoke-VoiceSay 'No sound from the microphone'
    } elseif (($null -eq $game -and -not $front) -or $conf -lt $need) {
        Invoke-VoiceSound 'Misrecognition'
        Show-VoiceToast (L 'Anlaşılamadı') $(if ($clip -ge 5) { (L 'Mikrofon sesi çok yüksek, bozuluyor. Windows ses ayarından kısın.') } else { (L 'Örnek: "Play {0}", "Close"') -f @($t.VoiceMap.Keys | Sort-Object Length)[0] }) 4
        Invoke-VoiceSay 'Not understood'
    } else {
        Invoke-VoiceSound 'Off'
        $t.VoiceHeard = [pscustomobject]@{ Close = $close; Game = $game; Front = $t.VoiceFront; At = (Get-Date) }
        Resolve-VoiceHeard
    }
}

# --- Tepsi: satır menüsü ve silme -------------------------------------------------
# Sağ tık, koldaki X ve klavyedeki menü tuşu aynı paneli açar; hepsi kolla da kullanılır.

function Show-TrayMenuPanel([string]$Title, [string]$Text, $Items, [int]$Pick) {
    $t = $script:T
    $f = $t.Form
    $f.FindName('MenuTitle').Text = $Title
    $f.FindName('MenuText').Text = $Text
    $f.FindName('MenuText').Visibility = $(if ($Text) { 'Visible' } else { 'Collapsed' })
    $t.MenuActions = @($Items.Keys)
    $t.MenuList.Items.Clear()
    foreach ($label in $Items.Values) {
        $li = New-Object System.Windows.Controls.ListBoxItem
        $li.Content = $label
        $li.HorizontalContentAlignment = 'Center'
        [void]$t.MenuList.Items.Add($li)
    }
    $t.MenuList.SelectedIndex = $Pick
    $t.MouseAt = [System.Windows.Forms.Cursor]::Position
    $f.FindName('MenuHost').Visibility = 'Visible'
    $t.MenuOpen = $true
}

# Listede ve menüde fare oynayınca altındaki satır odaklanır: fare, klavye ve kol tek odağı paylaşır.
# Duran fare seçimi değiştirmez (WPF liste kayınca da MouseMove üretir).
function Select-TrayHover($List, $Source) {
    $t = $script:T
    $now = [System.Windows.Forms.Cursor]::Position
    if ($now -eq $t.MouseAt) { return }
    $t.MouseAt = $now
    $hit = [System.Windows.Controls.ItemsControl]::ContainerFromElement($List, $Source)
    if ($hit -and -not $hit.IsSelected) { $hit.IsSelected = $true }
}

function Close-TrayMenuPanel {
    $t = $script:T
    $t.MenuOpen = $false
    $t.Form.FindName('MenuHost').Visibility = 'Collapsed'
}

function Open-TrayRowMenu {
    $t = $script:T
    $t.MenuGame = Get-TraySelectedGame
    if ($null -eq $t.MenuGame) { return }
    $go = (L 'Başlat')
    $items = [ordered]@{ launch = $go }
    if (Get-TrayRunningText ([string]$t.MenuGame.Key)) { $items.launch = (L 'Oyuna geç'); $items.endgame = (L 'Oyunu kapat') }
    $items.delete = (L 'Listeden sil')
    $items.cancel = (L 'Vazgeç')
    Show-TrayMenuPanel ([string]$t.MenuGame.Name) '' $items 0
}

# Silmeden önce sorar; başta "Vazgeç" seçilidir.
function Invoke-TrayDeleteSelected {
    $t = $script:T
    $t.MenuGame = Get-TraySelectedGame
    if ($null -eq $t.MenuGame) { return }
    $msg = (L 'Yalnızca listeden kalkar; oyun dosyaları silinmez.')
    if ([string]$t.MenuGame.Source -ne 'Manual') { $msg = (L "Listeden gizlenir; tepsi menüsündeki 'Gizlenenleri göster…' ile geri gelir. Oyun dosyaları silinmez.") }
    Show-TrayMenuPanel ((L "{0} silinsin mi?") -f $t.MenuGame.Name) $msg ([ordered]@{ remove = (L 'Sil'); cancel = (L 'Vazgeç') }) 1
}

function Invoke-TrayMenuItem {
    $t = $script:T
    $i = $t.MenuList.SelectedIndex
    if ($i -lt 0) { return }
    $act = $t.MenuActions[$i]
    $game = $t.MenuGame
    Close-TrayMenuPanel
    switch ($act) {
        'launch' { Start-TrayLaunch $game; Hide-TrayList }
        'endgame' { Start-TrayClose $game $t.VoiceFront }
        'delete' { Invoke-TrayDeleteSelected }
        'remove' { Remove-TrayGame $game }
    }
}

# Elle eklenen -> config'den sil, otomatik bulunan -> gizli listeye al. Dosyalara dokunmaz.
function Remove-TrayGame($Game) {
    $t = $script:T
    $r = Remove-GameFromList $Game
    Set-TrayStatus $r.Message 6
    if (-not $r.Ok) { return }
    # Hemen listeden düşür; arka planda tazele (eski bir yükleme sonucu geri getirmesin diye -Force).
    $key = [string]$Game.Key
    $t.Games = @($t.Games | Where-Object { [string]$_.Key -ne $key })
    $t.GamesSig = ''
    Update-TrayGrid -Keep
    Start-TrayReload -Force
}

# --- Tepsi: gizlenenleri göster / geri getir (v6.1) -------------------------------

function Update-HiddenDialogList {
    $t = $script:T
    $t.HidItems = @(Get-HiddenList)
    $t.HidList.Items.Clear()
    foreach ($e in $t.HidItems) { [void]$t.HidList.Items.Add(("{0}   [{1}]" -f $e.name, $e.source)) }
    if ($t.HidItems.Count -eq 0) { $t.HidInfo.Text = (L 'Gizlenmiş oyun yok.') } else { $t.HidInfo.Text = (L 'Geri getirmek istediğiniz oyunları seçin.') }
    $t.HidRestore.IsEnabled = ($t.HidItems.Count -gt 0)
}

function Show-HiddenGamesDialog {
    $t = $script:T
    if (Test-DialogBusy) { return }
    $dlg = New-GlassWindow (L 'Gizlenen oyunlar') 540 430 $script:GlassHiddenBody
    $t.HidList = $dlg.FindName('List')
    $t.HidInfo = $dlg.FindName('Info')
    $t.HidRestore = $dlg.FindName('Restore')
    $t.HidRestore.Add_Click({
        try {
            $tt = $script:T
            $keys = @()
            for ($i = 0; $i -lt $tt.HidItems.Count; $i++) {
                if ($tt.HidList.SelectedItems.Contains($tt.HidList.Items[$i])) { $keys += [string]$tt.HidItems[$i].key }
            }
            if ($keys.Count -eq 0) { $tt.HidInfo.Text = (L 'Önce listeden bir oyun seçin.'); return }
            $n = Remove-HiddenKeys $keys
            Update-HiddenDialogList
            $tt.HidChanged = $true
            $tt.HidInfo.Text = ((L "{0} oyun geri getirildi.") -f $n)
        } catch { Write-TrayLog ((L "Geri getir: ") + $_.Exception.Message) }
    })
    $t.HidChanged = $false
    Update-HiddenDialogList
    Show-GlassDialog $dlg
    if ($t.HidChanged) {
        $t.HidChanged = $false
        Show-TrayBalloon 'gaming' (L 'Gizlenen oyunlar geri getirildi.') $false
        Start-TrayReload -Force
    }
}

# --- Tepsi: kısayol ayarları (v6.2) ------------------------------------------------


# --- Tepsi: ana oyun klasörü ------------------------------------------------------

function Select-GamesDir {
    $t = $script:T
    $owner = [IntPtr]::Zero
    if ($null -ne $t.Dialog) { $owner = (New-Object System.Windows.Interop.WindowInteropHelper($t.Dialog)).Handle }
    return [string][GamingFolderPicker]::Pick($owner, (L 'Oyun klasörünü seçin'), (Get-GamesDir))
}

# Klasörü kaydeder ve listeyi yeniler. Dönüş: hata metni ya da ''.
function Set-TrayGamesDir([string]$Dir) {
    if ($Dir) {
        $err = Get-GamesDirProblem $Dir
        if ($err) { return $err }
    }
    Save-GamesDir $Dir
    Set-TrayStatus $(if ($Dir) { (L 'Oyun klasörü okunuyor…') } else { (L 'Oyun klasörü kaldırıldı.') }) 4
    Start-TrayReload -Force
    return ''
}

# İlk açılışta bir kez sorulur; sonra Ayarlar'dan değişir.
function Show-GamesDirQuestion {
    if (Test-DialogBusy) { return }
    $dlg = New-GlassWindow (L 'Oyun klasörünüz var mı?') 500 290 $script:GlassFolderBody
    $script:T.DirPicked = $false
    $dlg.FindName('Pick').Add_Click({
        try {
            $d = Select-GamesDir
            if (-not $d) { return }
            $err = Set-TrayGamesDir $d
            if ($err) { $script:T.Dialog.FindName('Err').Text = $err; return }
            $script:T.DirPicked = $true
            $script:T.Dialog.Close()
        } catch { Write-TrayLog ((L "Oyun klasörü: ") + $_.Exception.Message) }
    })
    $dlg.FindName('Skip').Add_Click({ $script:T.Dialog.Close() })
    $dlg.Add_PreviewKeyDown({ param($s, $e) if ([string]$e.Key -eq 'Escape') { $e.Handled = $true; $s.Close() } })
    Show-GlassDialog $dlg
    if ($script:T.Exiting) { return }
    if (-not $script:T.DirPicked) { Save-GamesDir '' }
    Show-TrayList
}

function Update-ShortcutDialog([string]$Info) {
    $t = $script:T
    $t.CaptureKey = $false
    if ($null -ne $t.Input) { $t.Input.Logic.Capture = $false }
    $t.KeySet.Content = $(if ($t.Settings.hotkey) { $t.Settings.hotkey } else { (L 'Kapalı') })
    $t.PadSet.Content = $(if ($t.Settings.pad) { @($t.Settings.pad -split '\+' | ForEach-Object { L $_ }) -join '+' } else { (L 'Kapalı') })
    $dir = Get-GamesDir
    $t.DirSet.Content = $(if ($dir) { $dir } else { (L 'Klasör seç…') })
    $t.MicSet.Content = $(if ($t.VoiceOk) { (Get-VoiceMic).Name } else { (L 'Kullanılamıyor') })
    if (-not $Info) { $Info = (L 'Değiştirmek için kısayolun üstüne tıklayın. Kolda düğmeler kısa süre birlikte basılı tutulur.') }
    $t.KeysInfo.Text = $Info
    $t.LangSet.Content = $(if ($env:GAMING_LANG -eq 'en') { 'Language: English' } else { 'Dil: Türkçe' })
}

# Kısayolu dener; olursa kaydeder, olmazsa eskisini geri yükler.
function Set-TrayShortcut([string]$Name, [string]$Text) {
    $t = $script:T
    $apply = if ($Name -eq 'pad') { 'Set-TrayPad' } else { 'Set-TrayHotkey' }
    $err = & $apply $Text
    if ($err) {
        [void](& $apply $t.Settings.$Name)
        Update-ShortcutDialog $err
        return
    }
    $t.Settings.$Name = $Text
    Save-TraySettings $t.Settings
    Update-ShortcutDialog (L 'Kaydedildi.')
}

function Complete-PadCapture([int]$Mask) {
    if ($null -eq $script:T.PadSet) { return }
    Set-TrayShortcut 'pad' (ConvertTo-PadText $Mask)
}

function Complete-KeyCapture($KeyEvent) {
    $t = $script:T
    $key = $KeyEvent.Key
    if ([string]$key -eq 'System') { $key = $KeyEvent.SystemKey }
    if ([string]$key -match '^(Left|Right)(Ctrl|Alt|Shift)$|^[LR]Win$') { return }
    if ([string]$key -eq 'Escape') {
        [void](Set-TrayHotkey $t.Settings.hotkey)
        Update-ShortcutDialog ''
        return
    }
    $vk = [System.Windows.Input.KeyInterop]::VirtualKeyFromKey($key)
    $map = Get-HotkeyKeyMap
    $name = @($map.Keys | Where-Object { $map[$_] -eq $vk }) + 'Desteklenmeyen' | Select-Object -First 1
    $mods = [string][System.Windows.Input.Keyboard]::Modifiers
    $parts = @()
    if ($mods -match 'Control') { $parts += 'Ctrl' }
    if ($mods -match 'Alt') { $parts += 'Alt' }
    if ($mods -match 'Shift') { $parts += 'Shift' }
    $text = (@($parts) + $name) -join '+'
    Set-TrayShortcut 'hotkey' $text
}

function Show-ShortcutDialog {
    $t = $script:T
    if (Test-DialogBusy) { return }
    $dlg = New-GlassWindow (L 'Ayarlar') 500 590 $script:GlassKeysBody
    $t.KeySet = $dlg.FindName('KeySet')
    $t.PadSet = $dlg.FindName('PadSet')
    $t.KeysInfo = $dlg.FindName('Info')
    $t.KeySet.Add_Click({
        Update-ShortcutDialog (L 'Yeni kısayola basın. Vazgeçmek için Esc.')
        [void](Set-TrayHotkey '')
        $script:T.CaptureKey = $true
        $script:T.KeySet.Content = (L 'Tuşlara basın…')
    })
    $t.PadSet.Add_Click({
        $tt = $script:T
        if ($tt.CaptureKey) { [void](Set-TrayHotkey $tt.Settings.hotkey) }
        if ($null -eq $tt.Input -or -not $tt.Input.PadConnected) { Update-ShortcutDialog (L 'Oyun kolu bulunamadı. Kolu bağlayıp yeniden deneyin.'); return }
        Update-ShortcutDialog (L 'Koldaki düğmelere birlikte basıp bırakın.')
        $tt.Input.Logic.Capture = $true
        $tt.PadSet.Content = (L 'Düğmelere basın…')
    })
    $dlg.FindName('DirSet').Add_Click({
        try {
            $d = Select-GamesDir
            if ($d) { $err = Set-TrayGamesDir $d; Update-ShortcutDialog $err }
        } catch { Write-TrayLog ((L "Oyun klasörü: ") + $_.Exception.Message) }
    })
    $dlg.FindName('DirOff').Add_Click({ [void](Set-TrayGamesDir ''); Update-ShortcutDialog '' })
    $t.DirSet = $dlg.FindName('DirSet')
    $t.LangSet = $dlg.FindName('LangSet')
    $t.LangChanged = $false
    $t.LangSet.Add_Click({
        $script:T.Settings.lang = $(if ($env:GAMING_LANG -eq 'en') { 'tr' } else { 'en' })
        Save-TraySettings $script:T.Settings
        $script:T.LangChanged = $true
        $script:T.Dialog.Close()
    })
    $t.MicSet = $dlg.FindName('MicSet')
    $t.MicSet.IsEnabled = $t.VoiceOk
    $t.MicSet.Add_Click({
        try {
            $names = @([GamingMic]::Names())
            if ($names.Count -eq 0) { return }
            $script:T.Settings.mic = $names[((Get-VoiceMic).Index + 1) % $names.Count]
            Save-TraySettings $script:T.Settings
            Update-ShortcutDialog ''
        } catch { Write-TrayLog ((L "Mikrofon seçimi: ") + $_.Exception.Message) }
    })
    $dlg.FindName('KeyOff').Add_Click({ Set-TrayShortcut 'hotkey' '' })
    $dlg.FindName('PadOff').Add_Click({ Set-TrayShortcut 'pad' '' })
    $dlg.FindName('Defaults').Add_Click({
        Set-TrayShortcut 'pad' $script:DefaultPad
        Set-TrayShortcut 'hotkey' $script:DefaultHotkey
    })
    $dlg.FindName('Done').Add_Click({ $script:T.Dialog.Close() })
    $dlg.Add_PreviewKeyDown({
        param($s, $e)
        try {
            if ($script:T.CaptureKey) { $e.Handled = $true; Complete-KeyCapture $e }
            elseif ([string]$e.Key -eq 'Escape') { $s.Close() }
        } catch { Write-TrayLog ((L "Kısayol yakalama: ") + $_.Exception.Message) }
    })
    Update-ShortcutDialog ''
    try { Show-GlassDialog $dlg }
    finally {
        if ($t.CaptureKey) { [void](Set-TrayHotkey $t.Settings.hotkey) }
        $t.CaptureKey = $false
        if ($null -ne $t.Input) { $t.Input.Logic.Capture = $false }
        $t.PadSet = $null
    }
    if ($t.LangChanged) { Update-TrayLang; Show-ShortcutDialog }
}

# Dil değişti: hazır duran liste ve menü yeni dille yeniden kurulur.
function Update-TrayLang {
    $t = $script:T
    Set-Lang $t.Settings.lang
    $open = $t.Form.IsVisible
    if ($open) { Hide-TrayList }
    $old = $t.Form; $oldMenu = $t.Menu
    $t.Form = New-TrayListForm
    $t.Menu = New-TrayMenu
    if ($null -ne $t.Notify) { $t.Notify.ContextMenuStrip = $t.Menu }
    $t.Exiting = $true
    try { $old.Close() } finally { $t.Exiting = $false }
    if ($oldMenu) { $oldMenu.Dispose() }
    if ($t.Toast) { $t.Toast.Close(); $t.Toast = $null; $t.ToastUntil = $null }
    Set-TrayStatus '' 0
    if ($open) { Show-TrayList } else { Update-TrayGrid; Start-TrayReload }
}

# --- Tepsi: çıkış, temizlik, ana döngü -------------------------------------------

function Exit-Tray {
    $t = $script:T
    if ($t.Exiting) { return }
    $t.Exiting = $true
    try { if ($t.Dialog) { $t.Dialog.Close() } } catch { }
    try { if ($t.Ctx) { $t.Ctx.ExitThread() } } catch { Write-TrayLog ("ExitThread: " + $_.Exception.Message) }
}

# NotifyIcon dahil tüm kaynakları bırakır (hayalet simge kalmasın).
function Close-TrayResources {
    $t = $script:T
    try { if ($t.Timer) { $t.Timer.Stop(); $t.Timer.Dispose() } } catch { }
    try { if ($t.Notify) { $t.Notify.Visible = $false; $t.Notify.Dispose() } } catch { }
    try { if ($t.Menu) { $t.Menu.Dispose() } } catch { }
    try { if ($t.Input) { $t.Input.Dispose() } } catch { }
    Stop-VoiceSay
    try { if ($t.Speaker) { $t.Speaker.Dispose() } } catch { }
    try { if ($t.Toast) { $t.Toast.Close() } } catch { }
    try { if ($t.Voice) { $t.Voice.Cancel(); $t.Voice.Dispose() } } catch { }
    try { if ($t.Form) { $t.Form.Close() } } catch { }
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
        } catch { Write-TrayLog ((L "Menü teması: ") + $_.Exception.Message) }
    }
    return $menu
}

function New-TrayMenu {
    $c = $script:T.C
    $menu = New-TrayContextMenu

    $miOpen = New-Object System.Windows.Forms.ToolStripMenuItem((L 'Oyun listesini aç'))
    $miOpen.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $miAdd = New-Object System.Windows.Forms.ToolStripMenuItem((L 'Ekle…'))
    $miKeys = New-Object System.Windows.Forms.ToolStripMenuItem((L 'Ayarlar…'))
    $miHidden = New-Object System.Windows.Forms.ToolStripMenuItem((L 'Gizlenenleri göster…'))
    $miAuto = New-Object System.Windows.Forms.ToolStripMenuItem((L 'Windows ile başlat'))
    $miExit = New-Object System.Windows.Forms.ToolStripMenuItem((L 'Çıkış'))
    $sep1 = New-Object System.Windows.Forms.ToolStripSeparator
    $sep2 = New-Object System.Windows.Forms.ToolStripSeparator

    foreach ($item in @($miOpen, $miAdd, $miHidden, $miKeys, $sep1, $miAuto, $sep2, $miExit)) {
        $item.ForeColor = $c.Text
        $item.BackColor = $c.Menu
        [void]$menu.Items.Add($item)
    }
    $script:T.MiAuto = $miAuto

    $miOpen.Add_Click({ try { Show-TrayList } catch { Write-TrayLog ((L "Menü/aç: ") + $_.Exception.Message) } })
    $miAdd.Add_Click({ try { Show-AddGameDialog } catch { Write-TrayLog ((L "Menü/ekle: ") + $_.Exception.Message) } })
    $miKeys.Add_Click({ try { Show-ShortcutDialog } catch { Write-TrayLog ((L "Menü/kısayollar: ") + $_.Exception.Message) } })
    $miHidden.Add_Click({ try { Show-HiddenGamesDialog } catch { Write-TrayLog ((L "Menü/gizlenenler: ") + $_.Exception.Message) } })
    $miAuto.Add_Click({
        try {
            $dir = $script:SelfDir
            if (Test-TrayAutoStart) {
                Disable-TrayAutoStart
                Show-TrayBalloon 'gaming' (L 'Windows ile başlatma kapatıldı.') $false
            } else {
                Enable-TrayAutoStart $dir
                Show-TrayBalloon 'gaming' (L 'Windows ile başlatma açıldı.') $false
            }
        } catch {
            Write-TrayLog ((L "Menü/otomatik başlat: ") + $_.Exception.Message)
            Show-TrayBalloon 'gaming' ((L "Ayar değiştirilemedi: ") + $_.Exception.Message) $true
        }
        $script:T.MiAuto.Checked = (Test-TrayAutoStart)
    })
    $miExit.Add_Click({ try { Exit-Tray } catch { Write-TrayLog ((L "Menü/çıkış: ") + $_.Exception.Message) } })
    # Menü her açıldığında onay işaretini gerçek duruma eşitle.
    $menu.Add_Opening({ try { $script:T.MiAuto.Checked = (Test-TrayAutoStart) } catch { } })
    return $menu
}

function Invoke-Tray {
    if (-not ($env:OS -match 'Windows')) {
        throw (L "Tepsi modu yalnızca Windows'ta çalışır.")
    }

    # WinForms / OpenFileDialog tek iş parçacıklı daire (STA) ister. .vbs zaten -STA verir;
    # elle çalıştırılmışsa kendimizi -STA ile gizli yeniden başlat.
    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
        if ($env:GAMING_TRAY_STA -eq '1') {
            Write-TrayLog (L 'STA daire kurulamadı; tepsi başlatılamıyor.')
            throw (L 'Tepsi modu STA gerektirir (powershell.exe -STA).')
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
        Games = @(); Running = $null; RunningAt = [datetime]::MinValue; VoiceHeard = $null; Loading = $false; RunningBusy = $false
        LoadedAt = $null; LastRunning = [datetime]::MinValue; PrewarmDone = $false
        StatusUntil = $null; Native = $false; LoadGen = 0; HintPad = $false
        Form = $null; Hint = $null; Grid = $null; Notify = $null; Input = $null; Settings = $null; Liquid = $false; Icons = @{}; GamesSig = ''
        MouseAt = $null; PressKey = ''; MenuOpen = $false; MenuGame = $null; MenuList = $null; MenuActions = @()
        DialogOpen = $false; Dialog = $null; CaptureKey = $false; PadSet = $null; AddResult = $null; DirSet = $null; DirPicked = $false; DirAsked = $false
        Voice = $null; VoiceMap = @{}; VoiceOk = $false; VoiceQuiet = $false; VoiceFront = 0; VoiceAt = [datetime]::MinValue; VoiceMic = ''; MicSet = $null; Toast = $null; ToastUntil = $null; VoicePlan = $null; Speaker = $null; LangSet = $null; LangChanged = $false; Menu = $null
    }
    $script:TrayJobs = @()

    try {
        # Görev çubuğu kimliği: HİÇBİR pencere oluşturulmadan önce (AppUserModelID).
        Initialize-TrayShell
        Initialize-TrayUi
        try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch { }
        try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch { }
        [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
        [System.Windows.Forms.Application]::add_ThreadException({
            param($s, $e)
            Write-TrayLog ((L "UI hatası: ") + $e.Exception.Message)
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
            } catch { Write-TrayLog ((L "Simge yüklenemedi: ") + $_.Exception.Message) }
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
            } catch { Write-TrayLog ((L "Tepsi tıklaması: ") + $_.Exception.Message) }
        })
        $ni.Visible = $true
        $script:T.Notify = $ni
        Initialize-TrayInput

        $timer = New-Object System.Windows.Forms.Timer
        $timer.Interval = 250
        $timer.Add_Tick({ Invoke-TrayTick })
        $script:T.Timer = $timer

        $script:T.Ctx = New-Object System.Windows.Forms.ApplicationContext
        Start-TrayReload
        $timer.Start()
        Write-TrayLog (L 'Tepsi başladı.')
        [System.Windows.Forms.Application]::Run($script:T.Ctx)
    } catch {
        Write-TrayLog ((L "Tepsi hatası: ") + $_.Exception.ToString())
        throw
    } finally {
        $script:T.Exiting = $true
        Close-TrayResources
        try { $mutex.ReleaseMutex() } catch { }
        try { $mutex.Dispose() } catch { }
        try { $showEvt.Dispose() } catch { }
        try { $exitEvt.Dispose() } catch { }
        Write-TrayLog (L 'Tepsi kapandı.')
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
        } catch { Write-TrayLog ("Süre takibi (" + $key + "): " + $_.Exception.Message) }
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
                throw (L "--remove için bir ad veya numara gerekir.")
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
                throw ((L "Bilinmeyen seçenek: {0}`nYardımcı için: gaming --help") -f $token)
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
                    Write-Host -NoNewline (L "Bu oyunu başlat? (e/h): ") -ForegroundColor Cyan
                    $ans = [Console]::ReadLine()
                    if ($ans -and $ans.Trim() -match '^(e|evet|y|yes)$') {
                        Invoke-LaunchGame $filtered[0]
                    }
                } else {
                    while ($true) {
                        Write-Host -NoNewline (L "Numara veya ad (q = çıkış): ") -ForegroundColor Cyan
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

if ($env:GAMING_LANG -ne 'tr' -and $env:GAMING_LANG -ne 'en') { Set-Lang (Get-TraySettings).lang }

# GAMING_NO_MAIN=1 (testler) veya runspace içindeki $global:GamingNoMain (tepsi iş parçacıkları) ana akışı atlar.
# Not: tepsi süreci ortam değişkeni ayarlamaz; çocuk süreçler (takipçi, gizleyici) bundan etkilenmesin.
if ($env:GAMING_NO_MAIN -ne '1' -and -not (Get-Variable -Name GamingNoMain -Scope Global -ErrorAction SilentlyContinue)) { Invoke-Main }
