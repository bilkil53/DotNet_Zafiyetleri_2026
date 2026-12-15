# =====================================================================
# DotNet_3_Iz_Arama.ps1  --  ISTISMAR DENEMESI IZI ARAMA (salt okunur)
# Iki IIS zafiyeti icin istismar DENEMESI izlerini arar:
#   NemesIIS        (CVE-2026-142748) -> yol gezinme / ASP.NET derleme izleri
#   CVE-2026-105519 (IIS)             -> cookieless yol segmenti ile yetkilendirme atlatma
# Surec ve dosya kontrolleri (w3wp.exe alt surecleri, web koku taramasi) IKISI icin de
# gecerlidir: istismar sonrasi davranis her iki acikta da ayni yerde gorunur.
# Yama kurmaz, hicbir sey degistirmez: YALNIZ OKUR ve bir CSV rapor yazar.
#
# Neden ayri bir script: DotNet_1_Tarama.ps1 "yamali miyim", DotNet_2_Yamalama.ps1 "eksigi kur"
# sorusunu yanitlar; bu script "denendim mi / bir sey birakilmis mi" sorusunu yanitlar.
#
# IKI CALISMA MODU (acilista sorulur), diger iki script ile ayni mantik:
#   L = LOKAL : yalniz BU sunucu taranir.
#   U = UZAK  : sunucular.txt listesindeki sunucular 445/SMB uzerinden taranir.
#               Arama kodu hedefe yazilir, gecici servisle calistirilir, sonuc JSON
#               olarak okunur ve TEK birlesik CSV'de birlestirilir (Sunucu sutunlu).
# NEDEN HEDEFTE CALISIR: IIS loglari cok buyuk olabilir; SMB uzerinden okumak
# saatler surerdi. Kod hedefte calisir, yalniz BULGULAR (kucuk JSON) geri doner.
#
# DURUSTLUK NOTU (onemli):
#   - Buradaki desenler CVE'ye OZGU IMZA DEGILDIR. Genel bicimsiz-istek ve
#     yol-gezinme gostergeleridir; tarayicilar ve hatali istemciler de uretir.
#   - Bulgu cikmasi istismar edildiginiz anlamina GELMEZ.
#   - Bulgu cikmamasi GUVENDE oldugunuz anlamina GELMEZ: loglar donmus, kapatilmis
#     veya silinmis olabilir. Bu haller UYARI olarak ayrica bildirilir.
#   - Surec kontrolu ANLIK goruntudur; milisaniye yasayan bir kabuk gorulmez.
#     Kalici cevap icin Sysmon (Event ID 1) veya Security 4688 kayitlarinda
#     ebeveyni w3wp.exe olan surecler aranmalidir.
# Surum: 2026-12-12 (uzak mod eklendi)
# =====================================================================

# --- Uzak modda sunucu basina sonuc bekleme suresi (saniye) ---
# Iz arama hedefte 5 dk'ya kadar surebilir (log tarama butcesi), bu yuzden
# taramanin 150 sn'lik beklemesinden COK daha uzundur.
# Hedefteki log tarama butcesi 5 dk; sc start asenkron ve yoklama 5 sn araliklidir,
# bu yuzden pay birakilir.
$izBeklemeSn = 600

# --- Bu kosuya ait TEKIL ek: servis adi ve hedefteki dosya adlari buna gore uretilir ---
# NEDEN: sabit ad kullanilsa (a) onceki turdan kalmis bir sonuc dosyasi bu turun
# sonucu sanilabilirdi, (b) iki operator ayni anda calistirdiginda birbirinin
# servisini silip dosyasini ezerdi.
$kosuEki = "_$(Get-Date -Format 'HHmmss')$(Get-Random -Minimum 100 -Maximum 999)"

# --- Paylasilan kutuphane: ayarlar, 445 kontrolu, gecici servis, liste okuma ---
$ortakYolu = Join-Path $PSScriptRoot "DotNet_4_Ortak.ps1"
if (-not (Test-Path $ortakYolu -PathType Leaf)) {
    Write-Host "[!] HATA: DotNet_4_Ortak.ps1 bulunamadi: $ortakYolu" -ForegroundColor Red
    Write-Host "    Bu script uzak mod icin DotNet_4_Ortak.ps1'e ihtiyac duyar (445 kontrolu, gecici servis, liste)." -ForegroundColor DarkGray
    Write-Host "    Tek sunucuya goturecekseniz DotNet_3_Iz_Arama.ps1 ve DotNet_4_Ortak.ps1 dosyalarini BIRLIKTE kopyalayin." -ForegroundColor DarkGray
    return
}
. $ortakYolu

if (-not (Test-Yonetici)) { return }

# --- Calisma modu ---
Write-Host ""
Write-Host "[?] Calisma modu secimi:" -ForegroundColor Cyan
Write-Host "    L = LOKAL : yalniz BU sunucuda iz aranir" -ForegroundColor Gray
Write-Host "    U = UZAK  : $anaKlasor klasorundeki sunucular.txt listesindeki sunucularda aranir" -ForegroundColor Gray
Write-Host "    Her iki modda da SALT OKUNUR calisir; hicbir sey kurulmaz veya degistirilmez." -ForegroundColor DarkGray
$modSecim = "$(Read-Host "Mod (L / U, bos = U)")".Trim()
$lokalMod = ($modSecim -match '^[Ll]$')
Write-Host ""

# --- Rapor yolu: calisma klasorunun "sonuc" alt klasoru ---
# Kok klasor yoksa (yol silinmis, UNC erisimi yok) Temp'e dusulur; iz arama salt
# okunur calistigi icin rapor yazamamak tek kayiptir, bulgular yine ekrana gelir.
$raporKok = if (Test-Path $anaKlasor -PathType Container) { $anaKlasor } else { "C:\Windows\Temp" }
$raporKlasoru = Initialize-SonucKlasoru -Kok $raporKok
$raporEki = if ($lokalMod) { $env:COMPUTERNAME } else { "FILO" }
$raporYolu = Join-Path $raporKlasoru "DotNet_Iz_Arama_${raporEki}_$(Get-Date -Format 'yyyyMMdd_HHmm').csv"

# --- Hedef sunucuda calisacak arama kodu (tek tirnakli here-string: degiskenler HEDEFTE cozulur) ---
$izAramaKodu = @'
# Hedef sunucuda calisir. Cikti: JSON (DC tarafi toplayip tek CSV'de birlestirir).
# CIKIS YOLU DC TARAFINDAN DEGISTIRILIR: "###EK###" her kosuda tekil bir ekle
# degistirilir. NEDEN: sabit ad kullanilsa (a) onceki turdan kalmis bir sonuc
# dosyasi bu turun sonucu sanilabilir, (b) iki operator ayni anda calistirdiginda
# birbirinin dosyasini ezer.
$cikisDosyasi = "C:\Windows\Temp\DotNet_Iz_Sonuc###EK###.json"
if (Test-Path $cikisDosyasi) { Remove-Item $cikisDosyasi -Force -ErrorAction SilentlyContinue }

# --- Ayarlar ---
# Bu betik SUNUCUYU YORMADAN ustunkoru bakar; derin adli inceleme icin degildir.
# Tavanlar bilerek dusuk tutulur. Eksik bakilan her kaynak "kapsam boslugu" olarak
# raporlanir, yani sessizce "temiz" denmez. Daha genis bakis gerekiyorsa bu uc
# degeri gecici olarak yukseltin; varsayilan hafif kalsin.
$gunSayisi = 3                       # kac gun geriye bakilacak
$dosyaBasinaEnFazlaMB = 50           # tek log dosyasinda okunacak ust sinir
$toplamSureDk = 5                    # tum tarama icin sure butcesi
$webKokEnFazlaBulgu = 50             # web kokunde listelenecek en fazla dosya
$ornekUzunluk = 240                  # rapora yazilan ornek metin uzunlugu
# Hedefte uretilecek en fazla bulgu: JSON'un SMB uzerinden donmesi gerekiyor, sinirsiz
# buyumesi kabul edilemez. Sinir asilirsa bu bir KAPSAM BOSLUGUDUR ve oyle yazilir.
$enFazlaBulguSayisi = 500

# --- Surec onceligi: hedef sunucuyu yormamak icin ---
# Arama salt okunur ama I/O ve CPU harcar. BelowNormal onceligi, w3wp.exe gibi
# gercek is yapan sureclerin onunde beklememizi saglar: tarama biraz uzayabilir,
# sunucunun hizmeti etkilenmez. Basarisiz olursa tarama yine de surer.
try {
    [System.Diagnostics.Process]::GetCurrentProcess().PriorityClass =
        [System.Diagnostics.ProcessPriorityClass]::BelowNormal
} catch { }

# --- Yonetici hakki zorunlu (fail-closed) ---
# Yonetici olmadan HTTPERR klasoru okunamaz ve surec komut satirlari bos doner;
# script "bulgu yok" der ve bu YANLIS BIR GUVENCE olur. Bu yuzden calistirilmaz.
$kimlik = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $kimlik.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[!] HATA: Bu script yonetici olarak calistirilmalidir." -ForegroundColor Red
    # Sebep JSON'a yazilir, yoksa DC tarafi "cikti uretmedi" der ve gercek sebep kaybolur.
    # -InputObject @() SART: boru hattiyla gonderilse tek elemanli dizi JSON'da
    # NESNE olarak serilesir ve DC tarafi dizi bekler.
    ConvertTo-Json -InputObject @(@([PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        Sunucu = $env:COMPUTERNAME; Kaynak = "Kapsam"; Seviye = "UYARI"
        Tur = "yonetici hakki yok, tarama YAPILMADI"; Dosya = ""; Adet = 1
        Ornek = "Script yonetici olarak calistirilmali" })) -Depth 4 |
        Out-File "$cikisDosyasi.tmp" -Encoding UTF8 -Force
    Move-Item "$cikisDosyasi.tmp" $cikisDosyasi -Force
    exit
}

$bulgular = New-Object System.Collections.ArrayList
$govdeHatasi = ""

# GOVDE TAMAMI try/catch ICINDE. NEDEN: tek bir sonlandirici hata (bellek, regex,
# erisim) JSON yazilmadan olumle sonuclanirsa DC bekleme suresi boyunca bekler,
# "sonuc gelmedi" der ve O ANA KADARKI TUM BULGULAR kaybolur. Hata yakalanir,
# bulgular yine yazilir, sebep UYARI satiri olarak rapora girer.
try {
    $esik = (Get-Date).AddDays(-$gunSayisi)
    $kronometre = [System.Diagnostics.Stopwatch]::StartNew()

    # --- IIS KURULU MU: kaynaklarin anlamini bu belirler ---
    # NEDEN: IIS olmayan bir sunucuda (ornek: alan denetleyicisi) IIS loglari, web koku
    # ve w3wp surecleri DOGAL OLARAK yoktur. Bunlar "kapsam boslugu" (UYARI) diye
    # yazilirsa ekran alti alti uyariyla dolar ve operator gercek bir olcum eksikligi
    # sanir. Oysa dogru mesaj sudur: IIS yok, bu sunucu bu zafiyetin hedefi degil.
    # HTTPERR yine taranir: HTTP.sys'i IIS disinda WinRM, WSUS, SQL Reporting gibi
    # bilesenler de kullanir, orada gercek kayit olabilir.
    # FAIL-CLOSED: tespitin KENDISI hata verirse "IIS yok" DENMEZ. Aksi halde yetki
    # sorunu yuzunden servis listesi okunamayan bir IIS sunucusunda tum kapsam
    # bosluklari BILGI'ye duser ve sunucu ozette YESIL gorunur: yanlis guvence.
    $iisKurulu = $false
    $iisKanit = ""
    $iisTespitHatasi = ""
    try {
        if (Get-Service -Name "W3SVC" -ErrorAction Stop) { $iisKurulu = $true; $iisKanit = "W3SVC servisi var" }
    } catch {
        # "servis bulunamadi" NORMAL cevaptir; baska her hata TESPIT BASARISIZLIGIDIR.
        if ("$($_.Exception.Message)" -notmatch "(?i)bulunamadi|cannot find|was not found|does not exist") {
            $iisTespitHatasi = ($_.Exception.Message -replace "[\r\n]+", " ")
        }
    }
    if (-not $iisKurulu -and (Test-Path "$env:windir\System32\inetsrv\w3wp.exe")) {
        $iisKurulu = $true; $iisKanit = "inetsrv\w3wp.exe var"
    }
    if (-not $iisKurulu -and (Test-Path "$env:windir\System32\inetsrv\config\applicationHost.config")) {
        $iisKurulu = $true; $iisKanit = "applicationHost.config var"
    }
    if (-not $iisKurulu -and $iisTespitHatasi) {
        $iisKurulu = $true
        $iisKanit = "TESPIT EDILEMEDI, kurulu VARSAYILDI"
    }
    if ($iisKurulu) {
        Write-Host "[i] IIS kurulu ($iisKanit): tum kaynaklar taranacak." -ForegroundColor Cyan
    } else {
        Write-Host ""
        Write-Host "[i] Bu sunucuda IIS KURULU DEGIL (W3SVC servisi ve inetsrv\w3wp.exe yok)." -ForegroundColor Cyan
        Write-Host "    NemesIIS (CVE-2026-142748) IIS/ASP.NET uzerinden somurulur; IIS olmayan bir" -ForegroundColor Gray
        Write-Host "    sunucu bu zafiyetin hedefi DEGILDIR. IIS loglari, web koku ve w3wp surecleri" -ForegroundColor Gray
        Write-Host "    bu sunucuda dogal olarak yoktur; kapsam boslugu olarak yazilmayacaklar." -ForegroundColor Gray
        Write-Host "    HTTP.sys loglari yine taranir: WinRM/WSUS gibi bilesenler de HTTP.sys kullanir." -ForegroundColor Gray
        Write-Host ""
    }

    # --- Aranacak kaliplar: YALNIZ istek yoluna (URI) uygulanir ---
    # TEK BASINA seviye tavani ORTA'dir: tek bir log kaydi yalnizca DENEME gosterir.
    # ISTISNA: iki AYRI gosterge ailesi AYNI istekte bulusursa birlesik kayit YUKSEK
    # olur. Gerekcesi: tek basina mesru olabilen isaretler (uzun yol, cookieless
    # segment, Unicode tirnak) bir arada tesadufen bulunmaz.
    # Her kalibin bir AILE'si vardir; birlesim AILE sayisina bakar, kalip sayisina
    # degil. Yoksa ayni ailenin iki kalibi (../ ve %2e%2e) sahte bir birlesim uretirdi.
    $kaliplar = @(
        @{ Ad = "nokta segmenti (../ veya ..\\)";     Desen = '\.\.(/|\\|%2f|%5c)'; Seviye = "ORTA"; Aile = "gezinme" }
        @{ Ad = "kodlanmis nokta (%2e%2e)";           Desen = '%2e%2e';             Seviye = "ORTA"; Aile = "gezinme" }
        @{ Ad = "cift kodlanmis nokta (%252e/%255c)"; Desen = '%25(2e|5c)';         Seviye = "ORTA"; Aile = "gezinme" }
        # %252f yalnizca kodlanmis EGIK CIZGIDIR; ASP.NET'in kendi ReturnUrl
        # adresleri bunu dogal olarak tasir. Gezinme ailesine KONMAZ, yoksa
        # baska bir aile ile bulusup sahte "BIRLESIK ISTEK" YUKSEK'i uretir.
        @{ Ad = "cift kodlanmis egik cizgi (%252f)";  Desen = '%252f';              Seviye = "DUSUK"; Aile = "" }
        @{ Ad = "ters egik cizgi (backslash) yol";    Desen = '\\';                 Seviye = "DUSUK"; Aile = "" }
        @{ Ad = "WinSxS yolu";                        Desen = 'WinSxS';             Seviye = "ORTA"; Aile = "yol" }
        @{ Ad = "Temporary ASP.NET yolu";             Desen = 'Temporary(%20|\+| )ASP\.NET'; Seviye = "ORTA"; Aile = "yol" }
        @{ Ad = "derleyici/kabuk adi istek yolunda";  Desen = '(vbc|csc|cmd|powershell)\.exe'; Seviye = "ORTA"; Aile = "komut" }
        @{ Ad = "App_Code / App_Data yoluna istek";   Desen = '/App_(Code|Data|GlobalResources)/'; Seviye = "ORTA"; Aile = "yol" }
        # CVE-2026-105519: hazirlanmis "cookieless" yol dizileri IIS'in istek yolunu
        # farkli yorumlamasina ve yetkilendirmenin atlanmasina yol aciyor. ASP.NET'in
        # cookieless bicimi /(S(...))/ , /(A(...))/ , /(F(...))/ segmentleridir.
        # DIKKAT: Bazi uygulamalar cookieless oturumu MESRU olarak kullanir; bu kalip
        # tek basina istismar gostermez, incelenecek iz uretir.
        # KAPSAM: Tek kat kodlama (%2f, %28) kapsanir. CIFT kodlama (%252f, %2528)
        # KAPSAM DISIDIR: IIS yolu iki kez cozmedigi icin ASP.NET bunu cookieless
        # saymaz. %252f ayri bir DUSUK kalipla (yukarida) iz birakir; %2528 hicbir
        # kaliba takilmaz.
        # Seviye DUSUK: cookieless oturum mesru olarak da kullanilir. ORTA olsaydi ozet
        # mantigi bunu "ciddi" sayip cookieless kullanan her siteyi her kosuda KIRMIZI
        # gosterirdi; alarm yorgunlugu gercek bulguyu gizler.
        # 12 Aralik 2026 eki: Microsoft ve Huntress'in yayimladigi rehberlerde
        # ornek olarak verilen bicim /(X(...))/ . Onceki listede X YOKTU, yani
        # sektorun gosterdigi ana bicim hic aranmiyordu.
        @{ Ad = "cookieless yol segmenti ((S( / (A( / (F( / (X( )"; Desen = '(/|%2f)(\(|%28)[SAFX](\(|%28)'; Seviye = "DUSUK"; Aile = "cookieless" }

        # --- 12 Aralik 2026 eki: yayimlanan rehberlerden gelen yeni gostergeler ---
        # Derleyiciyi kiran karakterler. Bunlar en degerli isaret, cunku kamuya acik
        # istismarlardan biri ne cookieless segment ne WinSxS yolu kullanir; yalnizca
        # bu karakterleri ve dolgu uzunlugunu tasir.
        @{ Ad = "Unicode tirnak (derleyici kirma)"; Desen = '(\u201C|\u201D|\u201E|\u201F|\uFF02|%E2%80%9[CDEF]|%EF%BC%82)'; Seviye = "DUSUK"; Aile = "derleyici" }
        @{ Ad = "Unicode satir ayirici (U+2028)";   Desen = '(\u2028|%E2%80%A8)'; Seviye = "DUSUK"; Aile = "derleyici" }
        # CVE-2026-105519 istismar bicimlerinden biri. Microsoft bunun TEK BASINA
        # yeterli olmadigini belirtiyor; bu yuzden DUSUK ve ailesi "yol".
        @{ Ad = "WebResource.axd istegi";           Desen = 'WebResource\.axd';   Seviye = "DUSUK"; Aile = "yol" }
    )
    # Asiri uzun istek yolu: desenle olculemez, uzunlukla bakilir (asagida).
    # 259 karakterden uzun yollar framework'un supheli yol kontrolunu atliyor;
    # yalnizca dolgudan olusan 250-298 karakterlik yollar avlanma gostergesi.
    $uriUzunlukEsigi = 250

    # --- BILINEN SALDIRGAN IP LISTESI (son guncelleme: 15 Aralik 2026) ------
    # KAYNAK: yalnizca YAYIMLANMIS satici raporlarinda DOGRULANAN adresler.
    #   noc.org "ilk 18 saat" raporu  -> 34 adres (saldirinin geldigi IP)
    #   Rapid7 tehdit aktoru listesi  -> 20 adres (saldirinin geldigi IP)
    #   Bitdefender teknik danisma    -> 2 adres  (tarayici / elle islem kaynagi)
    #   Unit 42 (Palo Alto)           -> 2 adres  (istismar kaynagi)
    #   Field Effect                  -> 5 adres  (istismar kaynagi)
    #   Arctic Wolf                   -> 2 adres  (istismar kaynagi)
    #   Acronis TRU                   -> 5 adres  (istismar kaynagi)
    #   watchTowr                     -> 1 adres  (dogrulanmis kod calistirma)
    #   Logda aranan toplam: 71. DISA GIDEN 108 adres asagida $araclar icinde.
    # Kaynagi dogrulanamayan adres BILEREK alinmadi: kaynagi bilinmeyen adres
    # guvenlik duvarina yazilmaz. Paylasimli altyapi (Cloudflare, CDN, buyuk
    # bulut saglayicilarinin paylasimli uc noktalari, joker DNS hizmetleri,
    # dosya paylasim siteleri) satici "tek basina engellemeyin" dedigi icin
    # DISARIDA BIRAKILDI.
    #
    # 11 Aralik DUZELTMESI: Rapid7 67.220.7.79 adresini 67.220.72.79 olarak
    # duzeltti. Bazi ucuncu taraf IOC kopyalari hala duzeltilmemis hali
    # tasiyor; burada YALNIZ duzeltilmis adres vardir.
    #
    # NE DEMEK: eslesme "bu adres sunucuma GELDI" demektir. Tek basina
    # "ele gecirildi" DEMEK DEGILDIR; deneme de basarisiz olmus olabilir.
    # NE DEMEK DEGIL: listede olmamak temiz oldugunuzu gostermez. Bu
    # adreslerin cogu kiralik VPS'tir, saldirgan adres degistirir ve liste
    # her gun eskir. Asil kanit kalip eslesmeleri ve surec izleridir.
    $iocNoc = @(
        '164.92.64.214 143.198.77.151 164.92.72.228 45.33.83.40 62.210.87.211',
        '173.255.234.28 62.210.86.147 62.210.86.180 15.228.162.251 51.15.227.176',
        '45.32.123.21 173.255.234.233 51.158.98.93 20.107.5.148 66.228.36.22',
        '96.126.110.43 167.114.187.145 169.58.85.125 191.254.66.232 92.112.85.100',
        '92.112.168.245 209.242.201.214 173.214.176.186 45.84.44.164 185.216.105.8',
        '216.10.27.212 184.174.58.16 198.74.57.230 96.126.107.159 149.19.165.218',
        '138.185.96.242 62.169.17.182 81.17.100.107 62.210.77.248'
    ) -join ' '
    $iocAktor = @(
        '38.107.226.234 23.166.88.228 38.91.106.108 68.168.29.21',
        '169.197.142.15 67.220.73.34 38.143.66.60 68.168.29.23',
        '67.220.72.79 23.166.88.28 38.114.120.119 38.75.137.171',
        '23.166.88.129 67.220.85.202 68.164.5.119 38.91.107.112',
        '91.224.92.155 211.167.49.15 104.248.167.239 64.227.29.56'
    ) -join ' '
    # Bitdefender: tarama isteklerini GONDEREN kaynak adres ve taramadan sonraki
    # elle islem kaynagi. Satici "IIS loglarinda ararken ise yarar" diyor.
    $iocBitdefender = @(
        '149.71.98.81 177.72.161.228'
    ) -join ' '
    # Unit 42: "Exploit source" olarak etiketli. 198.211.104.54 HEM gelen istek
    # kaynagi HEM de yuk/beacon sunucusudur; bu yuzden asagidaki DISA GIDEN
    # listesinde de yer alir.
    $iocUnit42 = @(
        '168.144.137.247 198.211.104.54'
    ) -join ' '
    # 15 Aralik 2026 haftalik IOC gorevi (kullanici onayiyla eklendi).
    # Field Effect "how the campaign evolved": "exploit request source" olarak
    # etiketli adresler. Ayni kayittaki 192.42.116.100/.108/.143/.144 ve
    # 23.129.64.180 BILEREK ALINMADI: bilinen Tor cikis bloklarinda duruyorlar
    # (paylasimli altyapi; eslesme her Tor kullanicisi icin YUKSEK yazardi).
    # 143.244.55.0/24 de alinmadi: karsilastirma tam adresle yapilir, aralik aranamaz.
    $iocFieldEffect = @(
        '23.166.88.6 146.19.49.222 203.55.81.2 198.46.87.192 162.243.23.150'
    ) -join ' '
    # Arctic Wolf (11 Ara. guncellemesi): "Exploitation source; Sent
    # PowerShell-downloader exploit requests".
    $iocArcticWolf = @(
        '211.167.38.218 211.167.38.226'
    ) -join ' '
    # Acronis TRU "48 hours in" (10 Ara.): istismar istegi gonderen adresler
    # (ilk istek, kabuk komutlari, WinWatchdog operatoru, machine-key cekme).
    $iocAcronis = @(
        '45.3.54.103 65.111.26.133 179.43.140.215 79.133.42.141 5.253.57.10'
    ) -join ' '
    # watchTowr (12 Ara.): honeypot'ta DOGRULANMIS kod calistirma istegini gonderen adres.
    $iocWatchTowr = @(
        '187.15.134.252'
    ) -join ' '

    $iocKaynakIp = @{}
    foreach ($ip in ($iocNoc   -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'noc.org ilk-18-saat' } }
    foreach ($ip in ($iocAktor -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'Rapid7 tehdit aktoru' } }
    foreach ($ip in ($iocBitdefender -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'Bitdefender tarayici kaynagi' } }
    foreach ($ip in ($iocUnit42 -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'Unit 42 istismar kaynagi' } }
    foreach ($ip in ($iocFieldEffect -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'Field Effect istismar kaynagi' } }
    foreach ($ip in ($iocArcticWolf -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'Arctic Wolf istismar kaynagi' } }
    foreach ($ip in ($iocAcronis -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'Acronis TRU istismar kaynagi' } }
    foreach ($ip in ($iocWatchTowr -split '\s+')) { if ($ip) { $iocKaynakIp[$ip] = 'watchTowr dogrulanmis istismar' } }
    # On suzgec: once tek bir birlesik desenle bakilir, ancak eslesirse 9 kalip tek tek denenir.
    # Milyonlarca satirda 9 kat regex cagrisindan kacinmak icin.
    # DIKKAT: Buraya eklenmeyen bir kalip HIC calismaz; kalip listesiyle birlikte guncellenir.
    # DIKKAT: X harfi ve Unicode isaretleri buraya da eklendi; eklenmeseydi yeni
    # kaliplar listede dursa bile HIC calismazdi (on suzgec gecilemezdi).
    $onSuzgec = '\.\.|%2e|%25|\\|WinSxS|Temporary|\.exe|/App_|(\(|%28)[SAFX](\(|%28)|WebResource|\u201C|\u201D|\u201E|\u201F|\uFF02|\u2028|%E2%80|%EF%BC'

    # --- HTTP.sys "reason" degerleri: bicimsiz istek ailesi ---
    # Timer_* ve Connection_Abandoned gibi degerler normal trafikte de olusur, sayilmaz.
    $bicimsizSebepler = @("URL", "Verb", "Header", "Hostname", "BadRequest", "Request", "RequestLength", "URL_Length", "N/A")

    function Ekle-Bulgu {
        param([string]$Kaynak, [string]$Seviye, [string]$Tur, [string]$Dosya = "", [int]$Adet = 1, [string]$Ornek = "", [int]$Sinir = 0)
        if ($Sinir -le 0) { $Sinir = $ornekUzunluk }
        if ($Ornek.Length -gt $Sinir) {
            # Surrogate cift ortasindan bolmemek icin bir karakter geri alinir (CSV'de bozuk karakter olmasin)
            $kes = $Sinir
            if ([char]::IsHighSurrogate($Ornek[$kes - 1])) { $kes-- }
            $Ornek = $Ornek.Substring(0, $kes) + "..."
        }
        [void]$bulgular.Add([PSCustomObject]@{
            Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss"); Sunucu = $env:COMPUTERNAME
            Kaynak = $Kaynak; Seviye = $Seviye; Tur = $Tur; Dosya = $Dosya; Adet = $Adet; Ornek = $Ornek
        })
    }
    function Sure-Doldu { return ($kronometre.Elapsed.TotalMinutes -ge $toplamSureDk) }

    # --- Yardimci: kok yolunun sonundaki ters egik cizgiyi atar, SURUCU KOKUNU bozmaz ---
    # "C:\" -> "C:\" (TrimEnd yapilsa "C:" kalir ve Get-ChildItem o surucunun GECERLI dizinini tarar)
    function Duzelt-KokYolu {
        param([string]$Yol)
        if ($Yol -match '^[A-Za-z]:\\$') { return $Yol }
        return $Yol.TrimEnd('\')
    }

    Write-Host ""
    Write-Host "=== NemesIIS iz arama - $env:COMPUTERNAME (son $gunSayisi gun) ===" -ForegroundColor Cyan
    Write-Host "[i] Salt okunur calisir; tek yazdigi dosya rapordur." -ForegroundColor DarkGray
    Write-Host "[i] Cok dosyali web kokleri veya buyuk log agaclarinda tarama $toplamSureDk dk'yi asabilir." -ForegroundColor DarkGray
    Write-Host "    Ctrl+C ile kesilirse CSV HIC yazilmaz; beklemek daha iyidir." -ForegroundColor DarkGray
    Write-Host ""

    # --- Yardimci: W3C/HTTPERR bicimli bir log dosyasini alan farkinda tarar ---
    # TASARIM NOTLARI (bagimsiz inceleme sonrasi):
    #  * StreamReader kullanilir, Get-Content -ReadCount DEGIL. Sebep: ForEach-Object blogunda
    #    "break" kapsayici bir dongu bulamaz ve CAGIRANIN dongusunu kirar; boylece hem o dosyanin
    #    bulgulari yazilmadan atlanir hem de klasordeki diger dosyalar sessizce taranmaz kalirdi.
    #  * HTTPERR'de sebep alaninin BELGELENMIS adi "s-reason"dir; betik once "reason",
    #    sonra "s-reason" adini dener, boylece baslik hangi bicimde yazilmissa okunur.
    #  * Desenler YALNIZ URI alanina uygulanir; baslikta URI alani yoksa dosya taranmaz ve
    #    bu durum UYARI olarak bildirilir (sessizce "temiz" gorunmesin).
    #  * Satir tarihi okunabiliyorsa pencere disi satirlar sayilmaz: "Adet" gercekten son N gun.
    function Tara-Log {
        param([string]$Yol, [string]$Kaynak)
        $harita = @{}
        $desenSayac = @{}
        $sebepSayac = @{}
        $uriAlani = $null
        $ipAlani  = $null
        $uyariVerildi = $false
        $ipUyarisi    = $false
        $pencereDisi = 0
        $tarihOkunamadi = 0
        $tarihAlaniYok = $false
        $kesildi = $false
        $sinirBayt = $dosyaBasinaEnFazlaMB * 1MB
        $sr = $null
        $fs = $null
        # DIKKAT: StreamReader'in YOL alan yapicisi dosyayi FileShare.Read ile acar. HTTP.sys ve IIS
        # O GUNUN log dosyasini YAZMA erisimiyle acik tuttugu icin bu paylasim ihlali verir ve
        # izlerin bulunacagi en taze dosya hic taranamaz. Bu yuzden FileShare::ReadWrite ile acilir.
        try {
            $fs = New-Object System.IO.FileStream($Yol, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)
        }
        catch {
            if ($fs) { $fs.Dispose() }
            Ekle-Bulgu $Kaynak "UYARI" "log dosyasi acilamadi" $Yol 1 $_.Exception.Message
            return
        }
        try {
            $satirNo = 0
            while ($null -ne ($satir = $sr.ReadLine())) {
                # Bayt ve sure butcesi 5000 satirda bir kontrol edilir: her satirda fonksiyon
                # cagirmak milyonlarca satirlik logda butcenin buyuk kismini kendisi harcardi.
                $satirNo++
                # Cok uzun tek satir (bozuk/ikili dosya) butce kontrolunu atlatmasin diye
                # uzunluk esigi de kontrol tetikler.
                if (($satirNo % 5000) -eq 0 -or $satir.Length -gt 65536) {
                    if ($fs.Position -gt $sinirBayt -or (Sure-Doldu)) { $kesildi = $true; break }
                }
                if ($satir.Length -eq 0) { continue }
                if ($satir[0] -eq '#') {
                    # Baslik: "#Fields: date time cs-uri-stem ..." -> sutun haritasi
                    if ($satir -like "#Fields:*") {
                        $harita = @{}
                        $alanlar = @(($satir -replace '^#Fields:\s*', '') -split '\s+' | Where-Object { $_ })
                        for ($i = 0; $i -lt $alanlar.Count; $i++) { $harita[$alanlar[$i]] = $i }
                        $uriAlani = $null
                        foreach ($ad in @("cs-uri-stem", "cs-uri")) { if ($harita.ContainsKey($ad)) { $uriAlani = $ad; break } }
                        # Istemci IP alani: IOC karsilastirmasi bunsuz yapilamaz.
                        $ipAlani = $null
                        foreach ($ad in @("c-ip", "cs-client-ip")) { if ($harita.ContainsKey($ad)) { $ipAlani = $ad; break } }
                        if (-not $ipAlani -and -not $ipUyarisi) {
                            # Dosya basina satir yazmak yerine sayilir; kosu sonunda
                            # TEK bir ozet satiri yazilir, yoksa 20 log dosyasi 20
                            # ayni satir uretirdi.
                            $script:iocAlansizDosya++
                            $ipUyarisi = $true
                        }
                        if (-not $uriAlani -and -not $uyariVerildi) {
                            Ekle-Bulgu $Kaynak "UYARI" "baslikta URI alani yok, dosya taranamadi" $Yol 1 $satir
                            $uyariVerildi = $true
                        }
                    }
                    continue
                }
                if ($harita.Count -eq 0) {
                    if (-not $uyariVerildi) {
                        Ekle-Bulgu $Kaynak "UYARI" "#Fields basligi yok, dosya taranamadi" $Yol 1 ""
                        $uyariVerildi = $true
                    }
                    continue
                }
                $parcalar = @($satir -split '\s+' | Where-Object { $_ })
                # Satir tarihi: okunabiliyorsa pencere disi satirlar hic sayilmaz
                # Tarih KULTUR BAGIMSIZ okunur: W3C ve HTTPERR her zaman yyyy-MM-dd yazar, ama
                # TryParse CurrentCulture kullanir ve tr-TR'de bu bicim ayristirilamayabilir.
                # Ayristirilamazsa satir ATLANMAZ (sayilir) ve bu durum asagida bildirilir.
                if ($harita.ContainsKey("date") -and $parcalar.Count -gt $harita["date"]) {
                    $satirTarihi = [datetime]::MinValue
                    if ([datetime]::TryParseExact($parcalar[$harita["date"]], 'yyyy-MM-dd',
                            [System.Globalization.CultureInfo]::InvariantCulture,
                            [System.Globalization.DateTimeStyles]::None, [ref]$satirTarihi)) {
                        if ($satirTarihi -lt $esik.Date) { $pencereDisi++; continue }
                    } else { $tarihOkunamadi++ }
                } else { $tarihAlaniYok = $true }
                # HTTP.sys sebep alani: bicimsiz istekte asil sinyal budur (cs-uri "-" olsa bile).
                # Alanin BELGELENMIS adi "s-reason"dir (Log Parser HTTPERR girdi bicimi ve
                # Microsoft HTTP hata gunlugu sablonu boyle yazar). "reason" adi once
                # denenir cunku bazi ozellestirilmis basliklarda o bicimde gorulebiliyor;
                # ikisi de denendigi icin hangi ad kullanilirsa kullanilsin okunur.
                foreach ($sebepAdi in @("reason", "s-reason")) {
                    if ($harita.ContainsKey($sebepAdi) -and $parcalar.Count -gt $harita[$sebepAdi]) {
                        $sebep = $parcalar[$harita[$sebepAdi]]
                        if ($bicimsizSebepler -contains $sebep) {
                            if (-not $sebepSayac.ContainsKey($sebep)) { $sebepSayac[$sebep] = @{ Adet = 0; Ornek = $satir } }
                            $sebepSayac[$sebep].Adet++
                        }
                        break
                    }
                }
                # IOC IP karsilastirmasi EN ONDE yapilir. Asagidaki uc "continue"
                # URI alani olmayan, kisa ya da cs-uri'si "-" olan satirlari atar.
                # Ama BICIMSIZ istek tam da saldirinin imzasidir ve HTTPERR onu
                # "-" olarak yazar. Kontrol asagida kalsaydi, bilinen saldirgan
                # adresinden gelen EN KOTU istek hic gorulmezdi.
                $iocEslesti = $false
                if ($ipAlani -and $parcalar.Count -gt $harita[$ipAlani]) {
                    $script:iocBakilanSatir++
                    $istemciIp = $parcalar[$harita[$ipAlani]]
                    if ($istemciIp -and $iocKaynakIp.ContainsKey($istemciIp)) {
                        $iocAd = "BILINEN SALDIRGAN IP: $istemciIp"
                        if (-not $desenSayac.ContainsKey($iocAd)) {
                            $desenSayac[$iocAd] = @{ Adet = 0; Seviye = "YUKSEK"
                                Ornek = "kaynak: $($iocKaynakIp[$istemciIp]) | ilk satir: $satir" }
                        }
                        $desenSayac[$iocAd].Adet++
                        $iocEslesti = $true
                    }
                }

                if (-not $uriAlani) { continue }
                if ($parcalar.Count -le $harita[$uriAlani]) { continue }
                $uri = $parcalar[$harita[$uriAlani]]
                # Uzunluk olcumu icin YOL ayri tutulur. Istismar YOLU dolguyla uzatir;
                # mesru OData/rapor sorgulari ise SORGU DIZESINI uzatir. Ikisi birlikte
                # olculdugunde her normal API cagrisi "asiri uzun yol" sayiliyordu
                # (12 Aralik 2026 saha kosusu: tek sunucuda 148 sahte bulgu).
                # HTTPERR'de sorgu cs-uri icinde YAPISIK gelir, ayri alan yoktur.
                # $uriYol = $uri denildiginde olcum sorguyu da sayiyor ve
                # uygulamanin kendi uzun adresleri "asiri uzun yol" oluyordu.
                $uriYol = ($uri -split '\?', 2)[0]
                if ($harita.ContainsKey("cs-uri-query") -and $parcalar.Count -gt $harita["cs-uri-query"]) {
                    $q = $parcalar[$harita["cs-uri-query"]]
                    if ($q -and $q -ne "-") { $uri = "$uri?$q" }
                }
                if (-not $uri -or $uri -eq "-") { continue }

                # Bu istekte hangi GOSTERGE AILELERI eslesti? Iki ayri aile ayni
                # istekte bulusursa asagida birlesik YUKSEK kayit uretilir.
                $aileler = @{}
                if ($iocEslesti) { $aileler["ioc"] = $true }

                # UZUNLUK once olculur: desenle bakilamaz ve on suzgecten GECMEZ.
                # Suzgecin icine konsaydi, hicbir isaret tasimayan ama yalnizca
                # dolguyla uzatilmis istismar varyanti tamamen kacirilirdi.
                if ($uriYol.Length -gt $uriUzunlukEsigi) {
                    $uzunAd = "asiri uzun istek yolu ($uriUzunlukEsigi+ karakter)"
                    if (-not $desenSayac.ContainsKey($uzunAd)) { $desenSayac[$uzunAd] = @{ Adet = 0; Ornek = $uriYol; Seviye = "DUSUK" } }
                    $desenSayac[$uzunAd].Adet++
                    $aileler["uzunluk"] = $true
                }

                # On suzgec: butun kaliplari her satirda denememek icin tek birlesik desen
                if ($uri -match $onSuzgec) {
                    foreach ($k in $kaliplar) {
                        if ($uri -match $k.Desen) {
                            if (-not $desenSayac.ContainsKey($k.Ad)) { $desenSayac[$k.Ad] = @{ Adet = 0; Ornek = $uri; Seviye = $k.Seviye } }
                            $desenSayac[$k.Ad].Adet++
                            # Ailesi bos olan kalip (ters egik cizgi) birlesime KATILMAZ:
                            # tek basina cok gurultulu, sahte YUKSEK uretirdi.
                            if ($k.Aile) { $aileler[$k.Aile] = $true }
                        }
                    }
                }

                # IKI AYRI AILE ayni istekte -> birlesik kayit, YUKSEK.
                if ($aileler.Count -ge 2) {
                    $bAd = "BIRLESIK ISTEK: " + (($aileler.Keys | Sort-Object) -join " + ")
                    if (-not $desenSayac.ContainsKey($bAd)) { $desenSayac[$bAd] = @{ Adet = 0; Ornek = $uri; Seviye = "YUKSEK" } }
                    $desenSayac[$bAd].Adet++
                }
            }
        } catch {
            Ekle-Bulgu $Kaynak "UYARI" "log okunurken hata" $Yol 1 $_.Exception.Message
        } finally {
            if ($sr) { $sr.Close(); $sr.Dispose() }
            if ($fs) { $fs.Dispose() }
        }
        foreach ($ad in $desenSayac.Keys) {
            $d = $desenSayac[$ad]
            Ekle-Bulgu $Kaynak $d.Seviye $ad $Yol $d.Adet $d.Ornek
        }
        foreach ($sebep in $sebepSayac.Keys) {
            Ekle-Bulgu $Kaynak "ORTA" "HTTP.sys bicimsiz istek (reason=$sebep)" $Yol $sebepSayac[$sebep].Adet $sebepSayac[$sebep].Ornek
        }
        if ($pencereDisi -gt 0) {
            Ekle-Bulgu $Kaynak "BILGI" "pencere disi satir atlandi (son $gunSayisi gunden eski)" $Yol $pencereDisi ""
        }
        # Iki durum AYRILIR:
        #  - tarih alani hic yoksa pencere suzgeci HIC calismamistir -> UYARI (kapsam boslugu).
        #  - tek tuk satir bozuksa (disk dolmasi, kirpik satir) suzgec calismistir -> BILGI.
        #    Aksi halde 10 milyon satirlik tertemiz bir dosyada tek bozuk satir yuzunden
        #    "guvence sayilmaz" uyarisi cikar ve rapor gereksiz yere supheli gorunurdu.
        if ($tarihAlaniYok) {
            Ekle-Bulgu $Kaynak "UYARI" "log basliginda tarih alani yok, pencere suzgeci uygulanmadi" $Yol 1 `
                "Bu dosyadaki Adet degerleri son $gunSayisi gunu degil, dosyanin tamamini kapsiyor"
        } elseif ($tarihOkunamadi -gt 0) {
            Ekle-Bulgu $Kaynak "BILGI" "tarihi okunamayan satir" $Yol $tarihOkunamadi `
                "Bu satirlar pencere disi olsa bile sayildi (bozuk/kirpik satir olabilir)"
        }
        if ($kesildi) {
            Ekle-Bulgu $Kaynak "UYARI" "tarama bu dosyada KESILDI (boyut/sure siniri)" $Yol 1 "Dosyanin tamami taranmadi: kapsam boslugu"
        }
    }

    # IOC karsilastirmasinin GORUNUR olmasi icin sayaclar. Bu aracin ilkesi
    # "bakamadigini soyle"; bakabildigini de soylemeli, yoksa operator kontrolun
    # calisip calismadigini raporadan anlayamaz.
    $script:webKokTaranan    = 0
    $script:webKokKismi      = 0
    $script:iocBakilanSatir  = 0
    $script:iocAlansizDosya  = 0

    # --- 1) HTTP.sys hata loglari (HTTPERR) ---
    Write-Host "[1/6] HTTP.sys hata loglari (HTTPERR)..." -ForegroundColor Yellow
    # Klasor registry'den degistirilebilir; once oraya bakilir.
    $httperrKlasor = Join-Path $env:windir "System32\LogFiles\HTTPERR"
    try {
        $p = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\HTTP\Parameters" -ErrorAction Stop
        if ($p.ErrorLoggingDir) { $httperrKlasor = Join-Path ([System.Environment]::ExpandEnvironmentVariables($p.ErrorLoggingDir)) "HTTPERR" }
        if ($null -ne $p.EnableErrorLogging -and $p.EnableErrorLogging -eq 0) {
            Ekle-Bulgu "HTTPERR" "UYARI" "HTTP.sys hata loglamasi KAPALI" "registry" 1 "EnableErrorLogging=0 -> bu kaynak hic veri uretmiyor"
        }
    } catch {
        Ekle-Bulgu "HTTPERR" "UYARI" "HTTP.sys ayarlari registry'den okunamadi" "HKLM:\...\HTTP\Parameters" 1 `
            "Log yolu ve loglamanin acik olup olmadigi dogrulanamadi: $($_.Exception.Message)"
    }
    if (Test-Path $httperrKlasor) {
        # Erisim denemesi AYRICA yapilir: Get-ChildItem -Filter erisim hatasini
        # sessizce yutup bos liste donebiliyor; bos liste de asagida "kayit yok"
        # sayilacagi icin okunamayan klasor yanlislikla temiz gorunurdu.
        $hKlasorHata = $null
        try { [void][System.IO.Directory]::EnumerateFileSystemEntries($httperrKlasor).GetEnumerator().MoveNext() }
        catch { $hKlasorHata = $_.Exception }
        $dosyalar = @(Get-ChildItem -LiteralPath $httperrKlasor -Filter "*.log" -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -ge $esik } | Sort-Object LastWriteTime -Descending)
        Write-Host "      $($dosyalar.Count) dosya ($httperrKlasor)" -ForegroundColor DarkGray
        # 15 Aralik 2026 saha kosusu dersi: HTTP.sys bu klasore YALNIZ reddettigi
        # istek oldugunda yazar. Klasor okunabildi ve bossa bu "reddedilen istek
        # kaydi yok" demektir, kapsam boslugu degil -> BILGI. Klasor OKUNAMADIYSA
        # (erisim hatasi) kapsam boslugu olarak kalir -> UYARI. Loglamanin kapali
        # oldugu ya da registry'nin okunamadigi durum yukarida ayrica UYARI yazar.
        if ($dosyalar.Count -eq 0) {
            if ($hKlasorHata) {
                Ekle-Bulgu "HTTPERR" "UYARI" "klasor okunamadi (kapsam boslugu)" $httperrKlasor 1 "$($hKlasorHata.Message)"
            } else {
                $hNot = "Klasor okundu; HTTP.sys yalniz reddettigi istek olunca yazar"
                # Arama notu (hukmu degistirmez): IIS kurulu sunucuda klasorde
                # tarihten bagimsiz HIC .log yoksa bu olagan disidir; eski
                # dosyalar kendiliginden silinmez, log silinmis olabilir.
                if ($iisKurulu -and @(Get-ChildItem -LiteralPath $httperrKlasor -Filter "*.log" -ErrorAction SilentlyContinue).Count -eq 0) {
                    $hNot += ". DIKKAT: IIS kurulu ama klasorde HIC log dosyasi yok; log silinmis olabilir, elle bakin"
                }
                Ekle-Bulgu "HTTPERR" "BILGI" "son $gunSayisi gunde HTTP.sys hata kaydi yok" $httperrKlasor 0 $hNot
            }
        }
        $tarananH = 0
        foreach ($d in $dosyalar) {
            if (Sure-Doldu) {
                Ekle-Bulgu "HTTPERR" "UYARI" "sure butcesi doldu, kalan dosyalar taranmadi" $httperrKlasor ($dosyalar.Count - $tarananH) ""
                break
            }
            Tara-Log -Yol $d.FullName -Kaynak "HTTPERR"; $tarananH++
        }
    } else {
        Ekle-Bulgu "HTTPERR" "UYARI" "klasor bulunamadi (kapsam boslugu)" $httperrKlasor 1 ""
    }

    # --- 2) IIS W3C site loglari ---
    Write-Host "[2/6] IIS site loglari..." -ForegroundColor Yellow
    # Gercek log yolu site ayarindadir; varsayilan yol yanlis olabilir (D:\IISLogs vb.).
    $logKokler = New-Object System.Collections.ArrayList
    try {
        Import-Module WebAdministration -ErrorAction Stop

        # 15 Aralik 2026 saha kosusu dersi: log yeri yalniz site ayarindan
        # okunuyordu. IIS'te iki durum daha var: (a) sunucu duzeyi MERKEZI
        # loglama - loglar site klasorune degil, ayri bir klasore yazilir;
        # (b) site loglamasi KAPALI ya da bicim W3C degil. Ikisinde de betik
        # nedenini yazmadan "log bulunamadi" diyordu.
        # Sunucu duzeyi log modu: Site / CentralW3C / CentralBinary
        $logModu = "Site"
        try {
            $m = Get-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.applicationHost/log' -Name centralLogFileMode -ErrorAction Stop
            if ($null -ne $m -and $m.PSObject.Properties['Value']) { $m = $m.Value }
            if ($m) { $logModu = [string]$m }
        } catch {
            Ekle-Bulgu "IIS" "UYARI" "sunucu duzeyi log modu okunamadi, site ayarlarina bakildi" "applicationHost.config" 1 $_.Exception.Message
        }
        if ($logModu -eq "CentralW3C") {
            # Merkezi W3C: tum siteler tek klasore yazar. Site klasorleri de
            # asagida eklenir (zarari yok, kapsami genisletir).
            try {
                $md = Get-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.applicationHost/log/centralW3CLogFile' -Name directory -ErrorAction Stop
                if ($null -ne $md -and $md.PSObject.Properties['Value']) { $md = $md.Value }
                if ($md) {
                    $md = [System.Environment]::ExpandEnvironmentVariables([string]$md)
                    if (-not $logKokler.Contains($md)) { [void]$logKokler.Add($md) }
                    Ekle-Bulgu "IIS" "BILGI" "merkezi W3C loglama acik, merkezi klasor taraniyor" $md 1 "centralLogFileMode=CentralW3C"
                }
            } catch {
                Ekle-Bulgu "IIS" "UYARI" "merkezi W3C log klasoru okunamadi" "applicationHost.config" 1 $_.Exception.Message
            }
        } elseif ($logModu -eq "CentralBinary") {
            # Ikili (.ibl) merkezi log metin olarak okunamaz: kapsam boslugu
            Ekle-Bulgu "IIS" "UYARI" "merkezi IKILI loglama acik (.ibl), satirlar okunamaz (kapsam boslugu)" "applicationHost.config" 1 "centralLogFileMode=CentralBinary; W3C'ye cevirin ya da Log Parser ile ayrica bakin"
        } elseif ($logModu -ne "Site") {
            # Bilinmeyen deger (or. sayi): hangi klasore yazildigi bilinemez
            Ekle-Bulgu "IIS" "UYARI" "sunucu duzeyi log modu taninmadi, site ayarlarina bakildi" "applicationHost.config" 1 "centralLogFileMode=$logModu"
        }

        foreach ($site in @(Get-ChildItem IIS:\Sites -ErrorAction Stop)) {
            if ($logModu -eq "Site") {
                # Site bazli modda loglamanin acik ve W3C olup olmadigi yazilir
                if ($site.logFile.enabled -eq $false) {
                    Ekle-Bulgu "IIS" "UYARI" "site loglamasi KAPALI (kapsam boslugu)" ([string]$site.Name) 1 "logFile.enabled=false -> bu site icin hic istek kaydi yok"
                    continue
                }
                $bicim = [string]$site.logFile.logFormat
                if ($bicim -and $bicim -ne "W3C") {
                    Ekle-Bulgu "IIS" "UYARI" "site log bicimi W3C degil, satirlar okunamaz (kapsam boslugu)" ([string]$site.Name) 1 "logFile.logFormat=$bicim"
                }
                # IIS 8.5+: hedef yalniz ETW ise dosyaya hic satir yazilmaz
                # (ozellik eski IIS'te yoktur; bos ise atlanir)
                $hedef = [string]$site.logFile.logTargetW3C
                if ($hedef -and $hedef -match 'ETW' -and $hedef -notmatch 'File') {
                    Ekle-Bulgu "IIS" "UYARI" "site loglari yalniz ETW'ye gidiyor, dosya yok (kapsam boslugu)" ([string]$site.Name) 1 "logFile.logTargetW3C=$hedef"
                }
            }
            $dizin = $site.logFile.directory
            if ($dizin) {
                $dizin = [System.Environment]::ExpandEnvironmentVariables($dizin)
                if (-not $logKokler.Contains($dizin)) { [void]$logKokler.Add($dizin) }
            }
        }
    } catch {
        # IIS kurulu degilse WebAdministration modulunun olmamasi NORMALDIR
        if ($iisKurulu) { Ekle-Bulgu "IIS" "UYARI" "IIS modulu okunamadi, varsayilan yola bakildi" "" 1 $_.Exception.Message }
        else { Ekle-Bulgu "IIS" "BILGI" "IIS kurulu degil, bu kaynak atlandi" "" 1 "IIS olmayan sunucu bu zafiyetin hedefi degildir" }
    }
    if ($logKokler.Count -eq 0) { [void]$logKokler.Add("$env:SystemDrive\inetpub\logs\LogFiles") }
    $iisDosyaSayisi = 0
    foreach ($kok in $logKokler) {
        if (-not (Test-Path $kok)) {
            if ($iisKurulu) { Ekle-Bulgu "IIS" "UYARI" "log klasoru yok (kapsam boslugu)" $kok 1 "" }
            continue
        }
        $dosyalar = @(Get-ChildItem -LiteralPath $kok -Filter "*.log" -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -ge $esik } | Sort-Object LastWriteTime -Descending)
        $iisDosyaSayisi += $dosyalar.Count
        $tarananI = 0
        foreach ($d in $dosyalar) {
            if (Sure-Doldu) {
                Ekle-Bulgu "IIS" "UYARI" "sure butcesi doldu, kalan dosyalar taranmadi" $kok ($dosyalar.Count - $tarananI) ""
                break
            }
            Tara-Log -Yol $d.FullName -Kaynak "IIS"; $tarananI++
        }
    }
    Write-Host "      $iisDosyaSayisi dosya" -ForegroundColor DarkGray
    if ($iisDosyaSayisi -eq 0) {
        if ($iisKurulu) { Ekle-Bulgu "IIS" "UYARI" "son $gunSayisi gunde IIS log dosyasi bulunamadi" ($logKokler -join "; ") 1 "Kapsam boslugu" }
    }

    # --- IOC karsilastirma ozeti: kontrolun CALISTIGINI gorunur kilar ---
    if ($script:iocBakilanSatir -gt 0) {
        Ekle-Bulgu "IOC" "BILGI" "bilinen saldirgan IP listesiyle karsilastirildi" "" $script:iocBakilanSatir `
            ("$($iocKaynakIp.Count) adres, son $gunSayisi gun. Ters proxy veya yuk dengeleyici " +
             "arkasinda bu kontrol KOR calisir: eslesme cikmamasi guvence DEGILDIR. Sebep: " +
             "c-ip dengeleyicinin adresidir, gercek istemci X-Forwarded-For'dadir ve IIS onu " +
             "varsayilan olarak loglamaz.") 400
    } else {
        Ekle-Bulgu "IOC" "BILGI" "karsilastirilacak log satiri yoktu" "" 0 `
            "$($iocKaynakIp.Count) adresli liste yuklu ama son $gunSayisi gunde c-ip ile okunan satir olmadi"
    }
    if ($script:iocAlansizDosya -gt 0) {
        Ekle-Bulgu "IOC" "BILGI" "c-ip alani olmayan log dosyasi" "" $script:iocAlansizDosya `
            "bu dosyalarda IOC karsilastirmasi YAPILAMADI; kalip taramasi etkilenmedi"
    }

    # --- 3) Temporary ASP.NET Files: yeni derleme izi (tek basina kanit degil) ---
    # -Recurse ile tarar. Butce dolduysa HIC baslamaz: yoksa DC tarafindaki bekleme
    # suresi asilir ve bu sunucunun TUM olcumu cope gider.
    if (Sure-Doldu) {
        Ekle-Bulgu "ASPNET" "UYARI" "sure butcesi doldu, bu kaynak hic taranmadi" "" 1 "Kapsam boslugu"
    } else {
    Write-Host "[3/6] Temporary ASP.NET Files..." -ForegroundColor Yellow
    foreach ($kok in @(
        "$env:windir\Microsoft.NET\Framework64\v4.0.30319\Temporary ASP.NET Files",
        "$env:windir\Microsoft.NET\Framework\v4.0.30319\Temporary ASP.NET Files",
        "$env:windir\Microsoft.NET\Framework64\v2.0.50727\Temporary ASP.NET Files",
        "$env:windir\Microsoft.NET\Framework\v2.0.50727\Temporary ASP.NET Files")) {
        if (-not (Test-Path $kok)) { continue }
        # ERISIM REDDI SESSIZ KALMASIN (WebKok ile ayni kalip). Bu kaynak yalniz
        # BILGI uretir ve hukmu etkilemez; bu yuzden atlama da BILGI yazilir,
        # ama "yeni derleme yok" guvencesi verilmez.
        $gcHata = $null
        $yeni = @(Get-ChildItem -LiteralPath $kok -Recurse -File -ErrorAction SilentlyContinue -ErrorVariable gcHata |
            Where-Object { $_.LastWriteTime -ge $esik })
        if ($gcHata -and $gcHata.Count -gt 0) {
            Ekle-Bulgu "TempASPNET" "BILGI" "klasorun bir bolumu okunamadi" $kok $gcHata.Count `
                "erisim reddi; bu klasor icin 'yeni derleme yok' guvence DEGILDIR"
        }
        if ($yeni.Count -gt 0) {
            $enYeni = ($yeni | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
            Ekle-Bulgu "TempASPNET" "BILGI" "son $gunSayisi gunde yeni derleme dosyasi" $kok $yeni.Count `
                "en yeni: $($enYeni.Name) ($($enYeni.LastWriteTime)) - uygulama guncellemesi de ayni izi birakir"
        }
    }

    }

    # --- 4) Calisan w3wp.exe alt surecleri (ANLIK goruntu) ---
    Write-Host "[4/6] w3wp.exe alt surecleri..." -ForegroundColor Yellow
    try {
        $tumSurecler = @(Get-CimInstance Win32_Process -ErrorAction Stop)
        $w3wpler = @($tumSurecler | Where-Object { $_.Name -eq "w3wp.exe" })
        Write-Host "      $($w3wpler.Count) w3wp.exe sureci" -ForegroundColor DarkGray
        # --- 12 Aralik 2026 eki: machineKey hirsizligi ---
        # NEDEN EN ONEMLI IZ: yama saldirganin erisimini KALDIRMAZ. Calinmis makine
        # anahtariyla saldirgan gecerli oturum cerezi uretebilir ve komut calistirabilir;
        # yamali bir sunucuda bile. Bu yuzden anahtar arama izi YUKSEK sayilir.
        $anahtarTerimi = 'machineKey|validationKey|decryptionKey|ValidationKeyInternal|DecryptionKeyInternal|AutoGenKeys|GetApplicationConfig|WebConfigurationManager'
        # Bu araclarin w3wp ALTINDA calismasi normal degildir.
        $anahtarArac   = '^(find|findstr|reg|appcmd|aspnet_regiis)\.exe$'
        # Bu IKI arac dogrudan ASP.NET yapilandirmasini/anahtarini okumak icindir;
        # komut satirinda terim gecmese bile anahtar arama sayilir.
        # (find/findstr/reg geneldir: onlar ancak terimle birlikte sayilir.)
        $anahtarAracOzel = '^(appcmd|aspnet_regiis)\.exe$'
        # Kesif komutlari: rehberlerde sayilan tam liste.
        $kesifKomut    = '^(whoami|hostname|ipconfig|tasklist|netstat|net|net1|route|arp|nltest|systeminfo|quser|klist|query)\.exe$'
        # Kabuk / script yorumlayicisi / LOLBin.
        $kabukKomut    = '^(cmd|powershell|pwsh|wscript|cscript|mshta|rundll32|regsvr32|certutil|bitsadmin|curl|schtasks|wmic|installutil|msbuild)\.exe$'

        foreach ($w in $w3wpler) {
            $cocuklar = @($tumSurecler | Where-Object { $_.ParentProcessId -eq $w.ProcessId })
            $derleyiciVar = $false; $kabukVar = $false
            foreach ($c in $cocuklar) {
                $komutSatiri = [string]$c.CommandLine

                if ($c.Name -match '^(vbc|csc)\.exe$') { $derleyiciVar = $true }
                if ($c.Name -match $kabukKomut) { $kabukVar = $true }

                # Anahtar arama izi her seyin onunde gelir: ayri bir bulgu adiyla yazilir
                # ki ozetde "w3wp alt sureci" yiginina karisip gozden kacmasin.
                if ($komutSatiri -match $anahtarTerimi -or $c.Name -match $anahtarAracOzel) {
                    Ekle-Bulgu "Surec" "YUKSEK" "machineKey ARAMA izi (w3wp altinda)" "" 1 `
                        "$($c.Name) (PID $($c.ProcessId)) | $komutSatiri" 1000
                    continue
                }

                # Kabuk/LOLBin, kesif komutu ve anahtar araci = YUKSEK.
                # vbc/csc ASP.NET derlemesinde NORMALDIR -> BILGI (tek basina).
                $seviye = if ($c.Name -match $kabukKomut -or $c.Name -match $kesifKomut -or $c.Name -match $anahtarArac) { "YUKSEK" }
                          elseif ($c.Name -match '^(vbc|csc|conhost|cvtres)\.exe$') { "BILGI" } else { "ORTA" }
                # Komut satiri en degerli kanittir: bu bulguda ornek daha uzun tutulur.
                $ornek = "$($c.Name) (PID $($c.ProcessId)) | $komutSatiri"

                # conhost.exe, w3wp altinda bir KONSOL uygulamasinin calistirildigini
                # gosterir; o uygulama anlik goruntu alinmadan once kapanmis olabilir.
                # Cogu zaman ASP.NET derlemesi (csc/vbc) yuzundendir ve normaldir, ama
                # somuru zinciri de tam olarak ayni izi birakir. Seviye DEGISMEZ (BILGI);
                # yalnizca operatore nereye bakacagi yazilir, yoksa satir anlamsiz kalir.
                if ($c.Name -match '^conhost\.exe$') {
                    $ornek += " || NOT: bu conhost surecini hangi uygulamanin baslattigini Security 4688 ile dogrulayin (ebeveyn w3wp.exe). csc/vbc ise normal; cmd/powershell/mshta ise elden inceleyin."
                }

                Ekle-Bulgu "Surec" $seviye "w3wp.exe alt sureci" "" 1 $ornek 1000
            }

            # Belgelenen zincir: w3wp derleyiciyi calistirir, hemen ardindan kabuk acilir.
            # Tek basina derleme normaldir; kabukla AYNI ANDA gorulmesi normal degildir.
            if ($derleyiciVar -and $kabukVar) {
                Ekle-Bulgu "Surec" "YUKSEK" "ayni w3wp altinda HEM derleyici HEM kabuk sureci" "" 1 `
                    "PID $($w.ProcessId): derleme ile kabuk birlikte - belgelenen istismar zinciri"
            }
        }
        if ($w3wpler.Count -eq 0) {
            # IIS kuruluysa havuzlar durmus olabilir -> kapsam boslugu (UYARI).
            # IIS kurulu DEGILSE w3wp sureci olmamasi normaldir -> BILGI.
            if ($iisKurulu) {
                Ekle-Bulgu "Surec" "UYARI" "calisan w3wp.exe yok, surec kaynagindan veri alinamadi" "" 1 `
                    "Uygulama havuzlari durmus olabilir; bu kaynak icin 'bulgu yok' guvence degildir"
            } else {
                Ekle-Bulgu "Surec" "BILGI" "IIS kurulu degil, calisan w3wp.exe yok" "" 1 `
                    "IIS olmayan sunucuda beklenen durum"
            }
        } else {
            Ekle-Bulgu "Surec" "BILGI" "anlik goruntu alindi" "" $w3wpler.Count `
                "Kisa omurlu surecler gorulmez; kalici kontrol icin Sysmon ID 1 / Security 4688 (ebeveyn w3wp.exe)"
        }
    } catch {
        Ekle-Bulgu "Surec" "UYARI" "surec listesi okunamadi" "" 1 $_.Exception.Message
    }

    # --- 5) Web koklerinde son gunlerde degismis script dosyalari ---
    Write-Host "[5/6] Web koklerindeki degismis dosyalar..." -ForegroundColor Yellow
    $uzantilar = @(".aspx", ".asmx", ".ashx", ".asax", ".ascx")
    # DIKKAT: ToLower() KULTUR DUYARLIDIR. tr-TR yerel ayarinda buyuk "I" harfi kucultuldugunde
    # NOKTASIZ bir harfe doner; kucultulen yol gercek dosya yolu olarak kullanilirsa
    # "D:\WebSites\Intranet" yolu bulunamaz ve
    # o site SESSIZCE taranmaz. Bu yuzden yol HIC degistirilmez; tekillestirme buyuk/kucuk harf
    # duyarsiz bir karsilastiriciyla yapilir.
    $webKokler = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    [void]$webKokler.Add((Duzelt-KokYolu "$env:SystemDrive\inetpub\wwwroot"))
    try {
        Import-Module WebAdministration -ErrorAction Stop
        foreach ($site in @(Get-ChildItem IIS:\Sites -ErrorAction Stop)) {
            $yol = $site.PhysicalPath
            if ($yol) {
                $yol = [System.Environment]::ExpandEnvironmentVariables($yol)
                [void]$webKokler.Add((Duzelt-KokYolu $yol))
            }
        }
    } catch {
        # Sessiz kalinmaz: site yollari okunamadiysa yalniz varsayilan kok taranir ve
        # "bulgu yok" sonucu bu kokler icin guvence sayilmaz.
        if ($iisKurulu) { Ekle-Bulgu "WebKok" "UYARI" "IIS site yollari okunamadi, yalniz varsayilan kok tarandi" "" 1 $_.Exception.Message }
        else { Ekle-Bulgu "WebKok" "BILGI" "IIS kurulu degil, web koku taranmadi" "" 1 "IIS olmayan sunucuda beklenen durum" }
    }
    foreach ($kok in $webKokler) {
        if ($kok.StartsWith("\\")) {
            # UNC kok: ag uzerinden recurse cok yavas olabilir, taranmaz ve bildirilir
            Ekle-Bulgu "WebKok" "UYARI" "ag paylasimindaki kok taranmadi" $kok 1 "Bu kok icin ayrica kontrol gerekir"
            continue
        }
        if (-not (Test-Path $kok)) {
            if ($iisKurulu) { Ekle-Bulgu "WebKok" "UYARI" "web koku bulunamadi (kapsam boslugu)" $kok 1 "Birim bagli olmayabilir veya yol degismis olabilir" }
            continue
        }
        if (Sure-Doldu) { Ekle-Bulgu "WebKok" "UYARI" "sure butcesi doldu, kok taranmadi" $kok 1 ""; continue }
        # ERISIM REDDI SESSIZ KALMASIN: SilentlyContinue, ACL'li alt agaci
        # (App_Data vb.) sessizce atlar. Atlanan agaca "tarandi" demek,
        # olculemeyen seye kanit yazmak olur.
        $gcHata = $null
        $degisen = @(Get-ChildItem -LiteralPath $kok -Recurse -File -ErrorAction SilentlyContinue -ErrorVariable gcHata |
            Where-Object { $uzantilar -contains $_.Extension.ToLowerInvariant() -and $_.LastWriteTime -ge $esik })
        if ($gcHata -and $gcHata.Count -gt 0) {
            $script:webKokKismi++
            Ekle-Bulgu "WebKok" "UYARI" "kokun bir bolumu okunamadi" $kok $gcHata.Count `
                "erisim reddi veya kirik baglanti; bu agac icin 'bulgu yok' guvence DEGILDIR"
        }
        $script:webKokTaranan++
        if ($degisen.Count -eq 0) { continue }
        if ($degisen.Count -gt $webKokEnFazlaBulgu) {
            # Toplu yayin yapilmissa binlerce dosya normaldir; tek tek listelemek raporu bogar
            $enYeni = ($degisen | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
            Ekle-Bulgu "WebKok" "BILGI" "cok sayida dosya degismis (toplu yayin olabilir)" $kok $degisen.Count `
                "en yeni: $($enYeni.FullName) ($($enYeni.LastWriteTime))"
        } else {
            # 12 Aralik 2026 eki: rehberlerde gecen web shell ad kaliplari.
            # Bu adlar normal bir uygulamada bulunmaz; ORTA yerine YUKSEK yazilir.
            $shellAd = '^(_vti_[0-9a-f]{6}|w[0-9a-f]{8}|sh)\.aspx$'
            foreach ($d in $degisen) {
                if ($d.Name -match $shellAd) {
                    Ekle-Bulgu "WebKok" "YUKSEK" "web shell ad kalibina uyan dosya" $d.FullName 1 `
                        "$($d.LastWriteTime) - bu ad bicimi normal uygulamada bulunmaz"
                } else {
                    Ekle-Bulgu "WebKok" "ORTA" "son $gunSayisi gunde degismis script dosyasi" $d.FullName 1 "$($d.LastWriteTime)"
                }
            }
        }
    }

    if ($script:webKokTaranan -gt 0) {
        $kanit = if ($script:webKokKismi -gt 0) {
            "$($script:webKokKismi) kokte erisim reddi var, o agaclar EKSIK tarandi"
        } else {
            "bu kadar kok eksiksiz gezildi; son $gunSayisi gunde degismis script dosyasi arandi"
        }
        Ekle-Bulgu "WebKok" "BILGI" "web koku tarandi" "" $script:webKokTaranan $kanit
    } elseif ($iisKurulu) {
        # UYARI yalniz IIS KURULU sunucuda anlamlidir. IIS yoksa taranacak kok
        # olmamasi beklenen durumdur; UYARI yazmak sahte kapsam boslugu uretir.
        Ekle-Bulgu "WebKok" "UYARI" "hic web koku taranmadi" "" 1 `
            "bu kaynak icin 'bulgu yok' guvence DEGILDIR"
    } else {
        Ekle-Bulgu "WebKok" "BILGI" "IIS kurulu degil, taranacak web koku yok" "" 1 `
            "IIS olmayan sunucuda beklenen durum"
    }

    # --- 6) Kalicilik izleri (12 Aralik 2026 eki) ---
    # NEDEN: istismar sonrasi saldirgan kalici bir ayak izi birakiyor. Yama bunu
    # KALDIRMAZ; sunucu yamalandiktan sonra bile calismaya devam eder.
    # Hepsi SALT OKUNUR: hicbir gorev/anahtar/dosya degistirilmez veya silinmez.
    Write-Host "[6/6] Kalicilik izleri..." -ForegroundColor Yellow

    # Saldirganin dosya biraktigi bilinen yerler. Bir kalicilik kaydi buraya
    # isaret ediyorsa, adi ne olursa olsun supheli sayilir.
    # 12 Aralik 2026 saha kosusu dersi: ilk hali cok genisti.
    #  - ciplak "Startup" kelimesi "Startupscan.dll" icinde eslesti.
    #  - ciplak "ProgramData" Microsoft Defender'in kendi ikilisinde eslesti.
    # Her sunucuda 5 sahte bulgu uretti, hicbiri gercek degildi. Artik yol
    # ayiraclari zorunlu ve Microsoft'un KENDI klasorleri disarida.
    $supheliYol = '\\Temp\\|\\Tmp\\|\\AppData\\|\\Start Menu\\Programs\\Startup\\|\\inetpub\\|\\PerfLogs\\|\\Users\\Public\\'
    # ProgramData supheli sayilir, ANCAK Microsoft'un kendi alt klasoru degilse.
    # Bu GENIS kalip 6b (Run degerleri) ve 6e (Defender dislamalari) icin
    # aynen kalir: dislama cogu zaman bir KLASORDUR, uzantisi yoktur.
    $supheliProgramData = '\\ProgramData\\(?!Microsoft\\)'
    # 15 Aralik 2026 saha kosusu dersi: Firefox guncelleme gorevi, ARGUMAN
    # olarak ProgramData altinda bir LOG dosyasi yolu tasiyor ve bayraklandi.
    # Bu yuzden YALNIZ zamanlanmis gorevlerde (6a) eylem ikiye ayrilir:
    #  - Calistirilan program (Execute) ProgramData altindaysa -> supheli
    #  - Program bir betik/yukleyici araci (rundll32, regsvr32, mshta,
    #    wscript, cscript, msiexec, powershell, cmd...) ve argumanda
    #    ProgramData geciyorsa -> supheli (uzanti aranmaz)
    #  - Baska bir programin argumaninda ProgramData yolu CALISTIRILABILIR
    #    uzantiyla bitiyorsa -> supheli
    # Yani yalnizca "siradan bir programa log/ayar yolu verilmesi" artik
    # bulgu degildir.
    $calistirilabilirUzanti = 'exe|dll|ps1|psm1|vbs|vbe|js|jse|bat|cmd|hta|wsf|wsh|scr|com|cpl|ocx|pif|msi|msp|lnk|sys'
    $supheliProgramDataDosya = '"[^"]*\\ProgramData\\(?!Microsoft\\)[^"]*\.(' + $calistirilabilirUzanti + ')"|' +
                               '\\ProgramData\\(?!Microsoft\\)[^"\s;,]*\.(' + $calistirilabilirUzanti + ')(?=$|[\s,;])'
    $betikAraci = '(^|\\)(rundll32|regsvr32|mshta|wscript|cscript|msiexec|powershell|pwsh|cmd|forfiles|conhost|certutil|bitsadmin|installutil|regasm|regsvcs|msbuild|odbcconf|wmic|explorer|schtasks|hh|cmstp|mavinject)(\.exe)?"?$'

    # 6a) Zamanlanmis gorevler
    try {
        $gorevler = @(Get-ScheduledTask -ErrorAction Stop)
        $supheliGorev = 0
        foreach ($g in $gorevler) {
            $eylem = ($g.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)" }) -join " ; "
            # Ad kalibi: rehberlerde gecen bicimler (mesru guncelleyicileri taklit eder).
            $adSupheli  = $g.TaskName -match '^(MicrosoftEdgeUpdateTask[0-9a-f]{4}|WinComponent|WinUpdate|WinWatchdog|[0-9a-f]{8}_svc)'
            $pdSupheli = $false
            foreach ($ey in @($g.Actions)) {
                # %ProgramData% gibi ortam degiskenleri gorev XML'inde yaygin: once acilir
                $prog = [Environment]::ExpandEnvironmentVariables([string]$ey.Execute).Trim()
                $arg  = [Environment]::ExpandEnvironmentVariables([string]$ey.Arguments)
                if ($prog -match $supheliProgramData) { $pdSupheli = $true }
                elseif ($prog -match $betikAraci -and $arg -match $supheliProgramData) { $pdSupheli = $true }
                elseif ($arg -match $supheliProgramDataDosya) { $pdSupheli = $true }
            }
            $yolSupheli = ($eylem -match $supheliYol) -or $pdSupheli
            # Windows'un KENDI gorevleri \Microsoft\ altinda yasar. Saldirganin
            # schtasks ile kurdugu gorev ise KOKTE (\) durur. Isletim sisteminin
            # kendi gorevi yalnizca ADI supheli kaliba uyuyorsa bildirilir.
            $osGorevi = $g.TaskPath -like '\Microsoft\*'
            if ($adSupheli -or ($yolSupheli -and -not $osGorevi)) {
                $supheliGorev++
                $sev = if ($adSupheli) { "YUKSEK" } else { "ORTA" }
                Ekle-Bulgu "Kalicilik" $sev "supheli zamanlanmis gorev" $g.TaskPath 1 "$($g.TaskName) -> $eylem" 500
            }
        }
        Ekle-Bulgu "Kalicilik" "BILGI" "zamanlanmis gorev tarandi" "" $gorevler.Count "$supheliGorev tanesi supheli bulundu"
    } catch {
        Ekle-Bulgu "Kalicilik" "UYARI" "zamanlanmis gorevler okunamadi (kapsam boslugu)" "" 1 $_.Exception.Message
    }

    # 6b) Otomatik baslatma kayit defteri degerleri
    $runYollar = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce",
        "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Run",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
    )
    foreach ($ry in $runYollar) {
        if (-not (Test-Path $ry)) { continue }
        try {
            $anahtar = Get-ItemProperty -Path $ry -ErrorAction Stop
            foreach ($ad in @($anahtar.PSObject.Properties | Where-Object { $_.Name -notlike "PS*" })) {
                $deger = [Environment]::ExpandEnvironmentVariables([string]$ad.Value)
                if ($deger -match $supheliYol -or $deger -match $supheliProgramData) {
                    Ekle-Bulgu "Kalicilik" "ORTA" "supheli otomatik baslatma degeri" $ry 1 "$($ad.Name) = $($ad.Value)" 500
                }
            }
        } catch {
            Ekle-Bulgu "Kalicilik" "UYARI" "otomatik baslatma anahtari okunamadi" $ry 1 $_.Exception.Message
        }
    }

    # 6c) Baslangic klasorleri
    foreach ($bk in @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs\StartUp",
                      "$env:AppData\Microsoft\Windows\Start Menu\Programs\Startup")) {
        if (-not (Test-Path -LiteralPath $bk)) { continue }
        $bd = @(Get-ChildItem -LiteralPath $bk -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -match '^\.(cmd|bat|ps1|vbs|js|exe|lnk)$' })
        foreach ($f in $bd) {
            Ekle-Bulgu "Kalicilik" "ORTA" "baslangic klasorunde calistirilabilir dosya" $f.FullName 1 "$($f.LastWriteTime)"
        }
    }

    # 6d) ProgramData kokundeki calistirilabilir dosyalar (recurse YOK: hizli kalmali)
    try {
        $pd = @(Get-ChildItem -LiteralPath $env:ProgramData -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -match '^\.(exe|dll|cmd|bat|ps1)$' })
        foreach ($f in $pd) {
            # Rehberlerde adi gecen ikililer.
            $sev = if ($f.Name -match '^(winsvc|netsvc|srv)\.exe$') { "YUKSEK" } else { "ORTA" }
            Ekle-Bulgu "Kalicilik" $sev "ProgramData kokunde calistirilabilir dosya" $f.FullName 1 "$($f.LastWriteTime)"
        }
    } catch { }

    # 6e) Defender dislamalari: saldirgan kendi klasorunu taramadan muaf tutuyor.
    try {
        $mp = Get-MpPreference -ErrorAction Stop
        $dislama = @($mp.ExclusionPath) + @($mp.ExclusionProcess) | Where-Object { $_ }
        foreach ($d in $dislama) {
            if ([string]$d -match $supheliYol -or [string]$d -match $supheliProgramData) {
                Ekle-Bulgu "Kalicilik" "YUKSEK" "supheli Defender dislamasi" "" 1 "$d" 500
            }
        }
        Ekle-Bulgu "Kalicilik" "BILGI" "Defender dislamasi sayisi" "" $dislama.Count ""
    } catch {
        Ekle-Bulgu "Kalicilik" "BILGI" "Defender ayarlari okunamadi" "" 1 "Defender kapali veya baska bir urun kullaniliyor olabilir"
    }

    # --- Kapsam kayitlari: DC tarafindaki hukum bunlari da sayar ---
    if ($iisTespitHatasi) {
        Ekle-Bulgu "Kapsam" "UYARI" "IIS kurulu mu TESPIT EDILEMEDI, kurulu varsayildi" "" 1 $iisTespitHatasi
    }
    if ($iisKurulu) { Ekle-Bulgu "Kapsam" "BILGI" "IIS kurulu" "" 1 $iisKanit }
    else { Ekle-Bulgu "Kapsam" "BILGI" "IIS kurulu DEGIL: bu sunucu NemesIIS zafiyetinin hedefi degil" "" 1 "W3SVC servisi ve inetsrv\w3wp.exe yok" }

    # --- OZET HEDEFTE BASILMAZ ---------------------------------------------
    # Hukum ve ekran ozeti YALNIZ DC tarafinda (Get-SunucuHukum) uretilir.
    # NEDEN: eskiden ayni ozet burada da vardi. UZAK modda ciktisi cope
    # gidiyordu; LOKAL modda ekrana IKI KEZ basiliyordu ve iki kopya elle
    # senkron tutulmak zorundaydi. Tek kaynak: asagidaki Get-SunucuHukum.

    

} catch {
    $govdeHatasi = ($_.Exception.Message -replace "[\r\n]+", " ")
}

# --- Sonuc JSON olarak yazilir (atomik: once .tmp, sonra ad degistirme) ---
# DC tarafi bu dosyayi okuyup kendi raporuna birlestirir. Yazilamazsa DC "cikti
# uretmedi" der; bu da fail-closed davranistir (bulgu yok denmez).
try {
    if ($govdeHatasi) {
        [void]$bulgular.Add([PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
            Sunucu = $env:COMPUTERNAME; Kaynak = "Kapsam"; Seviye = "UYARI"
            Tur = "arama YARIDA KESILDI (beklenmedik hata)"; Dosya = ""; Adet = 1; Ornek = $govdeHatasi })
    }
    $yazilacak = @($bulgular)
    if ($yazilacak.Count -gt $enFazlaBulguSayisi) {
        $kirpilan = $yazilacak.Count - $enFazlaBulguSayisi
        $yazilacak = @($yazilacak | Select-Object -First $enFazlaBulguSayisi)
        $yazilacak += [PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss"); Sunucu = $env:COMPUTERNAME
            Kaynak = "Kapsam"; Seviye = "UYARI"; Tur = "bulgu listesi kirpildi (kapsam boslugu)"
            Dosya = ""; Adet = $kirpilan; Ornek = "Bu sunucuda $enFazlaBulguSayisi bulgudan fazlasi var; kalani raporda YOK" }
    }
    # Tek elemanli dizi JSON'da nesneye duser; DC tarafi her halde dizi bekler diye sarmalanir.
    ConvertTo-Json -InputObject @($yazilacak) -Depth 4 | Out-File "$cikisDosyasi.tmp" -Encoding UTF8 -Force
    Move-Item "$cikisDosyasi.tmp" $cikisDosyasi -Force
} catch {
    Write-Host "[!] Sonuc yazilamadi: $($_.Exception.Message)" -ForegroundColor Red
}
'@

# Hedef koddaki yer tutucu bu kosunun tekil ekiyle degistirilir
$izAramaKodu = $izAramaKodu.Replace("###EK###", $kosuEki)

# =====================================================================
# HUKUM: tek kaynak. Ilerleme satiri, ekran ozeti ve CSV HUKUM satiri
# hepsi bunu kullanir. NEDEN: eskiden ayni mantik uc yerde elle
# kopyalaniyordu (gomulu govde, DC ozeti, UZAK ilerleme satiri); biri
# duzeltilip digeri unutuldu ve tek DUSUK gurultu kirmizi "INCELEYIN"
# olarak gorunmeye devam etti.
# =====================================================================
function Get-SunucuHukum {
    param([string]$Ad, $Kayitlar)
    $k = @($Kayitlar | Where-Object { $null -ne $_ -and $_.Kaynak -ne "HUKUM" })
    # --- Iz sayilari: yalniz gercek kalip eslesmeleri ---
    $y = @($k | Where-Object { $_.Seviye -eq "YUKSEK" }).Count
    $o = @($k | Where-Object { $_.Seviye -eq "ORTA"   }).Count
    $d = @($k | Where-Object { $_.Seviye -eq "DUSUK"  }).Count
    $c = $y + $o + $d
    # --- Kapsam boslugu: UYARI SATIRI degil KAYNAK sayilir ---
    # Tek sebepten (orn. site yollari okunamadi) uc satir cikabiliyor.
    $u = @($k | Where-Object { $_.Seviye -eq "UYARI" } | Select-Object -ExpandProperty Kaynak -Unique).Count
    # --- KAPSAM DISI: IIS kurulu olmayan sunucu bu zafiyetin hedefi degil ---
    $iisYok = @($k | Where-Object { $_.Kaynak -eq "Kapsam" -and $_.Tur -like "IIS kurulu DEGIL*" }).Count -gt 0
    # --- EN AGIR seviye: hukum en agir bulguya gore verilir ---
    if     ($y -gt 0) { $enAgir = "YUKSEK" }
    elseif ($o -gt 0) { $enAgir = "ORTA"   }
    elseif ($d -gt 0) { $enAgir = "DUSUK"  }
    else              { $enAgir = ""       }
    $enAgirBulgu = if ($enAgir) { @($k | Where-Object { $_.Seviye -eq $enAgir })[0] } else { $null }
    # --- SEVIYE sutunu TEK BASINA dogru olmali (Excel'de suzulur) ---
    # Parcalar "+" ile birlesir. Kurallar:
    #  - KAPSAM DISI hicbir bulguyu ya da kapsam boslugunu GIZLEMEZ
    #    (kalicilik kontrolleri IIS'e bagli degildir).
    #  - Okunamayan kaynak varsa her durumda "EKSIK" yazilir; "*EKSIK*"
    #    suzgeci kapsami eksik TUM sunuculari tek seferde yakalar.
    #  - Izi olmayan ama kapsami eksik IIS sunucusu: BILINMIYOR+EKSIK.
    $parca = @()
    if ($iisYok) { $parca += "KAPSAM DISI" }
    if ($enAgir) { $parca += $enAgir }
    elseif ($u -gt 0 -and -not $iisYok) { $parca += "BILINMIYOR" }
    if ($u -gt 0) { $parca += "EKSIK" }
    if ($parca.Count -eq 0) { $parca += "TEMIZ" }
    $sev = $parca -join "+"
    # --- Agirlik: ekran ve CSV siralamasi icin (kucuk = once) ---
    # Seviye metninin alfabetik sirasi agirlik sirasi DEGILDIR.
    if     ($enAgir -eq "YUKSEK") { $agirlik = 1 }
    elseif ($enAgir -eq "ORTA")   { $agirlik = 2 }
    elseif ($u -gt 0)             { $agirlik = 3 }
    elseif ($enAgir -eq "DUSUK")  { $agirlik = 4 }
    elseif ($iisYok)              { $agirlik = 5 }
    else                          { $agirlik = 6 }
    [PSCustomObject]@{ Ad = $Ad; Iz = $c; Uyari = $u; EnAgir = $enAgir
        Yuksek = $y; Orta = $o; Dusuk = $d; Sev = $sev; IisYok = $iisYok; Agirlik = $agirlik
        EnAgirTur = $(if ($enAgirBulgu) { "$($enAgirBulgu.Tur) ($($enAgirBulgu.Kaynak))" } else { "" }) }
}

# --- Ekran rengi: Sev metninden; ilerleme satiri ve ozet ayni rengi kullanir ---
function Get-HukumRengi([string]$Sev) {
    if     ($Sev -like "*YUKSEK*") { "Red" }
    elseif ($Sev -like "*ORTA*" -or $Sev -like "*EKSIK*") { "Yellow" }
    elseif ($Sev -eq "TEMIZ") { "Green" }
    else { "DarkYellow" }
}

# --- Ekran kuyrugu: Sev'in yanindaki kisa aciklama ---
function Get-HukumKuyrugu($h) {
    if ($h.Iz -gt 0) {
        $t = "$($h.Iz) iz (Y$($h.Yuksek)/O$($h.Orta)/D$($h.Dusuk))"
        if ($h.Uyari -gt 0) { $t += ", +$($h.Uyari) kaynak okunamadi" }
        if ($h.IisYok)      { $t += " -- IIS YOK" }
        return $t
    }
    if ($h.Uyari -gt 0) { return "$($h.Uyari) kaynak okunamadi -- 'temiz' DENEMEZ" }
    if ($h.IisYok)      { return "IIS kurulu degil, bu zafiyetin hedefi degil" }
    return "bakilan her yer temiz"
}

# --- Uzak modda tek sunucuyu tarayan is (paralel calisir, sonuc listesi dondurur) ---
$izIsi = {
    param([string]$srv, [string]$izKodu, [string]$portFn, [string]$smbFn, [string]$hataFn,
          [int]$portZamanAsimiMs, [int]$beklemeSn, [string]$kosuEki)

    Set-Item -Path function:Test-Port445 -Value ([scriptblock]::Create($portFn))
    Set-Item -Path function:Invoke-ViaSMBService -Value ([scriptblock]::Create($smbFn))
    Set-Item -Path function:Get-ServisBaslatmaHatasi -Value ([scriptblock]::Create($hataFn))

    # Olcum YAPILAMADIGINDA donen bulgu: "bulgu yok" ile KARISTIRILMAMALI, bu yuzden
    # UYARI seviyesinde ve sebebi yazili olarak doner (fail-closed).
    function Kapsam-Bulgusu([string]$neden, [string]$ornek) {
        [PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss"); Sunucu = $srv
            Kaynak = "Kapsam"; Seviye = "UYARI"; Tur = $neden; Dosya = ""; Adet = 1; Ornek = $ornek }
    }

    $svcAdi = "DotNet_IzSvc$kosuEki"
    $uzakPs1Yerel = "C:\Windows\Temp\DotNet_Iz_Arama$kosuEki.ps1"
    $uzakPs1 = "\\$srv\C$\Windows\Temp\DotNet_Iz_Arama$kosuEki.ps1"
    $uzakJson = "\\$srv\C$\Windows\Temp\DotNet_Iz_Sonuc$kosuEki.json"

    $portSebep = ""
    if (-not (Test-Port445 -Hedef $srv -ZamanAsimiMs $portZamanAsimiMs -Sebep ([ref]$portSebep))) {
        return @(Kapsam-Bulgusu "445 portu yanit vermedi, tarama YAPILMADI" "Neden: $portSebep")
    }
    try {
        Set-Content -Path $uzakPs1 -Value $izKodu -Encoding UTF8 -Force -ErrorAction Stop
    } catch {
        # Yarim yazilmis dosya hedefte KALMASIN
        Remove-Item $uzakPs1 -Force -ErrorAction SilentlyContinue
        return @(Kapsam-Bulgusu "hedefe arama kodu yazilamadi, tarama YAPILMADI" $_.Exception.Message)
    }

    $surec = $null
    $sonuc = $null
    # TUM yol try/finally icinde: beklenmedik bir hata olursa hedefte servis kaydi ve
    # dosya artigi KALMAZ, ayrica sebep rapora yazilir.
    try {
        $surec = Invoke-ViaSMBService -Target $srv -RemotePs1Path $uzakPs1Yerel -SvcName $svcAdi
        if (-not $surec) {
            return @(Kapsam-Bulgusu "gecici servis olusturulamadi, tarama YAPILMADI" "sc.exe create basarisiz")
        }

        # Sonuc bekleme. Servis BASLATMA hatasi (yetki, GPO) her turda kontrol edilir:
        # aksi halde erisim engellenen bir sunucuda bos bos $beklemeSn kadar beklenirdi.
        $bitis = (Get-Date).AddSeconds($beklemeSn)
        $baslatmaHatasi = ""
        while ((Get-Date) -lt $bitis -and -not (Test-Path $uzakJson)) {
            $baslatmaHatasi = "$(Get-ServisBaslatmaHatasi $surec)".Trim()
            if ($baslatmaHatasi) { break }
            Start-Sleep -Seconds 5
        }

        if (Test-Path $uzakJson) {
            try {
                $ham = Get-Content -Path $uzakJson -Raw -ErrorAction Stop
                # DIKKAT: PowerShell 5.1'de ConvertFrom-Json bir JSON DIZISINI boru hattina TEK
                # nesne olarak yazar (numaralandirmaz). "@($ham | ConvertFrom-Json)" bu yuzden duz
                # dizi degil, IC ICE dizi uretir: bir sunucunun tum bulgulari "1 bulgu" sayilir,
                # seviye suzgecleri ayni nesneyi hem UYARI hem BILGI sayar ve Select-Object uye
                # numaralandirmasi yapmadigi icin CSV BASLIK + BOS SATIR olarak yazilir.
                # Cozum: once DEGISKENE al (atama nesneyi oldugu gibi saklar), sonra @() ile duzlestir.
                $cozulen = ConvertFrom-Json -InputObject $ham
                $sonuc = @($cozulen)
            } catch {
                $sonuc = @(Kapsam-Bulgusu "sonuc dosyasi okunamadi/bozuk" $_.Exception.Message)
            }
        } elseif ($baslatmaHatasi) {
            $sonuc = @(Kapsam-Bulgusu "gecici servis baslatilamadi, tarama YAPILMADI" $baslatmaHatasi)
        } else {
            $sonuc = @(Kapsam-Bulgusu "sonuc $beklemeSn sn icinde gelmedi, tarama TAMAMLANMADI" "Hedefte arama hala suruyor olabilir")
        }
    } catch {
        $sonuc = @(Kapsam-Bulgusu "arama isinde beklenmedik hata" ($_.Exception.Message -replace "[\r\n]+", " "))
    } finally {
        # Servis kaydini sil ve SONUCU DOGRULA: hizli biten bir sunucuda servis hala
        # START_PENDING olabilir, o halde delete "marked for deletion" (1072) doner ve
        # kayit reboota kadar kalir. Bir kez daha denenir.
        sc.exe "\\$srv" delete $svcAdi 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Start-Sleep -Seconds 3
            sc.exe "\\$srv" delete $svcAdi 2>$null | Out-Null
            if ($LASTEXITCODE -ne 0 -and $null -ne $sonuc) {
                # TEMIZLIK hatasi KAPSAM boslugu DEGILDIR: tarama eksiksiz bitmis
                # olabilir. UYARI yazilsa sunucu sahte BILINMIYOR/+EKSIK olurdu (S-1).
                $sonuc = @($sonuc) + @([PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss"); Sunucu = $srv
                    Kaynak = "Temizlik"; Seviye = "BILGI"; Tur = "gecici servis kaydi silinemedi, elle kontrol edin"
                    Dosya = ""; Adet = 1; Ornek = "sc delete cikis kodu: $LASTEXITCODE (servis: $svcAdi)" })
            }
        }
        Remove-Item $uzakPs1, $uzakJson -Force -ErrorAction SilentlyContinue
    }

    # Sunucu alani HER SATIRDA liste girdisine esitlenir. NEDEN: hedefteki kod
    # $env:COMPUTERNAME yazar, DC'nin urettigi kapsam satirlari ise liste girdisini
    # ($srv) tasir. Karisirsa ayni makine raporda IKI ad altinda gorunur ve tarama
    # raporuyla eslestirilemez. Add-Member -Force: ozellik yoksa da eklenir.
    foreach ($b in @($sonuc)) {
        if ($null -ne $b) { $b | Add-Member -NotePropertyName Sunucu -NotePropertyValue $srv -Force }
    }
    return @($sonuc)
}

# =====================================================================
# AKIS
# =====================================================================
$bulgular = New-Object System.Collections.ArrayList

if ($lokalMod) {
    # --- LOKAL: kod ayri bir surecte calistirilir, ciktisi EKRANDA gorunur ---
    # NEDEN ayri surec: hedef kodu "exit" kullanir; ayni oturumda calistirilsa
    # bu scripti de kapatirdi.
    Write-Host "[*] LOKAL mod: $env:COMPUTERNAME taraniyor..." -ForegroundColor Cyan
    Write-Host ""
    $yerelPs1 = "C:\Windows\Temp\DotNet_Iz_Arama$kosuEki.ps1"
    $yerelJson = "C:\Windows\Temp\DotNet_Iz_Sonuc$kosuEki.json"

    # FAIL-CLOSED: olcum yapilamadiginda bu satir rapora girer. Onceki surumde yalniz
    # ekrana kirmizi bir satir yazilip $bulgular BOS kaliyordu; ozet "Hicbir bulgu yok"
    # diye YESIL yaziyor ve 0 baytlik bir CSV uretiliyordu. Yanlis guvence.
    function Ekle-KapsamHatasi([string]$neden, [string]$ornek) {
        [void]$bulgular.Add([PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
            Sunucu = $env:COMPUTERNAME; Kaynak = "Kapsam"; Seviye = "UYARI"; Tur = $neden
            Dosya = ""; Adet = 1; Ornek = $ornek })
    }

    $yazildi = $false
    try {
        Set-Content -Path $yerelPs1 -Value $izAramaKodu -Encoding UTF8 -Force -ErrorAction Stop
        $yazildi = $true
    } catch {
        Write-Host "[!] HATA: Arama kodu yazilamadi: $($_.Exception.Message)" -ForegroundColor Red
        Ekle-KapsamHatasi "arama kodu yazilamadi, olcum YAPILMADI" $_.Exception.Message
    }

    if ($yazildi) {
        # Cikti YONLENDIRILMEZ: ilerleme satirlari ekranda gorunsun
        $global:LASTEXITCODE = 0
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $yerelPs1
        $cocukKod = $LASTEXITCODE
        if (Test-Path $yerelJson) {
            try {
                $ham = Get-Content -Path $yerelJson -Raw -ErrorAction Stop
                # Yukaridaki ayni PS 5.1 tuzagi; once degiskene alinir, sonra duzlestirilir.
                $cozulen = ConvertFrom-Json -InputObject $ham
                foreach ($b in @($cozulen)) { if ($null -ne $b) { [void]$bulgular.Add($b) } }
            } catch {
                Write-Host "[!] Sonuc dosyasi okunamadi: $($_.Exception.Message)" -ForegroundColor Red
                Ekle-KapsamHatasi "sonuc dosyasi okunamadi/bozuk, olcum YOK" $_.Exception.Message
            }
        } else {
            # Cocuk surec hic cikti uretmedi: AV/AppLocker engeli, sozdizimi hatasi,
            # erisim reddi... Sebep bilinmiyor ama "bulgu yok" DENMEZ.
            Write-Host "[!] Arama cikti uretmedi (sonuc dosyasi yok)." -ForegroundColor Red
            Ekle-KapsamHatasi "arama calistirilamadi, olcum YAPILMADI" "powershell cikis kodu: $cocukKod (AV/AppLocker engeli veya erisim reddi olabilir)"
        }
    }
    Remove-Item $yerelPs1, $yerelJson -Force -ErrorAction SilentlyContinue

} else {
    # --- UZAK: liste okunur, havuzda paralel taranir ---
    $sunucular = @(Get-SunucuListesi -Klasor $anaKlasor)
    if ($sunucular.Count -eq 0) { return }

    $toplam = $sunucular.Count
    Write-Host "[*] Iz arama basliyor: $toplam sunucu, ayni anda en fazla $esZamanliTarama" -ForegroundColor Cyan
    Write-Host "    Sunucu basina ust sinir $([int]($izBeklemeSn/60)) dk (hedefte log tarama butcesi 20 dk)." -ForegroundColor DarkGray
    Write-Host "    Bu islem UZUN surebilir; her sunucu bitince satir yazilir." -ForegroundColor DarkGray
    Write-Host ""

    $havuz = [RunspaceFactory]::CreateRunspacePool(1, $esZamanliTarama + 5)
    $havuz.Open()
    $portFn = ${function:Test-Port445}.ToString()
    $smbFn = ${function:Invoke-ViaSMBService}.ToString()
    $hataFn = ${function:Get-ServisBaslatmaHatasi}.ToString()

    $kuyruk = New-Object System.Collections.Queue
    for ($i = 0; $i -lt $toplam; $i++) { $kuyruk.Enqueue($i) }
    $calisanlar = New-Object System.Collections.ArrayList
    $takilanSunucular = New-Object System.Collections.ArrayList
    $sayac = 0
    $baslangic = Get-Date

    try {
        while ($kuyruk.Count -gt 0 -or $calisanlar.Count -gt 0) {
            while ($calisanlar.Count -lt $esZamanliTarama -and $kuyruk.Count -gt 0) {
                $no = $kuyruk.Dequeue()
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $havuz
                [void]$ps.AddScript($izIsi, $true).AddArgument($sunucular[$no]).AddArgument($izAramaKodu).
                    AddArgument($portFn).AddArgument($smbFn).AddArgument($hataFn).
                    AddArgument($portZamanAsimiMs).AddArgument($izBeklemeSn).AddArgument($kosuEki)
                [void]$calisanlar.Add([PSCustomObject]@{ Sunucu = $sunucular[$no]; PS = $ps
                    Handle = $ps.BeginInvoke(); Baslangic = Get-Date })
            }
            foreach ($is in @($calisanlar)) {
                # DIS SURE SINIRI. Isin ICINDEKI sayac yalniz JSON beklemesini kapsar;
                # donmus bir hedefte SMB cagrilari ($uzakPs1 yazimi, Test-Path, sc.exe)
                # cok daha uzun bloklayabilir ve $calisanlar hic bosalmaz: dongu sonsuza
                # kadar doner, CSV hic yazilmaz. Bu yuzden is TERK EDILIR.
                if (-not $is.Handle.IsCompleted -and
                    ((Get-Date) - $is.Baslangic).TotalSeconds -gt ($izBeklemeSn + 180)) {
                    [void]$is.PS.BeginStop($null, $null)   # Dispose EDILMEZ: calisan pipeline'i beklerdi
                    [void]$takilanSunucular.Add($is.Sunucu)
                    $takildi = [PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
                        Sunucu = $is.Sunucu; Kaynak = "Kapsam"; Seviye = "UYARI"
                        Tur = "arama isi takildi, TERK EDILDI"; Dosya = ""; Adet = 1
                        Ornek = "Hedefe SMB erisimi donmus olabilir; artiklar tarama sonunda temizlenecek" }
                    [void]$bulgular.Add($takildi)
                    $sayac++
                    # Ilerleme satiri burada da TEK hukum fonksiyonundan gelir: ozetle ayni
                    # Sev ve renk (BILINMIYOR+EKSIK, sari). Sebep kuyrukta ayrica yazilir.
                    $h = Get-SunucuHukum $is.Sunucu @($takildi)
                    Write-Host ("[{0}/{1}] {2,-24} -> {3,-25} TAKILDI, terk edildi" -f $sayac, $toplam, $is.Sunucu, $h.Sev) -ForegroundColor (Get-HukumRengi $h.Sev)
                    [void]$calisanlar.Remove($is)
                    continue
                }
                if (-not $is.Handle.IsCompleted) { continue }
                $cikti = $null
                try { $cikti = @($is.PS.EndInvoke($is.Handle)) } catch { }
                # IC ICE DIZI KORUMASI: is, bir sunucunun tum bulgularini tek eleman (dizi) olarak
                # dondurebilir. Duzlestirilmezse o sunucu "1 bulgu" sayilir, ozet ve CSV bozulur.
                # Bos dizi de burada cozulur; yoksa bos sonuc Count=1 gorunur ve asagidaki
                # fail-closed kontrolu ("sonuc dondurmedi") hic calismaz.
                $duzCikti = New-Object System.Collections.ArrayList
                foreach ($ogr in @($cikti)) {
                    if ($null -eq $ogr) { continue }
                    if ($ogr -is [string] -or $ogr -isnot [System.Collections.IEnumerable]) { [void]$duzCikti.Add($ogr) }
                    else { foreach ($ic in $ogr) { if ($null -ne $ic) { [void]$duzCikti.Add($ic) } } }
                }
                $cikti = @($duzCikti)
                if (-not $cikti -or $cikti.Count -eq 0) {
                    # Is hic sonuc dondurmedi: fail-closed, kapsam boslugu yazilir
                    $cikti = @([PSCustomObject]@{ Zaman = (Get-Date -Format "yyyy-MM-dd HH:mm:ss"); Sunucu = $is.Sunucu
                        Kaynak = "Kapsam"; Seviye = "UYARI"; Tur = "arama isi sonuc dondurmedi"; Dosya = ""; Adet = 1; Ornek = "" })
                }
                foreach ($b in $cikti) { if ($null -ne $b) { [void]$bulgular.Add($b) } }
                $sayac++
                # HUKUM YAZILIR, SAYAC DEGIL ve ozetle AYNI fonksiyondan gelir.
                # Eskiden bu satir ayri mantikta kalmisti: tek DUSUK gurultu
                # kirmizi "INCELEYIN" goruyordu (2. tur denetim, Y-1).
                $h = Get-SunucuHukum $is.Sunucu $cikti
                Write-Host ("[{0}/{1}] {2,-24} -> {3,-25} {4}" -f $sayac, $toplam, $is.Sunucu, $h.Sev, (Get-HukumKuyrugu $h)) -ForegroundColor (Get-HukumRengi $h.Sev)
                $is.PS.Dispose()
                [void]$calisanlar.Remove($is)
                # ARA KAYIT: CSV yalniz dongu sonunda yazilsa Ctrl+C TUM filonun
                # bulgularini silerdi. Her 10 sunucuda kismi dosyaya yazilir.
                if (($sayac % 10) -eq 0 -and $bulgular.Count -gt 0) {
                    try {
                        $bulgular | Select-Object Zaman, Sunucu, Kaynak, Seviye, Tur, Dosya, Adet, Ornek |
                            Export-Csv -Path "$raporYolu.kismi" -NoTypeInformation -Encoding UTF8 -Force -ErrorAction Stop
                    } catch { }   # bilerek bos: ara kayit yazilamazsa tarama durmaz, nihai yazim sesli
                }
            }
            Write-Progress -Activity "NemesIIS iz arama" -Status "$sayac/$toplam tamamlandi - calisan: $(($calisanlar | ForEach-Object { $_.Sunucu }) -join ', ')" -PercentComplete ([int](100 * $sayac / [math]::Max($toplam,1)))
            Start-Sleep -Milliseconds 500
        }
    } finally {
        Write-Progress -Activity "NemesIIS iz arama" -Completed
        if ($calisanlar.Count -gt 0) { [void]$havuz.BeginClose($null, $null) } else { $havuz.Close(); $havuz.Dispose() }
    }
    # Terk edilen sunuculardaki artiklari temizle: her biri 30-45 sn surebilir, bu
    # yuzden dongu BITTIKTEN sonra yapilir (DotNet_1_Tarama.ps1 ile ayni kalip).
    if ($takilanSunucular.Count -gt 0) {
        Write-Host ""
        Write-Host "[*] Takilan $($takilanSunucular.Count) sunucuda artik temizligi yapiliyor (uzun surebilir)..." -ForegroundColor Yellow
        foreach ($takilan in $takilanSunucular) {
            sc.exe "\\$takilan" delete "DotNet_IzSvc$kosuEki" 2>$null | Out-Null
            Remove-Item "\\$takilan\C$\Windows\Temp\DotNet_Iz_Arama$kosuEki.ps1" -Force -ErrorAction SilentlyContinue
            Remove-Item "\\$takilan\C$\Windows\Temp\DotNet_Iz_Sonuc$kosuEki.json" -Force -ErrorAction SilentlyContinue
            # Onceki surumlerden kalmis YETIM artiklar NemesIIS_* adiyla durabilir.
            # Bunlari $kosuEki ile aramak ISE YARAMAZ: ek her kosuda yeniden uretilir,
            # eski kosunun eki baskadir. Bu yuzden JOKER ile aranir (2_Yamalama'daki
            # eski rapor taramasiyla ayni yaklasim). Silinenler yalnizca bu aracin
            # kendi onekiyle baslayan gecici dosya ve servislerdir.
            try {
                $eskiDosyalar = @(Get-ChildItem -LiteralPath "\\$takilan\C$\Windows\Temp" `
                    -Filter "NemesIIS_Iz_*" -File -ErrorAction SilentlyContinue)
                foreach ($ed in $eskiDosyalar) {
                    Remove-Item -LiteralPath $ed.FullName -Force -ErrorAction SilentlyContinue
                }
                if ($eskiDosyalar.Count -gt 0) {
                    Write-Host "    [$takilan] onceki surumden kalan $($eskiDosyalar.Count) gecici dosya silindi" -ForegroundColor DarkGray
                }
            } catch { }
            # Yetim servisler: sc.exe query ciktisindan onekle baslayanlar bulunur.
            try {
                $svcCikti = & sc.exe "\\$takilan" query type= service state= all 2>$null
                $eskiSvc = @($svcCikti | Where-Object { $_ -match '^\s*SERVICE_NAME:\s*(NemesIIS_IzSvc\S*)' } |
                             ForEach-Object { $Matches[1] })
                foreach ($es in $eskiSvc) {
                    sc.exe "\\$takilan" delete $es 2>$null | Out-Null
                    Write-Host "    [$takilan] onceki surumden kalan servis silindi: $es" -ForegroundColor DarkGray
                }
            } catch { }
        }
        Write-Host "[i] Temizlik bitti. Not: hedefteki arama sureci hala calisiyor olabilir." -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host ("[i] Toplam sure: {0} dk" -f [int]((Get-Date) - $baslangic).TotalMinutes) -ForegroundColor Cyan
}

# =====================================================================
# OZET VE RAPOR
# =====================================================================
# --- SONUC: ekranda tek satir, ayrinti RAPORDA -----------------------
# NEDEN KISA: eskiden ekrana 40 satirlik hukum + ayrinti + arac listesi
# yaziliyordu ve okunmaz hale gelmisti. Artik ayni bilgi CSV'nin
# basindaki HUKUM satirlarinda duruyor; ekran yalniz CEVABI verir.
# HUKUM satirlari raporun OZETIDIR, bulgu degildir. SAVUNMA AMACLI SUZGEC:
# bu betik su an hicbir rapor okumaz (Import-Csv yok), yani bu satir bugun
# hicbir kaydi elemez. Ileride bir rapor yeniden islenirse kendi hukum
# satirlari iz sayilmasin diye durur.
$bulgular = @($bulgular | Where-Object { $_.Kaynak -ne "HUKUM" })
# --- Sunucu basina hukum: tek fonksiyon, agirliga gore sirali ---
$hukumlar = @($bulgular | Group-Object Sunucu | ForEach-Object { Get-SunucuHukum $_.Name $_.Group } |
              Sort-Object Agirlik, Ad)

Write-Host ""
Write-Host "=== SONUC ===" -ForegroundColor Cyan
foreach ($x in $hukumlar) {
    Write-Host ("  {0,-20} {1,-25} {2}" -f $x.Ad, $x.Sev, (Get-HukumKuyrugu $x)) -ForegroundColor (Get-HukumRengi $x.Sev)
}
# --- TEMIZLIK EKSIK: hedefte kalan gecici servis ekranda gorunsun ---
# NEDEN: "sc delete" iki kez basarisiz olursa hedefte SYSTEM yetkili gecici
# servis kaydi kalir. Bu kapsam boslugu degildir (hukmu degistirmez), ama
# yalniz CSV'de BILGI olarak durursa operator hic fark etmez.
$temizlikEksik = @($bulgular | Where-Object { $_.Kaynak -eq "Temizlik" })
if ($temizlikEksik.Count -gt 0) {
    Write-Host ""
    Write-Host "  TEMIZLIK EKSIK: $($temizlikEksik.Count) sunucuda gecici servis silinemedi (hukmu etkilemez, elle silin):" -ForegroundColor Yellow
    foreach ($t in $temizlikEksik) { Write-Host ("    {0,-20} {1}" -f $t.Sunucu, $t.Ornek) -ForegroundColor Yellow }
}
Write-Host ""
Write-Host "  Bu arac YETMEZ. Her sunucunun HUKUM satirinda hangi araclarla" -ForegroundColor Yellow
Write-Host "  devam edilecegi yazili. Yama tek basina yetmez: machineKey" -ForegroundColor Yellow
Write-Host "  dondurulmelidir." -ForegroundColor Yellow


# --- TEK birlesik CSV (Sunucu sutunlu) ---
try {
    $gecici = "$raporYolu.tmp"
    # --- CSV'nin BASINA sunucu basina HUKUM satiri konur -------------
    # NEDEN: Seviye sutunu satir satir ne bulundugunu soyler ama "bu
    # sunucuda sorun var mi" sorusunu CEVAPLAMAZ. Operator Excel'de
    # raporu acinca once bunu gormeli. Kaynak="HUKUM" diye suzulur.
    $hukumSatirlari = @()
    $zamanDamgasi = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    $araclar = "YETMEZ - ayrica sunlarla bakin: EDR (Defender for Endpoint), " +
               "Sysmon ID 1 ve 11, Guvenlik gunlugu 4688/4663, Sentinel W3CIISLog, " +
               "Log Parser Studio, WAF kayitlari, Zeek/Suricata, Qualys QID 92535. " +
               "DISA GIDEN (bu arac goremez, guvenlik duvari/proxy/DNS kayitlarinda arayin) " +
               "- 1. asama stager/yuk: 149.104.111.71, 149.104.111.81, 149.104.83.63, " +
               "130.94.109.54, 45.86.68.64, 212.83.162.37, 132.243.175.158, 132.243.175.146, " +
               "2.57.122.129, 154.66.106.155, 130.12.182.25, 104.223.123.137, 198.200.58.21; " +
               "- Cobalt Strike / beacon C2: 38.33.137.165, 38.33.137.163, 38.33.137.145, " +
               "38.33.129.162, 38.33.135.99, 192.163.172.224, 198.211.104.54; " +
               "- fidye yazilimi C2: 193.143.1.163; " +
               "- madenci yuku: 180.71.194.241 (4999/5999/8889), 45.39.198.18, " +
               "87.118.88.159, 64.178.113.197; " +
               "- guvenlik yazilimi kapatici arsivi: 179.43.175.22; " +
               "- toplu is/yapilandirma: 134.255.225.217 (8082); " +
               "- Talos IOC: 91.92.43.233; " +
               "- ek yuk/indirme (15 Ara.): 38.242.137.130 (7000), 59.96.60.100 (6767), " +
               "45.248.9.172 (8518), 182.255.88.100, 162.35.108.23, 144.208.127.163, " +
               "177.231.251.14 (8080), 167.172.148.209, 186.240.199.73, 69.48.229.90, " +
               "132.243.166.7, 130.94.37.220, 194.60.201.40 (1795/4520), 64.120.92.37, " +
               "45.207.225.224 (7443), 149.56.17.168 (8384), 197.255.224.29 (8384); " +
               "- cift rollu yuk sunucusu: " +
               "167.114.187.145 (AYRICA gelen istek kaynagi, noc.org); " +
               "- C2 / ters kabuk / hirsiz: 129.226.91.205 (8081), 193.239.166.54 (81), " +
               "194.36.178.241, 144.31.6.10 (7444), 172.245.80.44, 38.76.210.37 (4434), " +
               "141.95.72.59, 15.235.234.199; " +
               "- fidye yukleyici: 156.246.93.111; " +
               "- madenci: 104.243.43.115, 170.39.193.185 (8000); " +
               "- Sophos telemetri indirme adresleri: 2.59.219.38, 8.221.108.61, " +
               "9.247.136.111, 23.95.190.126, 38.55.133.238, 38.60.235.144, 45.61.129.114, " +
               "45.82.101.9, 46.36.35.71, 64.83.17.253, 64.89.161.7, 64.204.80.111, " +
               "66.154.101.49, 70.34.206.199, 81.22.193.248, 84.32.70.155, 89.39.66.235, " +
               "92.44.163.16, 94.183.156.20, 95.179.136.140, 185.211.100.226, 188.166.25.149, " +
               "198.104.107.142, 208.123.119.125, 217.138.201.140, 103.121.91.75, " +
               "103.142.212.35, 103.163.66.187, 111.93.127.58, 117.238.234.161, " +
               "124.222.21.29, 130.94.92.168, 136.244.112.248, 140.235.39.236, 144.76.60.58, " +
               "146.70.147.23, 149.104.31.205, 149.104.78.225, 149.248.17.88, 151.243.18.14, " +
               "153.126.164.182, 155.117.98.101, 158.247.202.78, 159.65.135.219, " +
               "185.23.253.98, 185.194.53.220, 200.125.32.102, 203.91.76.102, 206.238.180.72, " +
               "210.1.226.5, 221.121.2.177. " +
               "Bunlardan birine CIKAN baglanti varsa bu deneme degil, BASARILI istismar " +
               "demektir. Paylasimli altyapi (Cloudflare, CDN, joker DNS, dosya paylasim " +
               "siteleri) satici uyarisi geregi listeye ALINMADI."
    foreach ($x in $hukumlar) {
        # Seviye Get-SunucuHukum'da bir kez hesaplandi; burada yeniden hesaplanmaz.
        $sev = $x.Sev
        $dagilim = "(YUKSEK $($x.Yuksek) / ORTA $($x.Orta) / DUSUK $($x.Dusuk))"
        if ($x.Iz -gt 0) {
            if ($x.EnAgir -eq "YUKSEK") {
                $tur = "SONUC: $($x.Iz) iz $dagilim - en agiri YUKSEK, bu sunucu ELDEN INCELENMELIDIR"
            } elseif ($x.EnAgir -eq "ORTA") {
                $tur = "SONUC: $($x.Iz) iz $dagilim - en agiri ORTA, dogrulama gerekir; YUKSEK bulgu YOK"
            } else {
                $tur = "SONUC: $($x.Iz) iz $dagilim - hepsi DUSUK, muhtemelen tarayici gurultusu; yine de bakin"
            }
            # IIS YOK: bu zafiyetin hedefi degil. AMA YUKSEK bulgu (bilinen
            # saldirgan IP, supheli Defender dislamasi) kucumsenmez (O-1).
            if ($x.IisYok -and $x.EnAgir -eq "YUKSEK") {
                $tur = "SONUC: IIS KURULU DEGIL ama $($x.Iz) iz $dagilim icinde YUKSEK var - bu sunucu ELDEN INCELENMELIDIR"
            } elseif ($x.IisYok) {
                $tur = "SONUC: IIS KURULU DEGIL, bu sunucu NemesIIS/105519 hedefi DEGIL. " +
                       "$($x.Iz) iz $dagilim genel hijyen bulgusu olabilir; dogrulayin"
            }
            # NEDEN DOGRULANMALI: en agir bulgunun turu hukmun yaninda yazilir.
            $tur += " | en agiri: $($x.EnAgirTur)"
            # KAPSAM BOSLUGU KAYBOLMASIN: bulunan iz o bosluga RAGMEN bulunmustur.
            if ($x.Uyari -gt 0) {
                $tur += " | AYRICA $($x.Uyari) kaynak okunamadi, kapsam EKSIK"
            }
        } elseif ($x.Uyari -gt 0) {
            $tur = "SONUC: $($x.Uyari) kaynak okunamadi, bakilacak kayit yoktu - 'temiz' DENEMEZ"
            if ($x.IisYok) { $tur += " (IIS kurulu degil)" }
        } elseif ($x.IisYok) {
            $tur = "SONUC: IIS kurulu degil, bu sunucu bu zafiyetin hedefi DEGIL; taranacak kaynak yoktu"
        } else {
            $tur = "SONUC: bakilmasi gereken her yere bakildi, supheli bir sey cikmadi"
        }
        $hukumSatirlari += [PSCustomObject]@{
            Zaman = $zamanDamgasi; Sunucu = $x.Ad; Kaynak = "HUKUM"; Seviye = $sev
            # ADET = iz + okunamayan kaynak: pivotta kapsam boslugu kaybolmasin.
            Tur = $tur; Dosya = ""; Adet = ($x.Iz + $x.Uyari); Ornek = $araclar
        }
    }

    @($hukumSatirlari + $bulgular) | Select-Object Zaman, Sunucu, Kaynak, Seviye, Tur, Dosya, Adet, Ornek |
        Export-Csv -Path $gecici -NoTypeInformation -Encoding UTF8 -Force -ErrorAction Stop
    Move-Item -Path $gecici -Destination $raporYolu -Force -ErrorAction Stop
    Remove-Item "$raporYolu.kismi" -Force -ErrorAction SilentlyContinue
    Write-Host "[i] Rapor: $raporYolu" -ForegroundColor Cyan
} catch {
    Write-Host "[!] Rapor yazilamadi: $($_.Exception.Message)" -ForegroundColor Red
}
Write-Host ""
