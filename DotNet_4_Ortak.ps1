# =====================================================================
# DotNet_4_Ortak.ps1  --  PAYLASILAN KUTUPHANE (dogrudan calistirilmaz)
# DotNet_1_Tarama.ps1 ve DotNet_2_Yamalama.ps1 bu dosyayi nokta ile dahil eder:
#     . (Join-Path $PSScriptRoot "DotNet_4_Ortak.ps1")
# NEDEN TEK DOSYA: KB tablolari, durum metinleri ve rapor sutunlari iki script'e
# kopyalanirsa biri guncellenip digeri eski kalir ve "olculmemis hicbir sey GUNCEL
# sayilmaz" kurali sessizce kirilir. Bu dosya o bilgilerin TEK kaynagidir.
# Burada hicbir soru sorulmaz ve hicbir islem baslatilmaz; yalniz ayar ve fonksiyon tanimi vardir.
# Surum: 2026-12-12 (DotNet_Kontrol.ps1 5411d75 surumunden bolundu).
# =====================================================================

# Yanlislikla cift tiklanirsa anlasilir bir mesaj verir (dahil edildiginde bu blok atlanir).
if ($MyInvocation.InvocationName -ne '.') {
    Write-Host "[!] DotNet_4_Ortak.ps1 bir kutuphanedir, dogrudan calistirilmaz." -ForegroundColor Yellow
    Write-Host "    Calistirilacak dosyalar: DotNet_0_Ana_Menu.ps1, DotNet_1_Tarama.ps1, DotNet_2_Yamalama.ps1, DotNet_3_Iz_Arama.ps1" -ForegroundColor DarkGray
    return
}

# --- Genel ayarlar: calisma klasoru, yama kaynagi, zaman damgasi ---
# CALISMA KLASORU = SCRIPTLERIN BULUNDUGU KLASOR.
# NEDEN: depo indirildiginde klasor adi ne olursa olsun (orn.
# C:\scripts\DotNet_Zafiyetleri_2026-main) sunucular.txt, raporlar ve loglar
# scriptlerin YANINDA kalsin. Sabit bir yol yazilsa liste baska bir klasorde
# aranir ve "Sunucu listesi bulunamadi" hatasi verirdi.
# Sabit bir calisma klasoru isteniyorsa bu satira tam yol yazilabilir.
# $PSScriptRoot dot-source edildiginde DotNet_4_Ortak.ps1'in kendi klasorunu verir; bes dosya
# ayni klasorde oldugu icin dogru sonuc cikar. Kod konsola elle yapistirilirsa
# $PSScriptRoot bos olur, yalnizca o halde asagidaki yedek yol kullanilir.
$anaKlasor = if ($PSScriptRoot) { $PSScriptRoot } else { "C:\scripts\DotNet_Zafiyetleri_2026-main" }

# --- Cikti klasoru --------------------------------------------------------
# Raporlar, gunlukler ve ara dosyalar calisma klasorunu doldurmasin diye
# "sonuc" alt klasorune yazilir. Betikler ve sunucular.txt kokte kalir.
# Klasor acilamazsa (yetki yok, salt okunur paylasim, yol cok uzun) islem
# DURMAZ: kok klasore donulur ve sebep ekrana yazilir. Cikti kaybolmaz.
$sonucKlasor = $anaKlasor   # her script, modu sectikten SONRA Initialize-SonucKlasoru cagirir

function Initialize-SonucKlasoru {
    param([string]$Kok = $anaKlasor)
    $hedef = Join-Path $Kok "sonuc"
    # -LiteralPath sart: yolda [ ] gibi joker karakter varsa -Path yanlis sonuc verir
    # (klasor diskte olusur ama "yok" gorunur, raporlar da bulunamaz).
    if (Test-Path -LiteralPath $hedef -PathType Container) { $script:sonucKlasor = $hedef; return $hedef }
    # Ayni adda DOSYA varsa klasor acilamaz; bunu ayrica soyle, yoksa hata mesaji anlamsiz gorunur
    if (Test-Path -LiteralPath $hedef -PathType Leaf) {
        Write-Host "[!] '$hedef' bir dosya; 'sonuc' klasoru acilamadi." -ForegroundColor Yellow
        Write-Host "    Ciktilar kok klasore yazilacak: $Kok" -ForegroundColor DarkGray
        $script:sonucKlasor = $Kok; return $Kok
    }
    $hata = $null
    try {
        New-Item -Path $hedef -ItemType Directory -Force -ErrorAction Stop | Out-Null
    } catch {
        $hata = $_.Exception.Message
    }
    # -Force bazi hatalari yutar: olustugunu VARSAYMAK yerine olcup dogrula.
    # Aksi halde var olmayan bir yol dondurulur ve ilk yazma denemesinde
    # anlasilmaz bir hata alinir.
    if (Test-Path -LiteralPath $hedef -PathType Container) { $script:sonucKlasor = $hedef; return $hedef }
    if ($hata) { Write-Host "[!] 'sonuc' klasoru olusturulamadi: $hata" -ForegroundColor Yellow }
    else       { Write-Host "[!] 'sonuc' klasoru olusturulamadi (yol kullanilamiyor): $hedef" -ForegroundColor Yellow }
    Write-Host "    Ciktilar kok klasore yazilacak: $Kok" -ForegroundColor DarkGray
    $script:sonucKlasor = $Kok; return $Kok
}

function Get-CiktiDosyalari {
    # Ciktilar artik sonuc klasorunde. Bu degisiklikten ONCE olusmus dosyalar kok
    # klasorde kaldigi icin iki yere birden bakilir; yoksa yarida kalan bir tarama
    # ya da eski bir rapor "yok" sayilirdi.
    param([Parameter(Mandatory=$true)][string]$Desen)
    $yerler = New-Object System.Collections.ArrayList
    [void]$yerler.Add($sonucKlasor)
    if ($sonucKlasor -ne $anaKlasor) { [void]$yerler.Add($anaKlasor) }
    $bulunan = New-Object System.Collections.ArrayList
    $gorulenAdlar = New-Object System.Collections.ArrayList
    foreach ($y in $yerler) {
        # -LiteralPath: yolda [ ] varsa -Path hic dosya bulamaz
        $d = @(Get-ChildItem -LiteralPath $y -Filter $Desen -File -ErrorAction SilentlyContinue)
        foreach ($f in $d) {
            # Ayni ad iki klasorde de varsa SONUC kopyasi kazanir. Siralama buna
            # birakilmaz: 5.1'de Sort-Object kararli degildir, esitlikte hangi
            # kopyanin geldigi belirsiz kalirdi. $yerler sirasi sonuc -> kok.
            if ($gorulenAdlar -contains $f.Name) { continue }
            [void]$gorulenAdlar.Add($f.Name)
            [void]$bulunan.Add($f)
        }
    }
    @($bulunan)
}
# MSU paketlerinin bulundugu ortak klasor.
# Bos birakilirsa ilk gerektiginde sorulur ve calisma klasorundeki paket_yolu.txt dosyasina kaydedilir.
# Ornek: "\\ornek.local\SYSVOL\ornek.local\scripts\update" veya "\\dosyasunucu\paketler"
$sysvolPath = ""
$zamanDamgasi = Get-Date -Format "yyyyMMdd_HHmm"

# --- Tarama ayarlari: ayni anda taranacak sunucu sayisi ve 445 port kontrol suresi ---
$esZamanliTarama = 5
$portZamanAsimiMs = 5000
# Uzak analiz sonucunun (JSON) en fazla kac saniye beklenecegi.
# 60 sn bazi sunucularda yetmiyordu (Get-HotFix yavas calisabiliyor) -> 150 sn.
$uzakCiktiBeklemeSn = 150
# Sunucu basina toplam ust sinir (dakika). JSON beklemesinden BUYUK olmali,
# aksi halde sunucu "takildi" diye isaretlenip JSON hic okunmaz.
$sunucuBasinaSureDk = 4

# --- Kurulum zaman asimlari: .NET MSU kucuk, Windows LCU ~1 GB ve cok daha yavas ---
# Olculen ornekler (868 MB LCU / Server 2019): 9 dk 48 sn, 11 dk 33 sn, 15 dk 42 sn, 18 dk 10 sn.
# Dagilim genis oldugu icin taban 30 dk; ustune ilerleme varsa uzatma devreye girer.
# Sure dolarsa DISM DURDURULMAZ; script beklemeyi birakir, kurulum hedefte devam edebilir
# ve bir sonraki tarama gercek durumu gosterir (fail-closed: o tur basarisiz sayilir).
$dotnetKurulumDk = 20
$lcuKurulumDk = 30
# Ayni anda kac sunucuda kurulum yapilsin (yalniz UZAK mod; LOKAL modda zaten tek sunucu var)
# NEDEN 2: yama paketi bu makineden (paket klasorunden) hedefe KOPYALANIR. LCU ~900 MB
# oldugu icin her es zamanli kurulum o kadar trafik demektir: 2 sunucu ~1,8 GB. Deger
# yukseltilirse paket klasorunun bulundugu sunucunun agi darbogaz olur ve kopyalama
# zaman asimina girebilir. Tarama ayri bir ayardir ($esZamanliTarama), orada dosya
# kopyalanmadigi icin daha yuksek olabilir.
$esZamanliKurulum = 2
# Zaman asimi dolunca kurulum hala ILERLIYORSA (dism.log son 2 dk icinde buyudu) bekleme
# $uzatmaAdimiDk kadar uzatilir; toplam uzatma $enFazlaUzatmaDk'yi gecemez. Takilan kurulum uzamaz.
$uzatmaAdimiDk = 5
$enFazlaUzatmaDk = 40
# Kurulum sirasinda ekrana kac saniyede bir ilerleme satiri yazilsin (ekran dolmasin).
# Ilk satir $ilkIlerlemeSn sonra gelir: islemin calistigi erken gorunsun.
$ilerlemeAraligiSn = 180
$ilkIlerlemeSn = 30

# --- Zafiyetlerin yama/yayin tarihleri: rapor sutun basliklarinda gorunur ---
# NemesIIS (CVE-2026-142748): 8 Aralik 2026 .NET Framework guncellemesi
# CVE-2026-105519           : 10 Aralik 2026 band disi (OOB) Windows guncellemesi
$nemesIISTarihi = "8 Aralik 2026"
$oobTarihi = "10 Aralik 2026"

# --- CSV'ye yazilan sutunlar: durum sutunlarinin basliginda zafiyetin tarihi de yer alir ---
# Kod icindeki kisa adlar (NemesIIS_KB, CVE105519_Durum ...) korunur; yalniz CSV basliklari
# tam CVE kodunu ve yama tarihini gosterir.
$basNemesIIS = "NemesIIS (CVE-2026-142748)"
$basOob = "CVE-2026-105519"

# Sol taraf = kod icindeki kisa ad, sag taraf = CSV'de gorunen baslik.
# Sira da buradan gelir: once SONUC (Genel Durum + zafiyet durumlari), sonra envanter.
# Baslik degistirmek icin yalniz bu tablo yeterlidir; okuma tarafi ayni tablodan uretilir.
$raporSutunlari = [ordered]@{
    "Sunucu"          = "Sunucu"
    "Genel_Durum"     = "Genel Durum"
    "NemesIIS_Durum"  = "$basNemesIIS Durum ($nemesIISTarihi)"
    "NemesIIS_KB"     = "$basNemesIIS KB"
    "CVE105519_Durum" = "$basOob Durum ($oobTarihi)"
    "CVE105519_KB"    = "$basOob KB"
    "Sistem_Reboot"   = "Sistem Yeniden Baslatma Bekliyor"
    "Erisim"          = "Erisim"
    "IIS_Kurulu"      = "IIS Kurulu"
    "IsletimSistemi"  = "Isletim Sistemi"
    "OS_Build"        = "OS Build"
    "Mimari"          = "Mimari"
    "DotNet4"         = "DotNet4"
    "DotNet35"        = "DotNet35"
}

# Select-Object icin sutun listesi. Basligi ic adla ayni olanlar duz metin gecer;
# farkli olanlar hesaplanan sutun olur. Scriptblock [scriptblock]::Create ile uretilir:
# dongu icinde { $_.$ic } yazilsa tum sutunlar son degiskeni okur (klasik dongu/closure hatasi).
$cikisSutunlari = @(
    foreach ($icAd in $raporSutunlari.Keys) {
        $disAd = $raporSutunlari[$icAd]
        if ($disAd -eq $icAd) { $icAd }
        else { @{ Name = $disAd; Expression = [scriptblock]::Create('$_.' + $icAd) } }
    }
)

# --- Yardimci: rapordan devam ederken tarihli basliklari ic isimlere cevirir ---
# "NemesIIS_Durum (8 Aralik 2026)" -> "NemesIIS_Durum"; boylece kurulum mantigi degismeden calisir
function Convert-RaporBasliklari {
    param($Satirlar)
    # Esleme $raporSutunlari tablosundan uretilir; iki yerde elle yazilmadigi icin
    # baslik degisince okuma tarafi kendiliginden uyumlu kalir.
    # Eski raporlar zaten ic adlarla ("Genel_Durum", "Sistem_Reboot") yazilmisti;
    # onlarda cevrilecek baslik bulunmaz ve satir oldugu gibi kullanilir -> geriye donuk uyumlu.
    $esleme = @{}
    foreach ($icAd in $raporSutunlari.Keys) {
        $disAd = $raporSutunlari[$icAd]
        if ($disAd -ne $icAd) { $esleme[$disAd] = $icAd }
    }
    foreach ($satir in $Satirlar) {
        foreach ($eskiAd in @($esleme.Keys)) {
            $ozellik = $satir.PSObject.Properties[$eskiAd]
            if ($ozellik) {
                $satir | Add-Member -NotePropertyName $esleme[$eskiAd] -NotePropertyValue $ozellik.Value -Force
                $satir.PSObject.Properties.Remove($eskiAd)
            }
        }
    }
    return $Satirlar
}

# --- Sure tutarliligi: JSON beklemesi sunucu basina ust siniri asamaz ---
if ($uzakCiktiBeklemeSn -ge ($sunucuBasinaSureDk * 60)) {
    $sunucuBasinaSureDk = [math]::Ceiling(($uzakCiktiBeklemeSn + 60) / 60)
    Write-Host "[i] Sunucu basina ust sinir $sunucuBasinaSureDk dk'ya yukseltildi (JSON beklemesi $uzakCiktiBeklemeSn sn)." -ForegroundColor DarkGray
}

# --- Yonetici hakki zorunlu: aksi halde Get-HotFix, registry ve DISM eksik/yanlis sonuc verir (fail-closed) ---
# Her script bunu KENDISI cagirir: tek tek calistirilabildikleri icin ana menuye guvenilmez.
function Test-Yonetici {
    $kimlik = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $kimlik.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host "[!] HATA: Bu script yonetici olarak calistirilmalidir (PowerShell > Yonetici olarak calistir)." -ForegroundColor Red
        Write-Host "    Yonetici olmadan yama durumu eksik okunur ve sunucu yanlis sekilde GUNCEL gorunebilir." -ForegroundColor DarkGray
        return $false
    }
    return $true
}


# --- Sunucu listesini okur; bos dizi donerse cagiran script DURMALIDIR ---
# DIKKAT: orijinalde bu blok ana akistaydi ve hata halinde 'return' ile SCRIPTI bitiriyordu.
# Fonksiyona alindigi icin artik bos dizi doner; duruma karar vermek cagirana aittir.
function Get-SunucuListesi {
    param([string]$Klasor)
    # --- Sunucu listesi: YALNIZ "sunucular.txt" okunur ---
    # $Klasor KULLANILIR. Daha once govde $anaKlasor okuyordu; tek cagiran ayni degeri
    # gecirdigi icin tesadufen dogru calisiyordu, baska bir klasorle cagiran sessizce
    # yanlis yere bakacakti.
    # Eskiden dosya yoksa klasordeki ilk .txt kullaniliyordu; bu, "sunucular - Copy.txt" gibi
    # yedek dosyalarin sessizce taranmasina yol aciyordu. Artik dosya adi birebir aranir.
    $listeDosyasi = Join-Path $Klasor "sunucular.txt"
    if (-not (Test-Path $listeDosyasi -PathType Leaf)) {
        Write-Host "[!] HATA: Sunucu listesi bulunamadi: $listeDosyasi" -ForegroundColor Red
        Write-Host "    Bu klasorde 'sunucular.txt' olusturun; her satira bir sunucu adi yazin." -ForegroundColor DarkGray
        Write-Host "    Dosya adinin 'sunucular.txt.txt' olmadigini kontrol edin (Explorer uzantilari gizleyebilir)." -ForegroundColor DarkGray
        $digerTxt = @(Get-ChildItem -Path $Klasor -Filter "*.txt" -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notlike "DotNet_Kontrol_*" -and $_.Name -ne "paket_yolu.txt" })
        if ($digerTxt.Count -gt 0) {
            $adlar = ($digerTxt | Select-Object -First 5 | ForEach-Object { $_.Name }) -join ", "
            Write-Host "    Klasordeki diger .txt dosyalari otomatik KULLANILMAZ: $adlar" -ForegroundColor DarkGray
        }
        return @()
    }

    # --- Listeyi ayikla: AD'den/ADUC'tan oldugu gibi yapistirilan tablo bicimleri de dogru okunur ---
    # Desteklenen yapistirma bicimleri ve her birinin tuzagi:
    #   1) Sekmeli AD tablosu   : "ORNEK-AD01<TAB>Computer<TAB><TAB>"      -> ad ILK ALAN'dir
    #   2) Export-Csv (tirnakli) : '"ORNEK-AD01"'                          -> bas/son tirnaklar soyulur
    #   3) ADUC'ta tum OU kopyasi: "Domain Admins<TAB>Security Group"    -> ad bosluk icerir, GECERSIZ
    #   4) Format-Table          : "ORNEK-AD01  Computer" + "----  ----"   -> ayirici satir atlanir
    # Sekme/bosluk ayrimi SART: satirda sekme varsa alanlara SEKMEYLE bolunur ve ad ilk alandir,
    # boylece "Domain Admins" tek parca kalip ad kuralina takilir ve sessizce taranmaz. Sekme yoksa
    # eski davranis korunur (satirin ilk bosluk-kelimesi), boylece Format-Table'in bosluk hizali
    # satirlarinda yalniz ad alinir.
    # DIKKAT: sekmesiz dalda once satirin tamami Trim edilir. "$_ -split" dogrudan uygulanirsa
    # girintili satirlarda ilk eleman BOS dizgi olur ve satir sessizce duser.
    # Ayni sunucu iki kez yazilmissa (ORNEK-SRV01 / ornek-srv01 / ornek-srv01.ornek.local) tek sayilir; paralel taramada cakismayi onler
    # Paylasim yolu ("\\sunucu\paylasim") veya surucu yolu ("C:\klasor") sunucu adi degildir;
    # taramaya girerse ERISILEMEDI olarak gorunup yanlis yorumlanir. Bu satirlar GECERSIZ yazilir.
    # ArrayList kullanilir: ForEach-Object kendi kapsaminda calistigi icin "$dizi += ..." ana
    # kapsamdaki diziyi degistirmez, nesne uzerinde .Add() ise degistirir.
    $gorulen = @{}
    $gecersiz = New-Object System.Collections.ArrayList
    # Sutun basligi emniyet kemeri: AD ciktisinda ilk alanda cikabilecek basliklar sunucu adi DEGILDIR.
    # "Ilk alani al" kurali Type/Description sutunlarini zaten okumaz; bu liste, basligin veya tek
    # sutunluk bir yapistirmanin ("Computer") hayalet sunucu olmasina karsi ikinci bariyerdir.
    # OrdinalIgnoreCase kullanilir; .ToLower() KULLANILMAZ: tr-TR'de "I" -> "i" degil "i" disi bir
    # harfe dondugu icin (I/i ikilisi) karsilastirma yanlis sonuc verir, bu hata bu projede yasandi.
    $basliklar = New-Object "System.Collections.Generic.HashSet[string]" ([StringComparer]::OrdinalIgnoreCase)
    foreach ($b in @("Name", "Type", "Description", "Computer", "DistinguishedName", "DNSHostName",
                     "ObjectClass", "Enabled", "SamAccountName", "OperatingSystem",
                     "Ad", "Tur", "Aciklama", "Bilgisayar", "Grup", "Kullanici")) { [void]$basliklar.Add($b) }
    try { $listeSatirlari = @(Get-Content -Path $listeDosyasi -ErrorAction Stop) } catch {
        Write-Host "[!] HATA: Liste dosyasi okunamadi: $($_.Exception.Message)" -ForegroundColor Red; return @()
    }
    $sunucular = @($listeSatirlari | ForEach-Object {
        $satir = "$_"
        # 1) Ad alanini ayir (sekmeli satirda ilk alan, sekmesiz satirda ilk bosluk-kelimesi)
        if ($satir.Contains("`t")) {
            # DIKKAT: once satirin TAMAMI Trim edilir. Trim edilmezse "<TAB>ORNEK-WEB02<TAB>Computer"
            # gibi girintili bir satirda ilk alan BOS dizgi olur, satir sessizce duser ve
            # sunucu hic taranmaz. Bu, sekmesiz dalda zaten bilinen tuzagin ayni sidir.
            $ad = ($satir.Trim() -split "`t")[0].Trim()
        } else {
            $ad = ($satir.Trim() -split '\s+')[0]
        }
        # 2) Temizle: tirnakli kopyalama / Export-Csv ciktisindan kalan bas-son tirnaklar soyulur
        $ad = $ad.Trim('"').Trim("'")
        # 3) Sessizce atlanacak satirlar (GECERSIZ bulgusu sayilmaz, soru sormaya yol acmaz):
        #    bos satir, # yorumu, sutun basligi (tirnak SOYULDUKTAN SONRA bakilir ki '"Name"' de
        #    yakalansin) ve yalniz "-", "=" veya bosluktan olusan Format-Table ayirici satirlari.
        #    ForEach-Object govdesinde "return" yalnizca o satiri atlar, fonksiyonu bitirmez.
        if (-not $ad) { return }
        if ($ad.StartsWith("#")) { return }
        if ($basliklar.Contains($ad)) { return }
        if ($satir.Trim() -match '^[-=\s]+$') { return }
        # 4) Dogrula: paylasim/surucu yolu, ya da ad kuralina uymayan her sey GECERSIZ sayilir
        if ($ad -like "\\*" -or $ad -like "\*" -or $ad -like "/*" -or $ad -match '^[A-Za-z]:\\') {
            [void]$gecersiz.Add($ad); return
        }
        # ADUC'tan kopyalanan "ALAN\SUNUCU" biciminden yalniz sunucu adi alinir
        if ($ad -like "*\*") { $ad = $ad.Split('\')[-1] }
        # Ad kurali: harf/rakamla baslar, devaminda harf/rakam/nokta/alt cizgi/tire, en cok 63 karakter.
        # Boslukluk adlari ("Domain Admins"), tirnak artiklari ve "----" satiri reddedilir;
        # ORNEK-WEB01, ornek-web01.ornek.local ve 192.0.2.25 kabul edilir.
        # -cnotmatch (buyuk/kucuk harf DUYARLI): -notmatch kullanilirsa .NET'in
        # IgnoreCase katlamasi tr-TR'de U+0130/U+0131 harflerini [A-Za-z] gibi gorur ve
        # "ORNEK-WIN01" bicimindeki adlar kabul edilir. Ad kurali ASCII olmalidir.
        if ($ad -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,61}[A-Za-z0-9]$|^[A-Za-z0-9]$') {
            [void]$gecersiz.Add($ad); return
        }
        $anahtar = if ($ad -match '^\d+(\.\d+){3}$') { $ad } else { $ad.Split('.')[0] }
        if (-not $gorulen.ContainsKey($anahtar)) { $gorulen[$anahtar] = $true; $ad }
    })
    # --- Gecersiz satir varsa ONAY istenir (fail-closed) ---
    # Hayalet ad taramaya girerse ERISILEMEDI olarak raporu kirletir ve tarama bosa uzar;
    # bu yuzden sessizce atlamak yerine acik onay istenir.
    if ($gecersiz.Count -gt 0) {
        Write-Host "[!] Listede sunucu adi olmayan $($gecersiz.Count) satir var (atlanacak):" -ForegroundColor Yellow
        foreach ($g in @($gecersiz | Select-Object -First 10)) { Write-Host "    $g" -ForegroundColor DarkGray }
        if ($gecersiz.Count -gt 10) { Write-Host "    ... ve $($gecersiz.Count - 10) satir daha" -ForegroundColor DarkGray }
        # ETKILESIMSIZ KORUMA: zamanlanmis gorev / servis / -NonInteractive oturumda soru sorulamaz.
        # Soru hic sorulmaz, tarama baslatilmaz: yarim listeyi sessizce taramak daha tehlikelidir.
        $girdiYonlendirilmis = $false
        try { $girdiYonlendirilmis = [Console]::IsInputRedirected } catch { $girdiYonlendirilmis = $true }
        if ($girdiYonlendirilmis -or (-not [Environment]::UserInteractive) -or (-not $Host.UI.RawUI)) {
            Write-Host "[!] Etkilesimsiz oturum: gecersiz satirlar oldugu icin tarama baslatilmadi. Listeyi duzeltin." -ForegroundColor Red
            return @()
        }
        # Read-Host bazi barindirma ortamlarinda (ISE olmayan, konsolsuz host) hata atar; o durumda da durulur.
        $yanit = $null
        try { $yanit = Read-Host "Bu satirlari atlayip devam edeyim mi? (E/H)" } catch {
            Write-Host "[!] Etkilesimsiz oturum: gecersiz satirlar oldugu icin tarama baslatilmadi. Listeyi duzeltin." -ForegroundColor Red
            return @()
        }
        # Yalniz "E"/"e" devam ettirir; bos yanit dahil her sey durdurur (-ne buyuk/kucuk harf duyarsizdir).
        # Trim: boruyla beslenen yanitta satir sonu karakteri kalabilir.
        if ("$yanit".Trim() -ne "E") {
            Write-Host "[*] Tarama baslatilmadi. Listeyi duzeltip tekrar deneyin." -ForegroundColor Yellow
            return @()
        }
    }

    # --- Liste bossa dur, doluysa ozet yaz ---
    if ($sunucular.Count -eq 0) { Write-Host "[!] HATA: Gecerli sunucu adi bulunamadi!" -ForegroundColor Red; return @() }
    Write-Host "[*] Okunan Liste: $listeDosyasi (Toplam $($sunucular.Count) sunucu)" -ForegroundColor Cyan
    Write-Host ""
    return $sunucular
}


# --- Fonksiyon: 445 portu kisa surede yanit veriyor mu? (kapali sunucuda 30 sn SMB beklemesini onler) ---
# -Sebep ([ref]$degisken) verilirse basarisizligin nedeni yazilir:
#   "DNS cozulemedi" / "baglanti reddedildi" / "zaman asimi" / diger soket hatasi.
# 15 Aralik 2026 saha kosusu dersi: 82 sunucu tek tip "kapali, firewall veya DNS"
# yazdi; neden ayrilmadigi icin sorunun ag mi ad cozumleme mi oldugu anlasilamadi.
# Basarili yol degismedi; ad cozumlemesine YALNIZ zaman asiminda ayrica bakilir.
function Test-Port445 {
    param([string]$Hedef, [int]$ZamanAsimiMs = 2000, $Sebep = $null)
    $neden = ""
    $istemci = New-Object System.Net.Sockets.TcpClient
    $deneme = $null
    try {
        $deneme = $istemci.BeginConnect($Hedef, 445, $null, $null)
        if ($deneme.AsyncWaitHandle.WaitOne($ZamanAsimiMs)) {
            # Deneme bitti: ya baglandi ya da EndConnect gercek hatayi firlatir
            $istemci.EndConnect($deneme)
            if ($istemci.Connected) { return $true }
            $neden = "baglanti kurulamadi"
        } else {
            # Zaman asimi: once ad cozulebiliyor mu bak, sonra ag/firewall de
            $neden = "zaman asimi ($ZamanAsimiMs ms; kapali veya firewall)"
            try { [void][System.Net.Dns]::GetHostAddresses($Hedef) }
            catch { $neden = "DNS cozulemedi (ad bulunamadi)" }
        }
        return $false
    } catch {
        # Soket hata kodundan nedeni cikar (MethodInvocationException icini ac)
        $ex = $_.Exception
        while ($ex.InnerException -and -not ($ex -is [System.Net.Sockets.SocketException])) { $ex = $ex.InnerException }
        if ($ex -is [System.Net.Sockets.SocketException]) {
            switch ([string]$ex.SocketErrorCode) {
                'HostNotFound'      { $neden = "DNS cozulemedi (ad bulunamadi)" }
                'NoData'            { $neden = "DNS cozulemedi (kayit yok)" }
                'TryAgain'          { $neden = "DNS cozulemedi (DNS yanit vermedi)" }
                'ConnectionRefused' { $neden = "baglanti reddedildi (sunucu acik, 445 kapali)" }
                'HostUnreachable'   { $neden = "hedefe yol yok (ag erisilemez)" }
                'NetworkUnreachable'{ $neden = "hedefe yol yok (ag erisilemez)" }
                'TimedOut'          { $neden = "zaman asimi ($ZamanAsimiMs ms; kapali veya firewall)" }
                default             { $neden = "soket hatasi: $($ex.SocketErrorCode)" }
            }
        } else {
            $neden = "hata: $($ex.Message)"
        }
        return $false
    } finally {
        # [ref] tipi param() icinde zorlanmaz: verilmediginde $null [ref]e donusemez ve cagri coker
        if ($Sebep -is [ref]) { $Sebep.Value = $neden }
        if ($deneme) { $deneme.AsyncWaitHandle.Close() }
        $istemci.Close()
    }
}

# --- Fonksiyon: hedefte 445 (SMB) uzerinden gecici servis acip uzak .ps1 calistirir ---
function Invoke-ViaSMBService {
    # $SvcName varsayilani DEGISTIRILMEDI: tarama akisi bu adi kullanmaya devam eder.
    # Iz arama kendi adini gecirir, yoksa iki is ayni servisi silip birbirini bozardi.
    param([string]$Target, [string]$RemotePs1Path, [string]$SvcName = "DotNet_TempSvc")
    # DIKKAT: PowerShell'de degisken adlari harf duyarsizdir, yani $svcName ile $SvcName
    # AYNI degiskendir. Bu yuzden burada bir atama YOK; asagidaki sc.exe cagrilari
    # dogrudan parametreyi kullanir. Buraya sabit bir ad yazilirsa parametre SESSIZCE ezilir.
    # Onceki calismadan kalan servis varsa sil
    sc.exe "\\$Target" delete $svcName 2>$null | Out-Null
    # Servisi olustur (komut: powershell -File uzak.ps1)
    $bin = "cmd.exe /c powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$RemotePs1Path`""
    # DIKKAT: $resCreate "kullanilmiyor" gibi gorunur (PSScriptAnalyzer da boyle uyarir) ama
    # YUK TASIR: sc.exe'nin ciktisini yutar. Atama kaldirilirsa cikti fonksiyonun CIKIS
    # AKISINA karisir ve asagida donen surec nesnesinin yanina eklenir; cagiran taraf
    # "-not $surec" kontrolunu yaptiginda yanlis sonuc alir. Sonucu $LASTEXITCODE belirler.
    $resCreate = sc.exe "\\$Target" create $svcName binPath= $bin start= demand 2>&1
    if ($LASTEXITCODE -ne 0) { return $false }
    # Servisi baslat ve BEKLEMEDEN don: servis SCM'e rapor vermedigi icin sc.exe ~30 sn sonra 1053 verir,
    # komut yine calisir. Beklemek her sunucuya 30 sn eklerdi.
    # Donus: surec nesnesi (bos degil, yani -not ile kontrol edilebilir). Cikis kodu zaman asimi
    # yolunda Get-ServisBaslatmaHatasi ile okunur; 5 / 1058 gibi kodlar gercek hatayi gosterir.
    return (Start-Process -FilePath "sc.exe" -ArgumentList "\\$Target start $svcName" -WindowStyle Hidden -PassThru)
}

# --- Yardimci: servis baslatma sureci hata kodu dondurduyse bunu metne cevirir (zaman asimi tanisi icin) ---
# 1053 beklenen koddur (servis SCM'e rapor vermez); 0 da sorunsuzdur. Digerleri gercek hatadir.
function Get-ServisBaslatmaHatasi {
    param($Surec)
    if ($null -eq $Surec -or $Surec -isnot [System.Diagnostics.Process]) { return "" }
    try {
        # ExitCode okunamazsa (surec kayboldu) ek aciklama verilmez; asagidaki bos catch
        if ($Surec.HasExited -and ($Surec.ExitCode -notin 0, 1053)) {
            return " (sc start cikis kodu: $($Surec.ExitCode); 5 = erisim engellendi, 1058 = servis devre disi)"
        }
    } catch { }
    return ""
}

# --- Yardimci: iki CVE durumundan tek "Genel_Durum" metni uretir (hem taramada hem kurulum sonrasi kullanilir) ---
# Not: sunucudaki bekleyen sistem reboot'u BU KARARA GIRMEZ. O ayri bir bilgidir (Sistem_Reboot sutunu).
function Get-GenelDurum {
    param([string]$NemesIIS, [string]$Oob)
    # BEYAZ LISTE (fail-closed): taninmayan veya bos bir durum metni asla GUNCEL sayilmaz.
    # Ornek: elle duzenlenmis bir rapordan devam edilirse bos kalan hucre GUNCEL gorunmemeli.
    # ONEMLI: kontrol TARAF BASINA yapilir. Tumune birden uygulanip erken donulurse, DIGER
    # taraftaki bilinen "ZAFIYETLI" bilgisi silinir ve sunucu aksiyon listesinden duserdi.
    $gecerliDesenler = @("GUNCEL", "ZAFIYETLI", "ERISILEMEDI", "KAPSAM DISI*", "BILINMIYOR*", "KURULDU*", "DOGRULANMADI*")
    $taraflar = @($NemesIIS, $Oob)
    for ($i = 0; $i -lt 2; $i++) {
        # Elle duzenlenmis CSV'de bas/son bosluk kalabilir (" ZAFIYETLI"); once temizlenir
        $taraflar[$i] = "$($taraflar[$i])".Trim()
        $tanindi = $false
        foreach ($desen in $gecerliDesenler) { if ($taraflar[$i] -like $desen) { $tanindi = $true; break } }
        if (-not $tanindi) { $taraflar[$i] = "BILINMIYOR (durum okunamadi)" }
    }
    $NemesIIS = $taraflar[0]; $Oob = $taraflar[1]
    # Sira onemli: once olumsuz/olculemeyen haller, en sonda GUNCEL (fail-closed)
    if ($NemesIIS -eq "ERISILEMEDI" -or $Oob -eq "ERISILEMEDI") { return "ERISILEMEDI" }
    if ($NemesIIS -like "*KAPSAM DISI*" -and $Oob -like "*KAPSAM DISI*") { return "KAPSAM DISI" }

    # Zafiyet sayisi ve olculemeyen taraf AYNI metinde birlesir; biri digerini gizlemez
    $parcalar = @()
    $zafiyetler = @()
    if ($NemesIIS -eq "ZAFIYETLI") { $zafiyetler += "NemesIIS" }
    if ($Oob -eq "ZAFIYETLI") { $zafiyetler += "105519" }
    if ($zafiyetler.Count -eq 2) { $parcalar += "2 ZAFIYET" }
    elseif ($zafiyetler.Count -eq 1) { $parcalar += "1 ZAFIYET ($($zafiyetler[0]))" }
    if ($NemesIIS -like "*BILINMIYOR*" -or $Oob -like "*BILINMIYOR*") { $parcalar += "KONTROL EDILEMEDI" }

    # Reboot/yeniden tarama bilgisi de AYNI metne eklenir: erken donus yapilmaz, aksi halde
    # diger taraf BILINMIYOR oldugunda "yama kurulu ama devrede degil" bilgisi kaybolurdu.
    # "YENIDEN TARAYIN" ve "REBOOT BEKLIYOR" birbirini DISLAMAZ: biri digerini gizlerse
    # bekleyen reboot bilgisi kaybolur ve sunucu bir sonraki turda listeden duser.
    if ($NemesIIS -like "*yeniden baslat*" -or $Oob -like "*yeniden baslat*" -or
        $NemesIIS -like "DOGRULANMADI*" -or $Oob -like "DOGRULANMADI*") {
        # Yeniden baslatma planlandi ya da kurulum dogrulanmadi: ancak yeni tarama kesin sonuc verir
        $parcalar += "YENIDEN TARAYIN"
    }
    if (($NemesIIS -like "KURULDU*" -and $NemesIIS -notlike "*yeniden baslat*") -or
        ($Oob -like "KURULDU*" -and $Oob -notlike "*yeniden baslat*")) {
        # Yama kurulu ama reboot olmadan devrede degil: aksiyon gerekiyor, GUNCEL yazilmaz
        $parcalar += "REBOOT BEKLIYOR"
    }
    if ($parcalar.Count -gt 0) { return ($parcalar -join " + ") }
    return "GUNCEL"
}

# --- Hedef sunucuda calisacak analiz scripti (tek tirnakli here-string: degiskenler HEDEFTE cozulur) ---
# Onemli: bu blok icinde $degisken yazimi bilerek cozulmez; yerelde cozulmesi gereken hicbir deger yok.
$uzakAnalizKodu = @'
# --- Sonuc dosyasi ve isletim sistemi bilgisi ---
$outFile = "C:\Windows\Temp\DotNet_Kontrol_Sonuc.json"

# --- Analiz govdesi try/catch icindedir ---
# Tek bir beklenmedik hata (ornek: dosya surumu beklenmedik bicimdeyse [version] cevrimi)
# scripti oldururse JSON hic yazilmaz; yerel taraf bunu "ERISILEMEDI / cikti uretmedi" diye
# raporlar ve gercek sebep kaybolur. Hata yakalanir, JSON yine yazilir: durumlar BILINMIYOR,
# sebep Erisim alaninda gorunur (fail-closed ama teshis edilebilir).
# NOT: try yalniz SONLANDIRICI hatalari yakalar (tip cevrimi, dosya acma gibi). Komutlarin
# sonlandirici olmayan hatalari zaten tek tek -ErrorAction ile ele alinmistir; bu yuzden
# $ErrorActionPreference bilerek degistirilmez (mevcut davranis korunur).
$analizHatasi = $null
try {
$os = Get-CimInstance Win32_OperatingSystem
$build = [int]$os.BuildNumber
$caption = $os.Caption
$arch = if ($os.OSArchitecture -match "ARM") { "arm64" } else { "x64" }
# ProductType 1 = istemci, 2/3 = sunucu. Build 26100 hem Server 2025 hem Win11 24H2 oldugu icin sart.
$sunucuMu = ($os.ProductType -ne 1)

# --- OS revizyonu (UBR): CVE-2026-105519 karari dosya surumune degil buna dayanir ---
$ubr = 0
try { $ubr = [int](Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction Stop).UBR } catch { $ubr = 0 }
$osBuildTam = "$build.$ubr"

# --- Sunucuda ZATEN bekleyen bir yeniden baslatma var mi? ---
# DIKKAT: bu, bizim yamamizla ilgili DEGILDIR. Baska bir guncelleme/yazilim birakmis olabilir.
# Yamamizin bekledigi reboot ayri bir bilgidir ve CVE durum sutunlarinda "KURULDU (reboot bekliyor)"
# olarak gorunur. Kaynak da yazilir: "reboot attim gecmedi" durumunu teshis etmek icin.
$rebootKaynak = @()
if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending") { $rebootKaynak += "yama kurulumu" }
if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired") { $rebootKaynak += "Windows Update" }
$pfro = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" -Name PendingFileRenameOperations -ErrorAction SilentlyContinue).PendingFileRenameOperations
if ($pfro) { $rebootKaynak += "dosya degisikligi" }
$rebootMetni = if ($rebootKaynak.Count -gt 0) { "VAR ($($rebootKaynak -join ', '))" } else { "YOK" }

# --- Yuklu KB listesi GEREKTIGINDE okunur ve onbellege alinir ---
# Get-HotFix bazi sunucularda 30-60 sn surer ve 60 sn'lik cikti penceresini tek basina doldurup
# "cikti uretmedi" hatasina yol aciyordu. Bu yuzden yalniz karar icin sart oldugunda cagrilir:
# pratikte sadece CVE-2026-105519 tarafinda UBR hedefin altinda kaldiginda.
$yukluKBOnbellek = $null
function Get-YukluKB {
    if ($null -eq $script:yukluKBOnbellek) {
        $script:yukluKBOnbellek = @(Get-HotFix -ErrorAction SilentlyContinue | Select-Object -ExpandProperty HotFixID)
    }
    return $script:yukluKBOnbellek
}

# --- Istemci isletim sistemi ise kapsam disi: bu arac YALNIZ SUNUCULAR icindir ---
# ProductType 1 = istemci (Windows 10/11), 2 = alan denetleyicisi, 3 = uye sunucu.
# Istemcide HICBIR OLCUM YAPILMAZ: .NET surumu, UBR, KB kontrolu hic calismaz; satir
# yalniz "neden islem yapilmadi" gorunsun diye yazilir ve kurulum menusune girmez.
if (-not $sunucuMu) {
    [PSCustomObject]@{
        Sunucu = $env:COMPUTERNAME; Erisim = "OK (445)"; IIS_Kurulu = "-"
        IsletimSistemi = "$caption ($build)"; OS_Build = $osBuildTam; Mimari = $arch
        DotNet4 = "-"; DotNet35 = "-"
        NemesIIS_KB = "-"; NemesIIS_Durum = "KAPSAM DISI (istemci)"
        CVE105519_KB = "-"; CVE105519_Durum = "KAPSAM DISI (istemci)"
        Genel_Durum = "KAPSAM DISI"; Sistem_Reboot = $rebootMetni
    } | ConvertTo-Json | Out-File "$outFile.tmp" -Encoding UTF8
    Move-Item "$outFile.tmp" $outFile -Force
    exit
}

# --- IIS kurulu mu? (hizli: W3SVC servis kaydi veya IIS registry anahtari; durmus/devre disi servis de sayilir) ---
$iisService = Get-Service -Name W3SVC -ErrorAction SilentlyContinue
$iisKurulu = ($null -ne $iisService) -or (Test-Path "HKLM:\SOFTWARE\Microsoft\InetStp")

# --- IIS yoksa kapsam disi olarak yaz ve cik (iki CVE icin de ayni) ---
if (-not $iisKurulu) {
    [PSCustomObject]@{
        Sunucu = $env:COMPUTERNAME; Erisim = "OK (445)"; IIS_Kurulu = $false
        IsletimSistemi = "$caption ($build)"; OS_Build = $osBuildTam; Mimari = $arch
        DotNet4 = "-"; DotNet35 = "-"
        NemesIIS_KB = "-"; NemesIIS_Durum = "KAPSAM DISI (IIS Yok)"
        CVE105519_KB = "-"; CVE105519_Durum = "KAPSAM DISI (IIS Yok)"
        Genel_Durum = "KAPSAM DISI"; Sistem_Reboot = $rebootMetni
    } | ConvertTo-Json | Out-File "$outFile.tmp" -Encoding UTF8
    Move-Item "$outFile.tmp" $outFile -Force
    exit
}

# --- Yardimci: dosya surumunu okur; okunamazsa $null doner ---
function Oku-DosyaSurumu {
    param([string]$Yol)
    try {
        $ham = (Get-Item -LiteralPath $Yol -ErrorAction Stop).VersionInfo.FileVersion
        # Surum metninde bas/son bosluk veya ek aciklama olabilir ("4.8.4813.0 built by: ...")
        return [version](($ham.Trim() -split '\s+')[0])
    } catch { return $null }
}

# --- Yardimci: bir .NET dalinin System.Web.dll kopyalarini toplar ---
# NEDEN: yalniz Framework64 okunursa, 32-bit uygulama havuzlarinin kullandigi
# Framework (32-bit) kopyasi eski kalmissa sunucu yanlislikla GUNCEL gorunur.
#
# CERCEVE ve GAC AYRI tutulur. Sebep: GAC'ta, NetFx3 bir ara acilip kapatilmis
# sunucularda ARTIK kopyalar kalabilir. Bunlar "kurulu" sayilirsa sunucu yanlislikla
# ZAFIYETLI gorunur, kurulum denenir, DISM paketi kabul etmez (0x800F081E) ve sunucu
# her turda listeye geri gelir. Bu yuzden:
#   - "kurulu mu" ve "yamali mi" karari YALNIZ Cerceve kopyalarina dayanir (eski davranis),
#   - GAC kopyasi daha dusukse ZAFIYETLI denmez, BILINMIYOR yazilir (ne yesil ne kurulum),
#   - okunamayan kopya SAYILIR; sessizce yok sayilmaz (fail-closed).
# Not: desen "GAC_*" oldugu icin .NET 1.1'in "assembly\GAC" (alt cizgisiz) klasoru ve
# NativeImages_* klasorleri bilerek kapsam disidir.
function Topla-SystemWebSurumleri {
    param([string]$CerceveKlasoru, [string]$GacDeseni)
    # Okunamayan kopya sayaclari AYRI tutulur: GAC zaten yesil/kirmizi kararinin disinda
    # oldugu icin oradaki bir ACL engeli tum filoyu BILINMIYOR'a cevirmemeli.
    $cerceve = @(); $gac = @(); $cerceveOkunamadi = 0; $gacOkunamadi = 0
    $gacHata = $null
    foreach ($kok in @("$env:windir\Microsoft.NET\Framework64\$CerceveKlasoru", "$env:windir\Microsoft.NET\Framework\$CerceveKlasoru")) {
        $yol = Join-Path $kok "System.Web.dll"
        if (Test-Path $yol) {
            $v = Oku-DosyaSurumu $yol
            if ($v) { $cerceve += $v } else { $cerceveOkunamadi++ }
        }
    }
    # NEDEN -ErrorVariable: assembly klasorunde listeleme yetkisi engelliyse (ACL/GPO) sonuc
    # "hic kopya yok" ile ayni gorunur. O hal sayilmazsa olculemeyen kopya sessizce yok sayilir.
    foreach ($gacYol in @(Get-ChildItem -Path $GacDeseni -ErrorAction SilentlyContinue -ErrorVariable gacHata | Select-Object -ExpandProperty FullName)) {
        $v = Oku-DosyaSurumu $gacYol
        if ($v) { $gac += $v } else { $gacOkunamadi++ }
    }
    if ($gacHata) { $gacOkunamadi += @($gacHata).Count }
    return @{ Cerceve = $cerceve; Gac = $gac; CerceveOkunamadi = $cerceveOkunamadi; GacOkunamadi = $gacOkunamadi }
}

# --- .NET 4.x surumu (registry Release degeri) ---
$rel = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" -ErrorAction SilentlyContinue).Release
$netVer = switch ($rel) {
    { $_ -ge 533320 } { "4.8.1"; break }
    { $_ -ge 528040 } { "4.8"; break }
    { $_ -ge 461808 } { "4.7.2"; break }
    { $_ -ge 394802 } { "4.6.2-4.7.1"; break }
    default { $null }
}

# --- .NET 4.x yama seviyesi: 64-bit, 32-bit VE GAC kopyalarinin tamami ---
$net4Kopya = Topla-SystemWebSurumleri -CerceveKlasoru "v4.0.30319" `
    -GacDeseni "$env:windir\Microsoft.NET\assembly\GAC_*\System.Web\*\System.Web.dll"
# "Kurulu mu": eski davranisla ayni, yalniz Framework klasorlerine bakar
$dll4Var = @($net4Kopya.Cerceve).Count -gt 0
# Karar Cerceve kopyalarinin EN DUSUGUNE gore: 32-bit kopya eskiyse sunucu yamali sayilmaz
$dll4Ver = if ($dll4Var) { @($net4Kopya.Cerceve | Sort-Object)[0] } else { [version]"0.0.0.0" }
$dll4EnYuksek = if ($dll4Var) { @($net4Kopya.Cerceve | Sort-Object)[-1] } else { [version]"0.0.0.0" }
$dll4GacEnDusuk = if (@($net4Kopya.Gac).Count -gt 0) { @($net4Kopya.Gac | Sort-Object)[0] } else { $null }
# KOSULSUZ atanir. NEDEN: dosya VAR ama surumu okunamazsa Cerceve listesi bos kalir ve
# $dll4Var false olur. Sayac o halde sifirlanirsa "olculemedi" bilgisi kaybolur, asagidaki
# "kopyasi okunamadi" dali hic calismaz ve digeri yamaliysa sunucu GUNCEL gorunur.
$dll4Okunamadi = $net4Kopya.CerceveOkunamadi
$dll4GacOkunamadi = $net4Kopya.GacOkunamadi
# .NET 4 kurulu ama Release degeri tabloya girmedi (4.6.1 ve altindaki destek disi surumler):
# yama seviyesi karari VERILEMEZ. GUNCEL demek yanlis olur, BILINMIYOR yazilir (fail-closed).
$net4Eslenmedi = $dll4Var -and ($null -eq $netVer)
$net4Installed = $dll4Var -and ($null -ne $netVer)
# 4.8.1 icin yamali surum 4.8.9366.0'dir (Server 2022 ve Server 2025). Windows 11 26H2'nin
# daha yuksek olan degeri (4.8.10011.0) BURADA YOKTUR: istemciler kapsam disidir.
$hedef481 = [version]"4.8.9366.0"
$hedef4 = switch ($netVer) {
    "4.8.1" { $hedef481 }
    "4.8"   { [version]"4.8.4813.0" }
    "4.7.2" { [version]"4.7.4152.0" }
    "4.6.2-4.7.1" { [version]"4.7.4152.0" }
    default { $null }
}
$net4Patched = $dll4Var -and $hedef4 -and ($dll4Ver -ge $hedef4)
# 64-bit ve 32-bit kopyalar AYRISMIS: biri yamali, digeri degil (yarim uygulanmis guncelleme).
# ZAFIYETLI DENMEZ: paket zaten kayitli oldugu icin DISM yeniden kurulumu kabul etmez
# (0x800F081E) ve sunucu her turda kurulum listesine geri gelirdi. GUNCEL de denmez:
# 32-bit uygulama havuzlari gercekten eski DLL'i yukler. Elle mudahale gerekir.
$net4Karisik = $net4Installed -and $hedef4 -and ($dll4EnYuksek -ge $hedef4) -and ($dll4Ver -lt $hedef4)

# --- .NET 3.5 yama seviyesi: 64-bit, 32-bit VE GAC kopyalarinin tamami ---
$net35Kopya = Topla-SystemWebSurumleri -CerceveKlasoru "v2.0.50727" `
    -GacDeseni "$env:windir\assembly\GAC_*\System.Web\*\System.Web.dll"
# GAC'ta kalmis artik kopya ".NET 3.5 kurulu" sayilmaz: yalniz Framework klasoru belirler
$net35Installed = @($net35Kopya.Cerceve).Count -gt 0
$dll2Ver = if ($net35Installed) { @($net35Kopya.Cerceve | Sort-Object)[0] } else { [version]"0.0.0.0" }
$dll2EnYuksek = if ($net35Installed) { @($net35Kopya.Cerceve | Sort-Object)[-1] } else { [version]"0.0.0.0" }
$dll2GacEnDusuk = if ($net35Installed -and @($net35Kopya.Gac).Count -gt 0) { @($net35Kopya.Gac | Sort-Object)[0] } else { $null }
$dll2Okunamadi = $net35Kopya.CerceveOkunamadi
$dll2GacOkunamadi = $net35Kopya.GacOkunamadi
# KAYNAKLAR (11-12 Aralik 2026'da dogrulandi; her dalgada tekrar tartisilmasin diye burada):
#   https://ccb.belgium.be/advisories/warning-critical-vulnerabilities-microsoft-iis-aspnet-and-httpsys-patch-immediately
#     -> yamali System.Web.dll surumleri: 4.8.4813.0, 4.8.9366.0, 4.8.10011.0, 4.7.4152.0,
#        2.0.50727.8990, 2.0.50727.9077, 2.0.50727.9192 (3.5 tarafinda BU UC deger disinda yok)
#   https://kudelskisecurity.com/research/nemesiis  -> KB5137289 (2.0.50727.9077), KB5134786 (2.0.50727.8990)
#   https://mondoo.com/vulnerability-intelligence/vulnerability/KB5137282 -> Server 2025: 2.0.50727.9192 + 4.8.9366.0
#   https://cycode.com/blog/nemesiis-cve-2026-142748/ ve https://nemesiis.org/ -> ayni degerleri dogruluyor
#   Not: 4.8.10011.0 yalniz Windows 11 26H2 icindir (istemci) -> bu script kapsaminda degil.
#
# .NET 3.5 (v2.0.50727) hedef surumleri. Microsoft'un CVE-2026-142748 icin bildirdigi
# yamali System.Web.dll surumleri yalniz UC tanedir: 8990, 9077 ve 9192.
# Eslenmeyen build icin TAHMIN YAPILMAZ ($null -> BILINMIYOR, fail-closed).
$hedef35 = switch ($build) {
    14393 { [version]"2.0.50727.8990" }   # Server 2016 (KB5134786)
    17763 { [version]"2.0.50727.9077" }   # Server 2019 (KB5137289/90)
    20348 { [version]"2.0.50727.9192" }   # Server 2022 (KB5137284/87)
    26100 { [version]"2.0.50727.9192" }   # Server 2025 (KB5137282)
    default { $null }
}
$net35Eslenmedi = $net35Installed -and ($null -eq $hedef35)
$net35Patched = ($null -ne $hedef35) -and ($dll2Ver -ge $hedef35)
$net35Karisik = $net35Installed -and $hedef35 -and ($dll2EnYuksek -ge $hedef35) -and ($dll2Ver -lt $hedef35)

# --- Calisan w3wp.exe isci sureclerinin YUKLEDIGI System.Web.dll surumu ---
# NEDEN: diskteki dosya yamali olsa bile, calisan isci surecler ESKI DLL'i bellekte
# tutmaya devam eder; sunucu yeniden baslatilana (veya havuz geri donene) kadar yama
# DEVREDE DEGILDIR. Bu kontrol o durumu dogrudan olcer, dolayli reboot kaydina bakmadan.
# Okunamazsa karar DEGISTIRILMEZ (bekleyen reboot kaydi zaten ayrica kontrol ediliyor).
$w3wpEskiSurum = $false
# Yalniz GERCEK hatalar sayilir. "w3wp yok" (bos IIS, havuzlar uyku modunda) ve "havuzda
# ASP.NET hic yuklu degil" (statik icerik) normal hallerdir; bunlar hata sayilirsa her
# sunucunun raporuna gereksiz "kontrol eksik kaldi" notu duserdi.
$w3wpHata = 0
$isciler = @()
try {
    $isciler = @(Get-Process -Name w3wp -ErrorAction Stop)
} catch [Microsoft.PowerShell.Commands.ProcessCommandException] {
    # Surec bulunamadi: normal hal, sayilmaz
    $isciler = @()
} catch {
    # Surec listesi gercekten okunamadi (yetki/WMI): kontrol eksik kaldi
    $isciler = @(); $w3wpHata++
}
try {
    foreach ($isci in $isciler) {
        # Her surec AYRI try icinde: biri okunamazsa (havuz kapandi, 32/64-bit uyumsuzlugu,
        # yetki) digerleri atlanmasin. ".Modules" sonlandirici olmayan hata da verebildigi
        # icin -ErrorAction Stop ile acikca yakalanir.
        # NOT: "$isci.Modules" bir OZELLIK erisimidir, -ErrorAction alamaz. Modul listesi
        # cmdlet bicimiyle alinir ki hata yakalanabilsin (Get-Process -Module -ErrorAction Stop).
        try {
            # FileName suzgeci: yalniz Windows klasoru altindan (Framework, GAC, NativeImages)
            # yuklenen kopya dikkate alinir. Uygulamanin bin klasorunden yuklenmis bir kopya
            # yama ile DEGISMEZ; sayilirsa sunucu her turda sonsuz reboot listesine girerdi.
            $moduller = @(Get-Process -Id $isci.Id -Module -ErrorAction Stop |
                Where-Object { ($_.ModuleName -eq "System.Web.dll" -or $_.ModuleName -eq "System.Web.ni.dll") -and
                               $_.FileName -like "$env:windir\*" })
        } catch { $w3wpHata++; continue }
        foreach ($modul in $moduller) {
            $mv = $null
            # Bos catch OLMAZ: surum okunamazsa o modul eski olabilir, kontrol eksik kalmistir.
            try { $mv = [version](($modul.FileVersionInfo.FileVersion.Trim() -split '\s+')[0]) } catch { $w3wpHata++ }
            if ($mv) {
                # 2.0 serisi 3.5 hedefi ile, digerleri 4.x hedefi ile karsilastirilir.
                # NGEN'li sunucularda yuklu modul System.Web.ni.dll'dir; surum bilgisi IL ile aynidir.
                $karsilastir = if ($mv.Major -eq 2) { $hedef35 } else { $hedef4 }
                if ($karsilastir -and $mv -lt $karsilastir) { $w3wpEskiSurum = $true }
            }
        }
    }
} catch { $w3wpHata++ }

# --- NemesIIS: build ve .NET surumune gore ilgili KB (bu CVE'de KB hem build hem .NET surumune bagli) ---
# KAPSAM: yalniz sunucu build'leri. Windows 10'a OZEL KB5137285 / KB5137288 tabloda YOKTUR.
# KB5137282 hem Server 2025 hem Windows 11 24H2/25H2 icin AYNI pakettir (ortak KB, kalir).
$nemesisKB = switch ($build) {
    26100 { "KB5137282" }                                                              # Server 2025
    20348 { if ($netVer -eq "4.8.1") { "KB5137284" } else { "KB5137287" } }             # Server 2022
    17763 { if ($netVer -eq "4.8") { "KB5137289" } else { "KB5137290" } }               # Server 2019
    14393 { if ($netVer -eq "4.8") { "KB5137295" } else { "KB5134786" } }               # Server 2016
    default { $null }
}

# --- NemesIIS zafiyet karari ve KB metni ---
# Hedef surumu bilinmeyen 3.5 kurulumu ZAFIYETLI sayilmaz; asagida BILINMIYOR'a dusurulur.
# Ayrismis kopya hali ZAFIYETLI sayilmaz (kurulum basarisiz olurdu); asagida ayri dala duser.
$nemesisZafiyet = ($net4Installed -and -not $net4Patched -and -not $net4Karisik) -or
                  ($net35Installed -and ($null -ne $hedef35) -and -not $net35Patched -and -not $net35Karisik)
if ($nemesisZafiyet -and $nemesisKB) {
    # Olculebilen taraflardan biri (4.x veya 3.5) acik ve KB biliniyor: aksiyon alinabilir.
    # .NET 4 surumu eslenmese bile 3.5 zafiyeti bu dala girer, kurulum menusunde gorunur.
    $nemesisDurum = "ZAFIYETLI"
    # Durum metni "ZAFIYETLI" olarak kalir (kurulum mantigi bu metni birebir karsilastirir);
    # eslenmeyen .NET 4 bilgisi KB sutununda korunur, cunku o halde KB secimi dogrulanmalidir.
    $nemesisKBMetni = if ($net4Eslenmedi) { "$nemesisKB (.NET 4 surumu eslenmedi, KB dogrulayin)" } else { $nemesisKB }
} elseif ($net4Eslenmedi) {
    # Kurulu .NET 4 surumu tanimlanamadi (4.6.1 ve alti) ve 3.5 tarafi acik degil: karar verilemez
    $nemesisDurum = "BILINMIYOR (.NET 4 surumu eslenmedi)"
    $nemesisKBMetni = "-"
} elseif (-not $nemesisKB) {
    # Build hic eslenmedi: zafiyet olsa bile kurulacak KB bilinmiyor (once bu soylenir)
    $nemesisDurum = "BILINMIYOR (build eslenmedi)"
    $nemesisKBMetni = "-"
} elseif ($net35Eslenmedi) {
    # .NET 3.5 kurulu ama bu build icin yamali hedef surum bilinmiyor: karar verilemez
    $nemesisDurum = "BILINMIYOR (.NET 3.5 hedef surumu bilinmiyor)"
    $nemesisKBMetni = "-"
} elseif ($dll4Okunamadi -gt 0 -or $dll2Okunamadi -gt 0) {
    # Bir System.Web.dll kopyasi okunamadi (kilit/ACL). Okunmayan kopya eski olabilir:
    # olculmemis bir seye GUNCEL denmez.
    # SIRA ONEMLI: bu dal ".NET bulunamadi" dalindan ONCE gelir. Dosya var ama okunamiyorsa
    # o taraf "kurulu degil" gorunur; asagidaki dal IKI tarafin da bos olmasini bekledigi icin
    # digeri yamaliysa hicbir dal calismaz ve sunucu yanlislikla GUNCEL yazilirdi.
    $nemesisDurum = "BILINMIYOR (System.Web.dll kopyasi okunamadi)"
    $nemesisKBMetni = "-"
} elseif (-not $net4Installed -and -not $net35Installed) {
    # HICBIR SEY OLCULEMEDI: System.Web.dll ne 4.x ne 2.0 tarafinda bulundu
    # (dosya yok veya .NET kaldirilmis). Olcum yoksa GUNCEL denmez.
    $nemesisDurum = "BILINMIYOR (.NET bulunamadi)"
    $nemesisKBMetni = "-"
} elseif ($net4Karisik -or $net35Karisik) {
    # 64-bit kopya yamali ama 32-bit kopya (veya tersi) eski. Ne GUNCEL ne kurulum listesi:
    # paket kayitli oldugu icin kurulum reddedilir, 32-bit havuzlar ise hala risk altinda.
    $ayrisanlar = @()
    if ($net4Karisik)  { $ayrisanlar += ".NET 4: $dll4Ver / $dll4EnYuksek" }
    if ($net35Karisik) { $ayrisanlar += ".NET 3.5: $dll2Ver / $dll2EnYuksek" }
    $nemesisDurum = "BILINMIYOR (32-bit ve 64-bit kopyalar ayrismis)"
    $nemesisKBMetni = "$nemesisKB (en dusuk/en yuksek -> $($ayrisanlar -join '; ') - elle inceleyin)"
} elseif (($dll4GacEnDusuk -and $hedef4 -and $dll4GacEnDusuk -lt $hedef4) -or
          ($dll2GacEnDusuk -and $hedef35 -and $dll2GacEnDusuk -lt $hedef35)) {
    # Framework kopyalari yamali ama GAC'taki kopya daha dusuk. ZAFIYETLI DENMEZ: paket
    # zaten kurulu oldugu icin DISM bunu kabul etmez ve sunucu her turda listeye geri gelirdi.
    # GUNCEL de denmez: hangi kopyanin yuklendigi burada belirlenemez. Elle incelenmeli.
    # Yalniz hedefin ALTINDA kalan kopya yazilir: ikisi birlestirilirse sorunsuz kopya da
    # "dusuk" gibi gorunurdu.
    $gacDusukler = @()
    if ($dll4GacEnDusuk -and $hedef4 -and $dll4GacEnDusuk -lt $hedef4) { $gacDusukler += "$dll4GacEnDusuk" }
    if ($dll2GacEnDusuk -and $hedef35 -and $dll2GacEnDusuk -lt $hedef35) { $gacDusukler += "$dll2GacEnDusuk" }
    $gacMetni = $gacDusukler -join ", "
    $nemesisDurum = "BILINMIYOR (GAC kopyasi eski)"
    $nemesisKBMetni = "$nemesisKB (Framework kopyalari yamali, GAC kopyasi dusuk: $gacMetni)"
} elseif ($w3wpEskiSurum) {
    # Diskteki tum kopyalar yamali ama CALISAN bir isci hala eski System.Web.dll'i yuklu
    # tutuyor: yama devrede degil. Uygulama havuzunun geri donmesi (recycle) genelde yeter;
    # sunucuyu yeniden baslatmak da ayni sonucu verir. Yeni tarama ile dogrulanmali.
    $nemesisDurum = "KURULDU (reboot bekliyor)"
    $nemesisKBMetni = "$nemesisKB (Yuklu; isci surecte eski surum - app pool recycle yeterli olabilir)"
} else {
    $nemesisDurum = "GUNCEL"
    # Guncel karari Framework kopyalarinin (64-bit + 32-bit) en dusugune dayanir; GAC kopyasi
    # dusukse yukaridaki dal devreye girer. Isci surec kontrolu yapilabildiyse ayrica dogrulanir.
    # Hangi KB'nin yuklu oldugunu Get-HotFix ile dogrulamak yavas oldugu icin yapilmaz.
    # Isci sureclerden BIRI bile okunamadiysa (havuz kapandi, 32/64-bit uyumsuzlugu, yetki)
    # o sureste eski DLL olabilir. GAC kopyasi okunamadiysa da hangi kopyanin yuklendigi
    # tam dogrulanamamistir. Ikisi de rapora yazilir: "Yuklu" cekincesiz birakilmaz.
    $eksikKontroller = @()
    if ($w3wpHata -gt 0) { $eksikKontroller += "isci surec" }
    if (($dll4GacOkunamadi + $dll2GacOkunamadi) -gt 0) { $eksikKontroller += "GAC kopyasi" }
    $nemesisKBMetni = if ($eksikKontroller.Count -gt 0) {
        "$nemesisKB (Yuklu; $($eksikKontroller -join ' ve ') kontrolu eksik kaldi)"
    } else { "$nemesisKB (Yuklu)" }
}

# --- CVE-2026-105519: Windows build -> KB ve yamali UBR eslemesi ---
# Bu CVE'de KB .NET surumune bagli DEGIL; yalniz Windows build belirler.
# KAPSAM: yalniz SUNUCU build'leri. Istemciye OZEL KB'ler (Windows 10 KB5143583,
# Windows 11 KB5143579 / KB5143578) bilerek tabloda YOKTUR; istemciler zaten yukarida
# kapsam disi birakiliyor. Eslesmeyen build icin karar verilmez (BILINMIYOR, fail-closed).
# BILEREK DISARIDA: 19044, 19045 (Win10), 26200, 26300, 28000 (Win11). Bunlar istemci
# build'leridir; "eksik" sanilip geri EKLENMEMELIDIR.
$oobKB = $null; $oobUBR = 0; $oobHotKB = $null; $oobHotUBR = 0
switch ($build) {
    14393 { $oobKB = "KB5143581"; $oobUBR = 9784 }   # Server 2016 (ESU)
    17763 { $oobKB = "KB5143582"; $oobUBR = 9625 }   # Server 2019
    20348 { $oobKB = "KB5143584"; $oobUBR = 6019 }   # Server 2022
    # Server 2025. Hedef UBR yanlis/DUSUK olursa sunucu GUNCEL gorunur; yanlis YUKSEK deger
    # zararsizdir (ZAFIYETLI yazar). Hotpatch kurulu sistemlerde UBR daha dusuktur.
    26100 { $oobKB = "KB5143580"; $oobUBR = 34034; $oobHotKB = "KB5143588"; $oobHotUBR = 33922 }
}

# --- CVE-2026-105519 karari: UBR >= hedef ise guncel; hotpatch ayri degerlendirilir; KB yuklu ama UBR dusukse reboot bekliyor ---
if (-not $oobKB) {
    $oobDurum = "BILINMIYOR (build eslenmedi)"
    $oobKBMetni = "-"
} else {
    # Server 2016 ESU urun ailesinde: ESU abonesi degilse paket uygulanmaz, raporda belirtilir
    $oobKBMetni = if ($build -eq 14393) { "$oobKB (ESU)" } else { $oobKB }
    if ($ubr -ge $oobUBR) {
        $oobDurum = "GUNCEL"; $oobKBMetni = "$oobKBMetni (Yuklu)"
    } elseif ($oobHotKB -and ((Get-YukluKB) -contains $oobHotKB) -and ($ubr -ge $oobHotUBR)) {
        # Hotpatch sunucularda UBR daha dusuktur; KB varligi ile birlikte dogrulanir
        $oobDurum = "GUNCEL"; $oobKBMetni = "$oobHotKB (Hotpatch, Yuklu)"
    } elseif ((Get-YukluKB) -contains $oobKB) {
        # Paket kurulu ama UBR henuz yukselmemis: yama devrede degil, zafiyetli sayilir (fail-closed)
        $oobDurum = "KURULDU (reboot bekliyor)"; $oobKBMetni = "$oobKBMetni (Yuklu)"
    } else {
        $oobDurum = "ZAFIYETLI"
    }
}

# --- Iki durumdan tek genel durum (Excel'de tek sutundan filtrelemek icin) ---
# Not: bu sira ana scriptteki Get-GenelDurum ile birebir ayni olmalidir (beyaz liste dahil).
$gecerliDesenler = @("GUNCEL", "ZAFIYETLI", "ERISILEMEDI", "KAPSAM DISI*", "BILINMIYOR*", "KURULDU*", "DOGRULANMADI*")
foreach ($ad in @("nemesisDurum", "oobDurum")) {
    $deger = (Get-Variable -Name $ad -ValueOnly)
    $tanindi = $false
    foreach ($desen in $gecerliDesenler) { if ($deger -like $desen) { $tanindi = $true; break } }
    if (-not $tanindi) { Set-Variable -Name $ad -Value "BILINMIYOR (durum okunamadi)" }
}
$parcalar = @()
$zafiyetler = @()
if ($nemesisDurum -eq "ZAFIYETLI") { $zafiyetler += "NemesIIS" }
if ($oobDurum -eq "ZAFIYETLI") { $zafiyetler += "105519" }
if ($zafiyetler.Count -eq 2) { $parcalar += "2 ZAFIYET" }
elseif ($zafiyetler.Count -eq 1) { $parcalar += "1 ZAFIYET ($($zafiyetler[0]))" }
if ($nemesisDurum -like "*BILINMIYOR*" -or $oobDurum -like "*BILINMIYOR*") { $parcalar += "KONTROL EDILEMEDI" }
# Not: sunucudaki bekleyen sistem reboot'u genel duruma KATILMAZ; yamayla ilgisi yoktur.
if ($nemesisDurum -like "KURULDU*" -or $oobDurum -like "KURULDU*") { $parcalar += "REBOOT BEKLIYOR" }
if ($parcalar.Count -gt 0) { $genelDurum = ($parcalar -join " + ") }
else { $genelDurum = "GUNCEL" }

# --- Sonucu JSON olarak yaz ---
} catch {
    $analizHatasi = "Analiz hatasi: " + ($_.Exception.Message -replace "[\r\n]+", " ")
}

# --- Hata olduysa: olculemeyen her sey BILINMIYOR, sebep Erisim alaninda ---
if ($analizHatasi) {
    $nemesisDurum = "BILINMIYOR (analiz hatasi)"; $nemesisKBMetni = "-"
    $oobDurum = "BILINMIYOR (analiz hatasi)"; $oobKBMetni = "-"
    $genelDurum = "KONTROL EDILEMEDI"
    if (-not $build) { $build = "-" }
    if (-not $caption) { $caption = "-" }
    if (-not $osBuildTam) { $osBuildTam = "-" }
    if (-not $arch) { $arch = "-" }
    if (-not $rebootMetni) { $rebootMetni = "-" }
}

[PSCustomObject]@{
    Sunucu = $env:COMPUTERNAME
    Erisim = if ($analizHatasi) { $analizHatasi } else { "OK (445)" }
    IIS_Kurulu = $true
    IsletimSistemi = "$caption ($build)"; OS_Build = $osBuildTam; Mimari = $arch
    # "Yok" ile "Okunamadi" AYRI: dosya var ama surumu okunamadiysa rapor "Yok" derse
    # operator .NET kaldirilmis sanir ve BILINMIYOR durumunun sebebi gorunmez olur.
    DotNet4 = if (-not $dll4Var) { if ($dll4Okunamadi -gt 0) { "Okunamadi ($dll4Okunamadi kopya)" } else { "Yok" } }
              elseif ($dll4Ver -ne $dll4EnYuksek) { "$dll4Ver (en dusuk; 64-bit ve 32-bit kopyalar farkli)" } else { "$dll4Ver" }
    DotNet35 = if (-not $net35Installed) { if ($dll2Okunamadi -gt 0) { "Okunamadi ($dll2Okunamadi kopya)" } else { "Yok" } }
               elseif ($dll2Ver -ne $dll2EnYuksek) { "$dll2Ver (en dusuk; 64-bit ve 32-bit kopyalar farkli)" } else { "$dll2Ver" }
    NemesIIS_KB = $nemesisKBMetni; NemesIIS_Durum = $nemesisDurum
    CVE105519_KB = $oobKBMetni; CVE105519_Durum = $oobDurum
    Genel_Durum = $genelDurum; Sistem_Reboot = $rebootMetni
} | ConvertTo-Json | Out-File "$outFile.tmp" -Encoding UTF8
# Atomik yayin: yerel taraf dosyayi olustugu an okudugu icin yarim dosya gormemeli
Move-Item "$outFile.tmp" $outFile -Force
'@

# --- Fonksiyon: LOKAL modda analiz kodunu bu makinede calistirir ---
# Onemli: kod & ile ayni oturumda calistirilmaz. Analiz kodunda "exit" var (IIS yoksa cikiyor);
# ayni oturumda calissa ANA SCRIPT kapanir ve rapor hic yazilmazdi. Bu yuzden ayri surec kullanilir.
function Invoke-LokalAnaliz {
    param([string]$AnalizKodu)
    $yerelPs1 = "C:\Windows\Temp\DotNet_Kontrol_Check.ps1"
    $yerelJson = "C:\Windows\Temp\DotNet_Kontrol_Sonuc.json"
    # Eski sonuc silinemezse durulur: onceki calismanin sonucu bu turun sonucu sanilmasin
    if (Test-Path $yerelJson) { Remove-Item $yerelJson -Force -ErrorAction Stop }
    Set-Content -Path $yerelPs1 -Value $AnalizKodu -Encoding UTF8 -Force -ErrorAction Stop
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $yerelPs1 | Out-Null
    if (-not (Test-Path $yerelJson)) { throw "Yerel analiz cikti uretmedi (beklenen dosya: $yerelJson)" }
    $res = Get-Content -Path $yerelJson -Raw | ConvertFrom-Json
    Remove-Item $yerelPs1, $yerelJson -Force -ErrorAction SilentlyContinue
    # Erisim sutunu: lokal modda 445 kullanilmadigi belli olsun
    $res | Add-Member -NotePropertyName Erisim -NotePropertyValue "LOKAL" -Force
    return $res
}

# --- Fonksiyon: raporu CSV olarak yazar (iki mod ayni sutun duzenini kullanir) ---
function Export-Rapor {
    param($Sonuclar, [string]$Yol, [switch]$Sessiz)
    # Atomik yazim: once .tmp dosyasina yazilir, sonra adi degistirilir. Boylece yazim aninda
    # konsol kapanirsa YARIM bir CSV kalmaz; eski dosya ya tam eskisi ya tam yenisi olur.
    $gecici = "$Yol.tmp"
    try {
        $Sonuclar | Select-Object $cikisSutunlari | Export-Csv -Path $gecici -NoTypeInformation -Encoding UTF8 -Force -ErrorAction Stop
        Move-Item -Path $gecici -Destination $Yol -Force -ErrorAction Stop
        return $true
    }
    catch {
        Remove-Item $gecici -Force -ErrorAction SilentlyContinue
        # Ara yazimlarda ekrani kirletmemek icin mesaj bastirilabilir (her 10 sunucuda tekrarlanmasin)
        if ($Sessiz) { return $false }
        $mesaj = "[!] Rapor yazilamadi (dosya Excel'de acik veya salt okunur olabilir): $Yol"
        Write-Host $mesaj -ForegroundColor Red
        # Kurulum sirasinda olursa kurulum loguna da gecsin (log dosyasi henuz tanimli olmayabilir)
        if ($script:logYolu) { Add-Content -Path $script:logYolu -Value "$(Get-Date -Format 'HH:mm:ss') - $mesaj" -ErrorAction SilentlyContinue }
        return $false
    }
}

# --- Yardimci: dosyanin GERCEK uzunlugunu okur ---
# DISM log dosyasini acik tuttugu icin dizin girdisindeki boyut/tarih (Get-Item) bayat kalabilir,
# ozellikle SMB uzerinden. Dosyayi paylasimli acmak guncel uzunlugu verir. Hata halinde -1 doner.
function Get-DosyaUzunlugu {
    param([string]$Yol)
    try {
        $fs = [System.IO.File]::Open($Yol, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try { return $fs.Length } finally { $fs.Close() }
    } catch { return -1 }
}

# --- Yardimci: dosya baska bir islem tarafindan ACIK tutuluyor mu? ---
# Zaman damgasi ve boyut SMB uzerinde bayat kalabilir; dosyayi PAYLASIMSIZ acmayi denemek
# kesin sonuc verir: acilamiyorsa baska bir islem (DISM/TrustedInstaller) kullaniyordur.
function Test-DosyaKilitli {
    param([string]$Yol)
    if (-not (Test-Path $Yol)) { return $false }
    try {
        $fs = [System.IO.File]::Open($Yol, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        $fs.Close()
        return $false
    } catch { return $true }
}

# --- Yardimci: kurulumun ILERLEDIGINI olcer ---
# DISM is yukunu CBS'e (TrustedInstaller) devreder; asil ilerleme C:\Windows\Logs\CBS\CBS.log'da gorunur.
# DIKKAT: baska bir islem tarafindan ACIK tutulan dosyanin BOYUTU, SMB uzerinden bayat kalabilir
# (canli testte 69 MB'ta donmus gorundu, oysa icerik tazeydi). Bu yuzden boyut degil ICERIGIN SONU okunur:
# son satir degisiyorsa kurulum ilerliyordur. Okunamazsa bos metin doner.
function Get-IlerlemeImzasi {
    param([string]$CbsLog, [string]$DismLog)
    foreach ($yol in @($CbsLog, $DismLog)) {
        try {
            $fs = [System.IO.File]::Open($yol, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                if ($fs.Length -gt 0) {
                    $okunacak = [int][Math]::Min(4096, $fs.Length)
                    [void]$fs.Seek(-$okunacak, [System.IO.SeekOrigin]::End)
                    $tampon = New-Object byte[] $okunacak
                    $okunan = $fs.Read($tampon, 0, $okunacak)
                    if ($okunan -gt 0) {
                        $metin = [System.Text.Encoding]::UTF8.GetString($tampon, 0, $okunan)
                        $satirlar = @($metin -split "`r?`n" | Where-Object { $_.Trim() })
                        if ($satirlar.Count -gt 0) { return $satirlar[-1] }
                    }
                }
            } finally { $fs.Close() }
        } catch { }   # bilerek bos: log okunamazsa imza "" doner, ilerleme yok sayilir ve
                      # karar zaman asimi mantigina birakilir (fail-closed)
    }
    return ""
}

# --- Yardimci: log satirindaki saati cikarir (ekranda "son log 16:37:26" yazmak icin) ---
function Get-LogSaati {
    param([string]$Satir)
    if ($Satir -match '(\d{2}:\d{2}:\d{2})') { return $Matches[1] }
    return ""
}

# --- Kurulum fonksiyonu paralel bir iste mi calisiyor? ---
# Paralel iste ilerleme satirlari yazilmaz (ana akis tek elden yazar); ana akista yazilir.
$paralelIs = $false

# --- Fonksiyon: sureyi okunur metne cevirir (tum zaman ciktilari ayni bicimi kullanir) ---
function Format-Sure {
    param([TimeSpan]$Sure)
    if ($Sure.TotalHours -ge 1) { return "$([int][math]::Floor($Sure.TotalHours)) sa $($Sure.Minutes) dk $($Sure.Seconds) sn" }
    if ($Sure.TotalMinutes -ge 1) { return "$([int][math]::Floor($Sure.TotalMinutes)) dk $($Sure.Seconds) sn" }
    return "$([int]$Sure.TotalSeconds) sn"
}

# --- Fonksiyon: deger metnine gore renk secer (tum ekran ciktilari ayni kurali kullanir) ---
# Kotu durum once bakilir: "1 ZAFIYET (105519) + REBOOT BEKLIYOR" kirmizi olmali, sari degil.
function Get-DurumRengi {
    param([string]$Deger)
    if ($Deger -match 'ZAFIYET|ERISILEMEDI') { return "Red" }
    if ($Deger -match 'REBOOT|KURULDU|DOGRULANMADI|YENIDEN TARAYIN|BILINMIYOR|KONTROL EDILEMEDI') { return "Yellow" }
    if ($Deger -match 'KAPSAM DISI') { return "DarkGray" }
    if ($Deger -match 'GUNCEL') { return "Green" }
    return "Gray"
}

# --- Fonksiyon: tek sunucunun detayini renkli yazar (LOKAL modda kullanilir) ---
# Format-List renk destekledigi icin degil, DESTEKLEMEDIGI icin elle yazilir:
# zafiyetli satirlar kirmizi, guncel satirlar yesil gorunsun.
function Write-SunucuDetay {
    param($Satir)
    # Sira CSV raporuyla aynidir (once sonuc, sonra envanter); etiketler ayni ama kisaltilmis:
    # ekranda tarih tekrar edilmez, CSV basliklarinda zafiyet tarihi de yer alir.
    $alanlar = @(
        @{ Ad = "Sunucu";                 Deger = "$($Satir.Sunucu)";          Renk = "White" }
        @{ Ad = "Genel Durum";            Deger = "$($Satir.Genel_Durum)";     Renk = (Get-DurumRengi "$($Satir.Genel_Durum)") }
        @{ Ad = "NemesIIS Durum";         Deger = "$($Satir.NemesIIS_Durum)";  Renk = (Get-DurumRengi "$($Satir.NemesIIS_Durum)") }
        @{ Ad = "NemesIIS KB";            Deger = "$($Satir.NemesIIS_KB)";     Renk = "Gray" }
        @{ Ad = "CVE-2026-105519 Durum";  Deger = "$($Satir.CVE105519_Durum)"; Renk = (Get-DurumRengi "$($Satir.CVE105519_Durum)") }
        @{ Ad = "CVE-2026-105519 KB";     Deger = "$($Satir.CVE105519_KB)";    Renk = "Gray" }
        @{ Ad = "Sistem Yeniden Baslatma Bekliyor"; Deger = "$($Satir.Sistem_Reboot)"; Renk = $(if ("$($Satir.Sistem_Reboot)" -like "VAR*") { "Yellow" } else { "Gray" }) }
        @{ Ad = "Erisim";                 Deger = "$($Satir.Erisim)";          Renk = "Gray" }
        @{ Ad = "IIS Kurulu";             Deger = "$($Satir.IIS_Kurulu)";      Renk = "Gray" }
        @{ Ad = "Isletim Sistemi";        Deger = "$($Satir.IsletimSistemi)";  Renk = "Gray" }
        @{ Ad = "OS Build";               Deger = "$($Satir.OS_Build)";        Renk = "Gray" }
        @{ Ad = "Mimari";                 Deger = "$($Satir.Mimari)";          Renk = "Gray" }
        @{ Ad = "DotNet4";                Deger = "$($Satir.DotNet4)";         Renk = "Gray" }
        @{ Ad = "DotNet35";               Deger = "$($Satir.DotNet35)";        Renk = "Gray" }
    )
    Write-Host ""
    foreach ($alan in $alanlar) {
        Write-Host ("  {0,-34}: " -f $alan.Ad) -NoNewline -ForegroundColor DarkGray
        Write-Host $alan.Deger -ForegroundColor $alan.Renk
    }
    Write-Host ""
}

# --- Fonksiyon: ekrana tarama ozetini yazar (iki mod ayni) ---
# Tasarim kurallari:
#   1) Sayisi SIFIR olan satir HIC yazilmaz (bos bilgi ekrani doldurmasin).
#   2) Renk kategoriye degil DURUMA gore: zafiyet/erisim hatasi kirmizi, bekleyen is sari,
#      kapsam disi gri, guncel yesil. Sifir deger kirmizi gosterilmez.
#   3) Once sayi, sonra aciklama: goz soldan tarayinca onemli rakami hemen gorsun.
function Write-Ozet {
    param($Sonuclar)
    $toplam = @($Sonuclar).Count
    $sayNemesis    = @($Sonuclar | Where-Object { $_.NemesIIS_Durum -eq "ZAFIYETLI" }).Count
    $sayOob        = @($Sonuclar | Where-Object { $_.CVE105519_Durum -eq "ZAFIYETLI" }).Count
    $sayIkisi      = @($Sonuclar | Where-Object { $_.Genel_Durum -like "2 ZAFIYET*" }).Count
    $sayReboot     = @($Sonuclar | Where-Object { $_.Genel_Durum -like "*REBOOT BEKLIYOR*" }).Count
    $sayYenidenTara= @($Sonuclar | Where-Object { $_.Genel_Durum -like "*YENIDEN TARAYIN*" }).Count
    # "BILINMIYOR*" da sayilir: aksi halde durumu okunamayan satir hicbir ozet satirina girmez
    # ve ekranda yanlislikla "Aksiyon gerektiren sunucu yok." yazilabilirdi.
    $sayBilinmiyor = @($Sonuclar | Where-Object { $_.Genel_Durum -like "*KONTROL EDILEMEDI*" -or $_.Genel_Durum -like "BILINMIYOR*" }).Count
    $sayErisim     = @($Sonuclar | Where-Object { $_.Genel_Durum -eq "ERISILEMEDI" }).Count
    $sayKapsamDisi = @($Sonuclar | Where-Object { $_.Genel_Durum -like "*KAPSAM DISI*" }).Count
    # Bilgi satiri yalniz "REBOOT BEKLIYOR" satirinda GORUNMEYEN sunuculari sayar (ayni sunucu iki kez yazilmasin)
    $saySistemReboot = @($Sonuclar | Where-Object { "$($_.Sistem_Reboot)" -like "VAR*" -and $_.Genel_Durum -notlike "*REBOOT BEKLIYOR*" }).Count
    $sayGuncel     = @($Sonuclar | Where-Object { $_.Genel_Durum -eq "GUNCEL" }).Count

    Write-Host ""
    Write-Host "===== TARAMA OZETI ($toplam sunucu) =====" -ForegroundColor Cyan

    # Satir listesi; asagida yalniz sayisi sifirdan buyuk olanlar yazilir
    $satirlar = @(
        @{ Sayi = $sayNemesis;     Renk = "Red";      Metin = "ZAFIYETLI         NemesIIS / CVE-2026-142748 ($nemesIISTarihi)" }
        @{ Sayi = $sayOob;         Renk = "Red";      Metin = "ZAFIYETLI         CVE-2026-105519 ($oobTarihi)" }
        @{ Sayi = $sayIkisi;       Renk = "Red";      Metin = "ZAFIYETLI         her iki zafiyet birlikte" }
        @{ Sayi = $sayErisim;      Renk = "Red";      Metin = "ERISILEMEDI       sunucuya ulasilamadi, durum bilinmiyor" }
        @{ Sayi = $sayReboot;      Renk = "Yellow";   Metin = "REBOOT BEKLIYOR   yama kurulu ama devrede degil" }
        @{ Sayi = $sayYenidenTara; Renk = "Yellow";   Metin = "YENIDEN TARAYIN   reboot planlandi ya da kurulum dogrulanmadi; yeni tarama gerekli" }
        @{ Sayi = $sayBilinmiyor;  Renk = "Yellow";   Metin = "KONTROL EDILEMEDI karar verilemedi (olcum yapilamadi veya durum okunamadi)" }
        @{ Sayi = $saySistemReboot; Renk = "DarkGray"; Metin = "bilgi: sunucuda bekleyen yeniden baslatma var (kurulumu engelleyebilir)" }
        @{ Sayi = $sayKapsamDisi;  Renk = "DarkGray"; Metin = "KAPSAM DISI       IIS yok veya istemci isletim sistemi (islem yapilmaz)" }
        @{ Sayi = $sayGuncel;      Renk = "Green";    Metin = "GUNCEL            iki zafiyet icin de yamali" }
    )

    $yazilanProblem = 0
    foreach ($satir in $satirlar) {
        if ($satir.Sayi -gt 0) {
            Write-Host ("  {0,4} sunucu   {1}" -f $satir.Sayi, $satir.Metin) -ForegroundColor $satir.Renk
            if ($satir.Renk -eq "Red" -or $satir.Renk -eq "Yellow") { $yazilanProblem++ }
        }
    }

    # Hic problem satiri yoksa tek cumlelik olumlu sonuc
    if ($yazilanProblem -eq 0) {
        Write-Host "  Aksiyon gerektiren sunucu yok." -ForegroundColor Green
    }
    # Ortusme notu yalniz gercekten ortusme mumkunse yazilir
    if (($sayNemesis -gt 0 -and $sayOob -gt 0) -or ($sayReboot -gt 0 -and ($sayNemesis -gt 0 -or $sayOob -gt 0)) -or ($saySistemReboot -gt 0 -and $yazilanProblem -gt 0)) {
        Write-Host "  Not: bir sunucu birden fazla satirda gorunebilir (ornek: zafiyetli + reboot bekliyor)." -ForegroundColor DarkGray
    }
    Write-Host ""
}

function New-HataSonucu([string]$Sunucu, [string]$Neden) {
    [PSCustomObject]@{
        Sunucu=$Sunucu; Erisim=$Neden; IIS_Kurulu=$false; IsletimSistemi="-"; OS_Build="-"; Mimari="-"
        DotNet4="-"; DotNet35="-"
        NemesIIS_KB="-"; NemesIIS_Durum="ERISILEMEDI"
        CVE105519_KB="-"; CVE105519_Durum="ERISILEMEDI"
        Genel_Durum="ERISILEMEDI"; Sistem_Reboot="-"
    }
}

# --- 2. Tarama: tek sunucuyu tarayan is (paralel calisir, ekrana yazmaz, sonuc nesnesi dondurur) ---
$taramaIsi = {
    param([string]$srv, [string]$uzakAnalizKodu, [string]$portFn, [string]$smbFn, [string]$hataFn, [int]$portZamanAsimiMs, [int]$uzakCiktiBeklemeSn)

    # Ana scriptteki fonksiyonlari bu calisma alaninda tanimla (kod tekrari yok)
    Set-Item -Path function:Test-Port445 -Value ([scriptblock]::Create($portFn))
    Set-Item -Path function:Invoke-ViaSMBService -Value ([scriptblock]::Create($smbFn))
    Set-Item -Path function:Get-ServisBaslatmaHatasi -Value ([scriptblock]::Create($hataFn))

    # Erisilemeyen sunucu icin standart sonuc nesnesi (sutun duzeni rapor ile ayni olmali)
    function Hata-Sonucu([string]$neden) {
        [PSCustomObject]@{
            Sunucu=$srv; Erisim=$neden; IIS_Kurulu=$false; IsletimSistemi="-"; OS_Build="-"; Mimari="-"
            DotNet4="-"; DotNet35="-"
            NemesIIS_KB="-"; NemesIIS_Durum="ERISILEMEDI"
            CVE105519_KB="-"; CVE105519_Durum="ERISILEMEDI"
            Genel_Durum="ERISILEMEDI"; Sistem_Reboot="-"
        }
    }

    # Hizli 445 port kontrolu: yanit yoksa SMB zaman asimini beklemeden don
    $portSebep = ""
    if (-not (Test-Port445 -Hedef $srv -ZamanAsimiMs $portZamanAsimiMs -Sebep ([ref]$portSebep))) {
        return (Hata-Sonucu "445 portu yanit vermedi: $portSebep")
    }

    $uzakTemp = "\\$srv\C$\Windows\Temp"
    $uzakPs1 = "$uzakTemp\DotNet_Kontrol_Check.ps1"
    $uzakJson = "$uzakTemp\DotNet_Kontrol_Sonuc.json"

    # Port acik ama C$ paylasimina erisim yok
    if (-not (Test-Path $uzakTemp)) { return (Hata-Sonucu "445 acik ama C$ paylasimina erisilemiyor (yetki?)") }

    try {
        # Eski sonucu sil, analiz scriptini yaz
        # Eski sonuc dosyasi silinemezse durulur: aksi halde onceki taramanin sonucu bu turun sonucu sanilir
        if (Test-Path $uzakJson) { Remove-Item $uzakJson -Force -ErrorAction Stop }
        Set-Content -Path $uzakPs1 -Value $uzakAnalizKodu -Encoding UTF8 -Force -ErrorAction Stop

        $svcSurec = Invoke-ViaSMBService -Target $srv -RemotePs1Path "C:\Windows\Temp\DotNet_Kontrol_Check.ps1"
        if (-not $svcSurec) {
            throw "445 uzerinden servis olusturulamadi (Yetki veya SCM engeli)"
        }

        # JSON'u en fazla $uzakCiktiBeklemeSn sn bekle, sonra gecici servisi sil
        $bekleme = 0
        while (-not (Test-Path $uzakJson) -and $bekleme -lt $uzakCiktiBeklemeSn) {
            Start-Sleep -Seconds 1
            $bekleme++
            # sc start gercek bir hata kodu ile bittiyse (5 = erisim engellendi vb.) bosuna bekleme
            if (Get-ServisBaslatmaHatasi $svcSurec) { break }
        }
        sc.exe "\\$srv" delete "DotNet_TempSvc" 2>$null | Out-Null

        # Cikti yoksa servis baslatma hatasini da mesaja ekle (tani kolaylasir)
        if (-not (Test-Path $uzakJson)) { throw "Uzak komut $uzakCiktiBeklemeSn sn icinde cikti uretmedi$(Get-ServisBaslatmaHatasi $svcSurec)" }

        # Sonucu oku, uzaktaki gecici dosyalari temizle
        $res = Get-Content -Path $uzakJson -Raw | ConvertFrom-Json
        # Listede IP veya FQDN yaziyorsa onu koru: kurulum fazi \\$srv\C$ ile baglanacak
        $res | Add-Member -NotePropertyName Sunucu -NotePropertyValue $srv -Force
        Remove-Item $uzakPs1, $uzakJson -Force -ErrorAction SilentlyContinue
        return $res
    } catch {
        # Hata yolunda da uzakta script dosyasi birakma
        Remove-Item $uzakPs1 -Force -ErrorAction SilentlyContinue
        return (Hata-Sonucu ($_.Exception.Message -replace "[\r\n]+", " "))
    }
}

# --- Tek sunucuyu olcer (DotNet_2_Yamalama.ps1 kurulum ONCESI yeniden olcmek icin kullanir) ---
# NEDEN: rapor bayat olabilir ya da yama baska bir yoldan kurulmus olabilir. Kurulamayacak
# bir kurulum denenirse DISM paketi reddeder (0x800F081E) ve sunucu her turda listeye geri gelir.
# Tarama kodu TEK yerde durur ($taramaIsi / $uzakAnalizKodu); burada tek sunucu icin calistirilir.
#
# FAIL-CLOSED SOZLESMESI: $null donusu "OLCUM YAPILAMADI" demektir ve cagiran sunucuyu
# atlamak zorundadir. Erisilemeyen sunucu icin tarama isi de bir NESNE dondurur
# (Erisim/durum = ERISILEMEDI); o nesne GECERLI OLCUM SAYILMAZ, cunku rapordaki
# "ZAFIYETLI" bilgisini ezip sunucuyu aksiyon listesinden dusururdu.
function Invoke-TekSunucuTaramasi {
    param([string]$Sunucu, [switch]$Lokal)

    # Sonucun gercekten olculmus olup olmadigini denetler (orijinal tarama akisindaki
    # sekil kontrolunun aynisi: uc durum alani var ve Genel_Durum bos degil).
    $gecerliMi = {
        param($Nesne)
        if ($null -eq $Nesne) { return $false }
        $adlar = @($Nesne.PSObject.Properties.Name)
        foreach ($gerekli in @("Genel_Durum", "NemesIIS_Durum", "CVE105519_Durum")) {
            if ($adlar -notcontains $gerekli) { return $false }
        }
        if (-not "$($Nesne.Genel_Durum)".Trim()) { return $false }
        # Erisim kurulamadiysa olcum YOKTUR; "ERISILEMEDI" bir olcum sonucu degildir.
        if ("$($Nesne.Genel_Durum)".Trim() -eq "ERISILEMEDI" -or
            "$($Nesne.NemesIIS_Durum)".Trim() -eq "ERISILEMEDI") { return $false }
        return $true
    }

    if ($Lokal) {
        # LOKAL mod: 445 ve gecici servis yoktur, analiz bu makinede calisir.
        try { $yerel = Invoke-LokalAnaliz -AnalizKodu $uzakAnalizKodu } catch { return $null }
        if (-not (& $gecerliMi $yerel)) { return $null }
        # Olculen makine gercekten BU makine mi: rapor satiri yabanci bir alandaki ayni
        # kisa adli sunucuya ait olabilir. Eslesmiyorsa olcum kullanilmaz (fail-closed).
        $olculenAd = "$($yerel.Sunucu)".Trim()
        if ($olculenAd -and $olculenAd -ne $env:COMPUTERNAME) { return $null }
        return $yerel
    }

    $bosaDustu = $false
    $ps = [PowerShell]::Create()
    try {
        [void]$ps.AddScript($taramaIsi, $true).AddArgument($Sunucu).AddArgument($uzakAnalizKodu).
            AddArgument(${function:Test-Port445}.ToString()).
            AddArgument(${function:Invoke-ViaSMBService}.ToString()).
            AddArgument(${function:Get-ServisBaslatmaHatasi}.ToString()).
            AddArgument($portZamanAsimiMs).AddArgument($uzakCiktiBeklemeSn)
        # ZAMAN ASIMI SART: donmus bir SMB oturumunda $ps.Invoke() SINIRSIZ bekler ve
        # operator kurulumun kitlendigini sanir. Sinir, taramadaki sunucu basina ust sinirdir.
        $tutamac = $ps.BeginInvoke()
        if (-not $tutamac.AsyncWaitHandle.WaitOne([TimeSpan]::FromMinutes($sunucuBasinaSureDk))) {
            # TAKILDI. Durdurulamayan is birakilir (salt okuma yapar, hedefte DISM gibi
            # yarida kalmasi tehlikeli bir islem yoktur).
            # DISPOSE EDILMEZ: BeginStop asenkrondur ve donmus bir SMB cagrisini iptal
            # edemez; hemen ardindan Dispose calisirsa KENDISI calisan pipeline'i beklemek
            # icin kilitlenir ve script sessizce durur. DotNet_1_Tarama.ps1 de ayni kaliba uyar
            # (takili is varsa havuzu BeginClose ile birakir, Dispose cagirmaz).
            [void]$ps.BeginStop($null, $null)
            $bosaDustu = $true
            # Hedefte kalan artiklari temizlemeyi DENE (en iyi gayret): gecici servis ve
            # uzak kontrol scripti. Basarisiz olursa sessiz gecilir, sonraki tarama temizler.
            if (-not $Lokal) {
                try {
                    sc.exe "\\$Sunucu" delete "DotNet_TempSvc" 2>$null | Out-Null
                    Remove-Item "\\$Sunucu\C$\Windows\Temp\DotNet_Kontrol_Check.ps1" -Force -ErrorAction SilentlyContinue
                } catch { }
            }
            return $null
        }
        $cikti = @($ps.EndInvoke($tutamac))
        if ($cikti.Count -eq 0) { return $null }
        $son = $cikti[-1]
        if (-not (& $gecerliMi $son)) { return $null }
        return $son
    } catch { return $null }
    finally {
        # Yalniz TAKILMAYAN is dispose edilir (yukaridaki gerekce).
        if (-not $bosaDustu) { $ps.Dispose() }
    }
}


# --- Yardimci: mesaji hem ekrana hem kurulum loguna yazar ---
function Write-Log {
    param([string]$Mesaj, [string]$Renk = "Gray")
    Write-Host "  $Mesaj" -ForegroundColor $Renk
    Add-Content -LiteralPath $logYolu -Value "$(Get-Date -Format 'HH:mm:ss') - $Mesaj" -ErrorAction SilentlyContinue
}

# --- Yardimci: kurulum mesajini yazar ---
# Ana akista ekrana ve kurulum loguna gider. Paralel is icinde bu fonksiyonun yerine
# mesajlari listeye toplayan surumu tanimlanir (paralel satirlar birbirine karismasin).
function Yaz-Mesaj {
    param([string]$Mesaj, [string]$Renk = "Gray")
    Write-Log $Mesaj $Renk
}
