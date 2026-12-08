# gaming

Windows terminalinden oyunlarınızı (Steam, Epic, Riot, PSP/PPSSPP ve elle eklenenler) listeler ve başlatır. `gaming` yazmanız yeter; önce bir menü açılmaz, doğrudan oyun listesi gelir. Liste **en çok oynanan** oyundan başlar. Amaç, mümkün olan en kısa meşru yolla oyuna girmektir: bilinen oyun exe’leri, başlatıcı atlama ve sessiz Steam/Epic/Riot. Bu bir DRM aşımı değildir.

Çalıştığı yerler: **Hyper, CMD, PowerShell** (ve PATH kullanan diğer terminaller).

## Kurulum (bir kez)

Bu klasörde en kolay yol, **kur.bat** dosyasına çift tıklamaktır (CMD veya PowerShell gerekmez). Aynı işi elden çalıştırmak için:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

Kurulum şunları yapar (yönetici yetkisi **gerekmez**):

1. `%USERPROFILE%\bin` klasörünü yoksa oluşturur.
2. `gaming.ps1` dosyasını oraya kopyalar.
3. Aynı klasöre `gaming.cmd` sarmalayıcısını yazar. Sarmalayıcı, varsa `pwsh` kullanır; yoksa `powershell` ile şunu çalıştırır:

   `powershell -NoProfile -ExecutionPolicy Bypass -File gaming.ps1 %*`

4. `%USERPROFILE%\bin` yolunu **kullanıcı PATH**’ine ekler (`HKCU\Environment`). Yol zaten varsa tekrar eklenmez.
5. `gaming-icon.ico` simgesini aynı klasöre kopyalar.
6. **Tepsi uygulamasını** kurar: `gaming-tray.vbs` yazar, `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` altına `gaming-tray` kaydını ekler (Windows ile otomatik açılır) ve tepsiyi hemen başlatır. Tepsi istemiyorsanız: `install.ps1 -NoTray`.

Ardından **yeni bir terminal** açın ve yazın:

```text
gaming
```

Açık kalan pencerelerde PATH henüz güncellenmemiş olabilir.

Kurulu bir kopyayı güncellemek için `install.ps1` dosyasını **yeniden çalıştırmanız yeter**. Script `%USERPROFILE%\bin` altına yeniden kopyalanır (açık tepsi önce kapatılır, sonra yenisi başlar); PATH kaydı yinelenmez, oyun listeniz ve süre kayıtları (`%APPDATA%\gaming`) durur.

## Tepsi uygulaması (yeni)

Windows açılınca `gaming`, **konsol penceresi açmadan** sağ alttaki bildirim alanında (tepside) bekler.

- **Sol tık:** koyu renkli oyun listesi açılır. Üstte arama kutusu (“Ara…”), altında `#`, Oyun, Kaynak, Süre sütunları; seçili satırda ▶, açık oyunlarda `● açık` görünür.
  - **Enter** seçili oyunu başlatır (liste kapanır, tepsi çalışmaya devam eder), **Esc** listeyi gizler. ↑ ↓ ile seçilir, yazınca liste süzülür; çift tık da başlatır.
  - **Numara ile arama (v6.1):** arama kutusuna bir sayı yazarsanız (örn. `2`), süzülmemiş tam listedeki **2 numaralı oyun en üstte gelir ve seçilir**; Enter hemen başlatır. Adında o rakamlar geçen oyunlar ondan sonra gelir. Listede olmayan bir sayı (örn. `99`) normal ad araması olarak çalışır. `#` sütunu her zaman tam listedeki sıradır.
  - Altta **Ekle / Yenile / Sil / Kapat** düğmeleri var.
  - **Silme (v6.1):** **Sil** düğmesi, **Delete** tuşu (arama kutusunda silinecek metin yokken) veya satıra **sağ tık → Sil** (sağ tık menüsünde **Başlat** da var). Önce “<ad> listeden silinsin mi?” diye sorulur. Elle eklenen oyun `config.json`’dan silinir (`--remove` ile aynı). Steam/Epic/Riot/PSP gibi **otomatik bulunan** oyunlar yenilemede geri geleceği için `%APPDATA%\gaming\hidden.json` dosyasına yazılıp gizlenir. **Oyun dosyalarına hiçbir zaman dokunulmaz.**
  - **Geri getirme:** tepsi menüsünde **Gizlenenleri göster…** (oyunları seçip *Geri getir*) ya da komut satırında `gaming --hidden` ve `gaming --unhide <numara|ad|hepsi>`.
- **Sağ tık menüsü (tepsi simgesi):** Oyun listesini aç · Ekle… · Gizlenenleri göster… · Windows ile başlat (açık/kapalı, işaretli) · Çıkış. Listeyi yenilemek için liste penceresindeki **Yenile** düğmesini kullanın.
- **Ekle…** “Oyun ekle” penceresini açar: *Dosya yolu* kutusuna yolu yazabilir/yapıştırabilir ya da **Gözat…** ile Windows dosya seçicisini (`*.exe; *.lnk; *.iso; *.cso; *.chd`) kullanabilirsiniz. İsteğe bağlı *Oyun adı* boşsa dosya adından üretilir. Yol yazarken “✓ Dosya bulundu” / “✗ Yol bulunamadı” gösterilir. Kayıt kuralları `gaming --add` ile aynıdır (aynı ad / aynı yol iki kez eklenmez).
- Aynı anda **tek kopya** çalışır; ikinci kez açılırsa mevcut tepsinin listesini öne getirir.
- Oyun başlatma, v5 ile **aynı mantıktır**: Epic’te RDR2/GTA V için sessiz URI, Riot ön ısıtma ve doğrudan başlatma, PPSSPP `--fullscreen`, launcher atlama/gizleme, süre izleme. Başlatma ve liste yükleme **arka planda** yapılır; pencere donmaz. Hata olursa bildirim balonu çıkar; ayrıntı `%APPDATA%\gaming\tray.log` dosyasındadır.
- Tepsi açılırken (v5 kuralı) Riot oyunu kuruluysa ve Riot istemcisi açık değilse istemci gizli ön ısıtılır.

**Simge ve görev çubuğu (v6.1):** pencere simgesi `gaming-icon.ico`’dur; tepsi simgesi sistemin istediği küçük boyutla (16/20/24 px) yüklenir, küçültme yapılmaz. Tepsi başlarken (pencere açılmadan önce) süreç kimliği `reis622.gaming` olarak ayarlanır ve her pencereye kimlik, yeniden başlatma simgesi ve büyük/küçük pencere simgesi atanır; amaç, görev çubuğunda PowerShell simgesi yerine gaming simgesinin görünmesidir. Bu davranış Windows sürümüne göre değişebilir; kesin sonuç gerçek makinede görülmelidir.

Elle başlatmak (konsolsuz): `wscript //B //Nologo "%USERPROFILE%\bin\gaming-tray.vbs"`. Terminalde görünür çalıştırmak için `gaming --tray`.

Windows ile başlatmayı menüden açıp kapatabilirsiniz; kapatınca yalnızca `HKCU ... Run\gaming-tray` kaydı silinir.

## Kullanım

```text
gaming                         Oyun listesini açar, numara veya ad ile başlatır
gaming --add "C:\Yol\oyun.exe" Elle oyun ekler
gaming --add "C:\Yol\oyun.exe" --name "Oyun Adı"
gaming --add "D:\PSP\Oyun.iso"   PSP görüntüsünü ekler (PPSSPP ile açılır)
gaming --add C:\Games\Ghostrunner 2\Ghostrunner2.exe    Tırnaksız, boşluklu yol da olur
gaming --tray                  Tepsi uygulamasını bu pencerede çalıştırır
gaming --remove "Oyun Adı"     Elle eklenen oyunu siler
gaming --remove 3              Listedeki 3 numaralı elle eklenen oyunu siler
gaming --direct "Oyun" "C:\Yol\game.exe"
gaming --help
```

`--add` yolunun var olması ve uzantısının **.exe**, **.lnk**, **.bat** veya PSP görüntüsü olarak **.iso**, **.cso** (ve **.chd**) olması gerekir. `.iso` / `.cso` / `.chd` dosyaları PPSSPP üzerinden açılır; adı varsayılan olarak dosya adından (alt çizgiler boşluğa çevrilerek) üretilir. `--name` vermezseniz ad, exe dosya adından (jenerik bir adsa, örneğin `Game.exe` / `Launcher.exe`, üst klasör adından) düzenlenerek üretilir.

**Boşluklu yollar (v6):** `--add`, bir sonraki `--` ile başlayan seçeneğe kadar gelen parçaları boşlukla birleştirir; yani `gaming --add C:\Games\Ghostrunner 2\Ghostrunner2.exe` artık tırnaksız da çalışır. Tırnaklı yol (`"C:\Games\Ghostrunner 2\Ghostrunner2.exe"`) eskisi gibi çalışır. `--name` değeri de aynı şekilde birleştirilir (`--name Ghostrunner İki`). Parçalar en uzundan en kısaya denenir; var olan ilk dosya seçilir.

`--remove` yalnızca **elle eklenen** oyunları siler. Steam / Epic / Riot / PSP (otomatik bulunan) kayıtları ilgili mağazadan, istemciden veya PPSSPP’nin son oynananlar listesinden kalkar.

Listede bir oyunu numarası veya adıyla seçebilirsiniz. `gaming rdr` gibi bir parça ad da süzme veya doğrudan başlatma için kullanılabilir. Oyun açıldıktan sonra liste **kapanmaz**; çalışan oyunlar `● açık` ile işaretlenir. Çıkış yalnızca **q** veya **Esc** iledir.

## Liste ve tuşlar

Liste alternatif bir terminal ekranında açılır (çıkınca önceki terminal içeriği geri gelir). Seçili satırın başında **▶** vardır ve satır biraz öne (sağa) kayar; hafif bir vurgu da uygulanır.

- **↑ / ↓** (veya PageUp / PageDown, Home / End): seçimi hareket ettirir; liste yerinde yenilenir
- **Enter:** seçili oyunu başlatır, ilerlemeyi gösterir, sonra listeye döner
- **Yazarak süzme:** ada göre anında süzülür; süzme metni üstte `Ara:` yanında görünür
- **Sayı + Enter:** listedeki o numarayı başlatır
- **D** veya **Tab:** o oyunun kurulum klasöründeki exe’leri gösterir; birini kaydedebilir veya **0** ile kaydı sıfırlayabilirsiniz
- **q** (süzme boşken) veya **Esc:** çıkar (Ctrl+C de ekranı geri yükler)

Tuş ipuçları altta tek satırda, Türkçe görünür. `[Console]::ReadKey` çalışmayan bir terminalde klasik yazma moduna düşülür.

## Başlatma davranışı

Varsayılan hedef, **başlatıcıda takılmadan** oyuna girmektir. Her zaman mümkün olan en kısa *meşru* yol denenir:

1. Sizin kaydettiğiniz doğrudan exe (`--direct` veya listede D)
2. Bilinen oyun exe’si (ör. Batman Arkham City için `Binaries\Win32\BatmanAC.exe`, Asylum / Knight, bazı Bethesda / benzeri başlatıcılı oyunlar)
3. Sezgisel seçim: klasörde `*Launcher*.exe` gibi bir başlatıcı ve açık bir ana oyun exe’si varsa ana exe
4. Bunlar yoksa mağaza yolu: sessiz Steam, `silent=true` ile Epic, Riot resmi başlatma argümanları, veya elle eklenen dosya

Bu bir DRM aşımı veya crack değildir. Korumalı oyunlar yine resmi istemciye ihtiyaç duyabilir; o zaman normal yola düşülür. Birçok Steam oyunu exe’den açılsa bile kendini Steam üzerinden yeniden başlatır — bu beklenen ve sorun olmayan bir durumdur. Steam oyunu doğrudan açılırken, kimlik doğrulaması için Steam kapalıysa yine `steam.exe -silent` ile başlatılır.

- **Steam:** Doğrudan exe bulunamazsa, Steam kapalıyken kayıt defterindeki `steam.exe -silent` çalıştırılır, ardından `steam://rungameid/<id>` çağrılır. Steam zaten açıksa yalnızca URI kullanılır.
- **Epic:** Doğrudan exe yoksa başlatma URI’sinde `silent=true` tutulur.
- **Riot:** `RiotClientServices.exe --launch-product=<ürün> --launch-patchline=live --allow-direct-launch` (yol, `RiotClientInstalls.json` içindeki `rc_live` veya `rc_default`). `--headless` veya `--allow-multiple-clients` kullanılmaz.
  - **Ön ısıtma:** `gaming` açılırken Riot oyunlarından biri kuruluysa ve `RiotClientServices` zaten çalışmıyorsa, Riot Client gizli olarak önceden başlatılır (pencereleri yaklaşık 30 sn boyunca gizlenir; yalnızca `RiotClient*` süreçleri, lobi ve oyun asla). Riot oyunu yoksa veya client zaten açıksa hiçbir şey yapılmaz.
  - **Doğrudan başlatma:** Client zaten çalışıyorsa (ör. ön ısıtılmış) argümanlar bir kez gönderilir, beklenmez.
  - **Yeniden gönderme:** Oyun süreci görünmezse ilerleme ekranı argümanları kısa aralıklarla yeniden yollar (en fazla iki kez: client penceresi hazır olunca ~3 sn, en geç ~6 sn; sonra ~10 sn). Yeniden göndermede bekleme yoktur. Client kapalıyken ilk başlatma da engellemez; liste hemen ilerleme ekranına geçer. Etkileşimsiz (klasik) modda, kapalı client için en fazla 15 sn beklenip bir kez daha gönderilir.
  - League of Legends veya Teamfight Tactics süreci zamanında görünmezse araç, Riot Client içinde **«Oturumu açık tut»** seçeneğinin açık olması gerektiğini hatırlatır; oturum kapalıysa yalnızca Riot Client açılır.
  - League of Legends, Teamfight Tactics, VALORANT, Legends of Runeterra ve 2XKO, kuruluysalar otomatik bulunur. Kaynak sütunu **Riot** yazar; adın başına ayrıca `[Riot]` eklenmez. Riot kurulumu yoksa liste bozulmaz.
- **Teamfight Tactics**, ayrı bir kurulum değildir; LoL istemcisinin parçasıdır. Listede ayrı bir satır olarak **Teamfight Tactics** görünür ve aynı `league_of_legends` ürününü başlatır (TFT’ye özel bir Riot ürün kimliği yoktur).
- **Elle eklenen** oyunlar: yol bir başlatıcıysa ana exe tercih edilir; aksi halde kayıtlı `.exe` / `.lnk` / `.bat` açılır.

Başlatıcılar (Steam, Epic, Riot Client, Rockstar Launcher, EA, Ubisoft ve benzerleri) **görünmemelidir**: gerekirse arka planda çalışırlar, pencereleri gizlenir. Gizleme, bilinen başlatıcı süreçlerinin **süreç ağacını** (yardımcı süreçler dahil) ve bunlara ait üst seviye pencereleri (Chrome/CEF pencereleri de) tarar; yaklaşık 250 ms aralıklarla yenilenir. Oyunun kendi penceresi gizlenmez (ör. `RDR2.exe`, `BatmanAC.exe`). LoL lobisi (`LeagueClient`, `LeagueClientUx`) lobi sayılır ve **gizlenmez**. Oyun kapandıktan sonra yeniden görünen Epic veya Rockstar pencereleri, liste açıkken arka planda bir kez daha gizlenir veya küçültülür.

**Epic / Rockstar (RDR2, GTA V):** Epic üzerinden Red Dead Redemption 2 ve GTA V yalnızca Epic’in `silent=true` başlatma URI’siyle açılır. Ayrı bir Rockstar Launcher (`Launcher.exe`) başlatılmaz (Rockstar “Sign In” penceresini açıyordu). `RDR2.exe` / `GTA5.exe` tek başına çalıştırılmaz. Epic ve Rockstar launcher pencereleri yine gizlenir.

Epic, oyun bittikten sonra kendi penceresini yeniden gösterebilir. Bunu kalıcı olarak azaltmak için Epic Games Launcher ayarlarında **«Minimize to system tray»** (sistem tepsisine küçült) seçeneğini açın; böylece istemci kapanınca veya oyun çıkınca tepside kalır, tam pencere olarak öne çıkmaz.

Oyunu seçtikten sonra terminalde ilerleme görünür (`▸ Launcher gizli başlatılıyor…`, `▸ Oyun yükleniyor… 12 sn`, `✔ Oyun açıldı`). Süreç görünmezse bir zaman aşımı mesajı çıkar; Esc ile listeye dönebilirsiniz. Arka planda süre takibi devam eder.

Bazı oyunlar Steam, Epic, Riot veya yayıncı başlatıcısı olmadan **açılmaz**. Araç korumaları kaldırmaz; bu bir DRM aşımı değildir.

## PSP (PPSSPP)

Listede **PSP** kaynağı PPSSPP kuruluysa görünür. Hiç PPSSPP yoksa liste etkilenmez.

- **PPSSPP yolu:** kayıt defteri (App Paths / Uninstall), `PATH` ve yaygın klasörler (`Program Files\PPSSPP`, `%LOCALAPPDATA%\Programs\PPSSPP`, `C:\PPSSPP` …). `PPSSPPWindows64.exe` tercih edilir, yoksa `PPSSPPWindows.exe`.
- **Oyunlar:** `ppsspp.ini` içindeki `[Recent]` listesi (`Belgeler\PPSSPP\PSP\SYSTEM\ppsspp.ini`, taşınabilir kurulumda `memstick\PSP\SYSTEM\ppsspp.ini`) ve ini’deki `CurrentDirectory` klasöründeki `.iso`, `.cso`, `.chd` dosyaları. Var olmayan dosyalar atlanır; aynı görüntü bir kez görünür.
- **Başlatma:** `PPSSPPWindows64.exe --fullscreen "<iso>"`. Çalışıp çalışmadığı (`● açık`), PPSSPP’nin komut satırındaki görüntü yoluna bakılarak anlaşılır; PPSSPP içinden elle açılan oyun işaretlenmeyebilir.
- **Süre:** Epic / Riot gibi arka plan izleyiciyle PPSSPP süreci izlenir.
- `gaming --add` ile eklenen `.iso` / `.cso` dosyaları da PPSSPP ile açılır; aynı dosya otomatik bulunmuşsa elle eklenen kayıt gösterilir.

## Sıralama ve süre

Liste **en çok oynanandan** aza doğru sıralanır. Süre yoksa veya eşitse sıra **ada göre** (A–Z) belirlenir. Süre, oyunun yanında saat olarak gösterilir: `42 sa`. 1 saatten kısa süreler `35 dk` biçimindedir.

- **Steam:** Süre, `userdata\<id>\config\localconfig.vdf` içindeki `Software\Valve\Steam\apps\<appid>\Playtime` alanından okunur (dakika). Birden fazla Steam kullanıcısı varsa **en son kullanılan** (dosyası en yeni olan) hesap alınır.
- **Epic, Riot ve elle eklenen** oyunlarda yerelde hazır süre kaydı yoktur. `gaming` bir oyunu başlattığında, **terminali bloklamadan** gizli ve ayrı bir PowerShell süreci oyunun exe / süreç adını izler; çıkışta geçen süreyi ekler. Riot için `LeagueClient.exe`, `VALORANT.exe` gibi oyun süreçleri izlenir (`RiotClientServices` değil). TFT ve LoL aynı LoL sürecini paylaşır; süre, listeden hangisi başlatıldıysa onun altına yazılır.

Steam süreleri resmi istemci kaydıdır. Aynı Steam oturumunu bir de bizim izlememize eklemek çifte sayım olur; bu yüzden Steam’in kaydı varsa o kullanılır. Steam henüz yazmamışsa veya oyun doğrudan exe ile açıldıysa izlenen süre yedek olarak devreye girer.

Başlatma bilinçli olarak hızlı tutulur: kütüphane taraması önbelleğe alınır, süre izleyici arka planda çalışır, liste kapanınca izleme durmaz.

## Veri dosyaları

Kurulum dosyaları `%USERPROFILE%\bin` altındadır (`gaming.ps1`, `gaming.cmd`, `gaming-tray.vbs`, `gaming-icon.ico`, `install-gaming.ps1`, `uninstall-gaming.ps1`).

Oyun verileri **script’in yanında değil**, şurada tutulur:

```text
%APPDATA%\gaming\
  config.json      Elle eklenen oyunlar ve --direct kayıtları
  playtime.json    İzlenen süreler (Epic / Riot / manuel; Steam yedeği)
  cache.json       Steam / Epic / Riot keşif önbelleği
  hidden.json      Listeden silinen (gizlenen) otomatik oyunlar; --unhide veya tepsiden geri getirilir
  tray.log         Tepsi uygulamasının hata/olay günlüğü (200 KB’ı geçince sıfırlanır)
```

Yani `%APPDATA%\gaming` (ör. `C:\Users\<kullanıcı>\AppData\Roaming\gaming`).

## Kaldırma

Proje klasöründen:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

Liste ve süreleri de silmek için:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1 -Purge
```

Kurulumdan sonra `%USERPROFILE%\bin` altında da kopyalar vardır:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:USERPROFILE\bin\uninstall-gaming.ps1
```

Kaldırma önce **tepsiyi kapatır**, `HKCU ... Run\gaming-tray` kaydını siler, ardından `gaming.ps1`, `gaming.cmd`, `gaming-tray.vbs` ve `gaming-icon.ico` dosyalarını siler. `%USERPROFILE%\bin` boşsa klasörü ve PATH kaydını da kaldırır; klasörde başka araçlar varsa PATH’e dokunulmaz. `-Purge` yoksa `%APPDATA%\gaming` durur.

## Simge ve lisans notu

Simge: Leonid Tsvetkov (CC Attribution) — https://www.figma.com/@Leonid

## Neler test edildi, neler edilmedi (v6.1)

- **Linux’ta (pwsh 7) otomatik test edilenler:** betiklerin sözdizimi, v5 testleri, argüman birleştirme (`--add` / `--name`), elle ekleme ve silme kuralları, gizleme/geri getirme listesi (`hidden.json`, `--hidden`, `--unhide`), numara ile arama sıralaması, `.vbs` ve Run kaydı metinleri, arka plan iş (runspace) yardımcıları, simge dosyasının boyutları/piksel yerleşimi, görev çubuğu kimliği C# kodunun **derlenmesi** (çalıştırılmadan).
- **Windows’ta otomatik test edilmedi:** tepsi simgesi, WinForms pencereleri (Sil düğmesi, Delete tuşu, sağ tık menüsü, Gizlenenler penceresi), dosya seçici, kayıt defteri yazımı, kurulum/kaldırma, otomatik başlatma, görev çubuğu simgesi/kimliği. Bu parçalar yazıldı ve gözle gözden geçirildi, ancak bu ortamda çalıştırılıp doğrulanmadı. Sorun olursa `%APPDATA%\gaming\tray.log` dosyasına bakın.
