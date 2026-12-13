# =====================================================================
# DotNet_2_Yamalama.ps1  --  KURULUM, YENIDEN BASLATMA (ASIL IS YAPAN SCRIPT)
# DotNet_1_Tarama.ps1'in yazdigi raporu okur, eksik yamalari 445/SMB uzerinden kurar,
# gereken sunucularda yeniden baslatmayi yonetir ve sonucu AYNI rapora yazar.
# BU SCRIPT TARAMA LISTESI OKUMAZ: hangi sunucuda ne eksik bilgisi rapordan gelir.
# TAZELIK KURALI: rapor $raporEnFazlaSaat saatten eskiyse REDDEDILIR ve her sunucu
# kurulumdan hemen once YENIDEN OLCULUR. Sebep: bu arada yama baska bir yoldan
# kurulmus olabilir; kurulu paketi tekrar kurmaya calismak DISM tarafindan
# reddedilir (0x800F081E) ve sunucu her turda listeye geri gelirdi.
# Kurulum tek basina sunucuyu GUNCEL yapmaz: GUNCEL karari yalniz yeni bir
# DotNet_1_Tarama.ps1 kosusundan cikar (fail-closed).
# Surum: 2026-12-12 (DotNet_Kontrol.ps1 5411d75 surumunden bolundu).
# =====================================================================

# --- Raporun en fazla kac saat eski olabilecegi ---
# Daha eski bir rapor kabul edilmez: hangi sunucuda ne eksik bilgisi guvenilmez olur.
$raporEnFazlaSaat = 24

# --- Paylasilan kutuphane ---
$ortakYolu = Join-Path $PSScriptRoot "DotNet_4_Ortak.ps1"
if (-not (Test-Path $ortakYolu -PathType Leaf)) {
    Write-Host "[!] HATA: DotNet_4_Ortak.ps1 bulunamadi: $ortakYolu" -ForegroundColor Red
    Write-Host "    Dort dosya ayni klasorde olmalidir (DotNet_0_Ana_Menu, DotNet_1_Tarama, DotNet_2_Yamalama, DotNet_3_Iz_Arama + DotNet_4_Ortak)." -ForegroundColor DarkGray
    return
}
. $ortakYolu

if (-not (Test-Yonetici)) { return }


# --- Fonksiyon: taramadan sonra SYSVOL'de eksik yama paketi var mi diye bakar ---
# Kural: yalniz EKSIK olanlar bildirilir. Hepsi varsa hicbir sey yazilmaz.
# Hicbir dosyaya/rapora yazmaz, yalniz ekrana bilgi verir.
function Test-PaketEksikligi {
    param($Sonuclar)

    # Zafiyetli sunuculardan gereken KB + mimari ciftlerini topla
    $gerekenler = @{}
    foreach ($satir in $Sonuclar) {
        if ($satir.NemesIIS_Durum -eq "ZAFIYETLI") {
            $kb = ($satir.NemesIIS_KB -split ' ')[0]
            if ($kb -and $kb -ne "-") { $gerekenler["$kb|$($satir.Mimari)"] = $true }
        }
        if ($satir.CVE105519_Durum -eq "ZAFIYETLI") {
            $kb = ($satir.CVE105519_KB -split ' ')[0]
            if ($kb -and $kb -ne "-") { $gerekenler["$kb|$($satir.Mimari)"] = $true }
        }
    }
    if ($gerekenler.Count -eq 0) { return }

    # Paket klasoru yoksa sorulur; verilmezse kontrol atlanir
    $paketKlasoru = Get-PaketKlasoru
    if (-not $paketKlasoru) {
        Write-Host "[i] Paket klasoru verilmedi; eksik paket kontrolu yapilmadi." -ForegroundColor DarkGray
        Write-Host ""
        return
    }

    # Her gereken paket klasorde var mi? Yoksa kac sunucuyu etkiledigi de yazilir.
    $eksikler = @()
    foreach ($anahtar in $gerekenler.Keys) {
        $parcalar = $anahtar -split '\|'
        $kb = $parcalar[0]; $mim = $parcalar[1]
        $bulunan = Get-ChildItem -Path $paketKlasoru -Filter "*$kb*$mim*.msu" -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $bulunan) {
            $kacSunucu = @($Sonuclar | Where-Object {
                $_.Mimari -eq $mim -and (
                    (($_.NemesIIS_KB -split ' ')[0] -eq $kb -and $_.NemesIIS_Durum -eq "ZAFIYETLI") -or
                    (($_.CVE105519_KB -split ' ')[0] -eq $kb -and $_.CVE105519_Durum -eq "ZAFIYETLI")
                )
            }).Count
            $eksikler += [PSCustomObject]@{ Eksik_KB = $kb; Mimari = $mim; Etkilenen_Sunucu = $kacSunucu }
        }
    }

    # Eksik yoksa bilgi verilmez
    if ($eksikler.Count -eq 0) { return }

    Write-Host "[!] Paket klasorunde bulunmayan yamalar var; bu sunucularda kurulum yapilamaz:" -ForegroundColor Red
    $eksikler | Sort-Object Eksik_KB | Format-Table Eksik_KB, Mimari, Etkilenen_Sunucu -AutoSize | Out-Host
    Write-Host "[i] Paket klasoru: $paketKlasoru" -ForegroundColor DarkGray
    Write-Host ""
}

# --- Fonksiyon: MSU paketlerinin bulundugu klasoru belirler ---
# Sirayla: ayarda yazili yol -> daha once kaydedilmis yol -> kullaniciya sorulur.
# Bir kez cozuldukten sonra tekrar sorulmaz. Bos donerse kurulum yapilamaz (tarama etkilenmez).
function Get-PaketKlasoru {
    if ($script:sysvolPath -and (Test-Path $script:sysvolPath)) { return $script:sysvolPath }
    $kayitDosyasi = Join-Path $anaKlasor "paket_yolu.txt"
    if (Test-Path $kayitDosyasi) {
        $kayitli = "$(Get-Content $kayitDosyasi -Raw -ErrorAction SilentlyContinue)".Trim()
        if ($kayitli -and (Test-Path $kayitli)) { $script:sysvolPath = $kayitli; return $kayitli }
    }
    Write-Host ""
    Write-Host "[?] Yama paketlerinin (.msu) bulundugu ortak klasor gerekiyor." -ForegroundColor Cyan
    Write-Host "    Ornek: \\ornek.local\SYSVOL\ornek.local\scripts\update   veya   \\dosyasunucu\paketler" -ForegroundColor Gray
    while ($true) {
        $yol = "$(Read-Host "Paket klasoru (bos = kurulum yapilmasin)")".Trim()
        if (-not $yol) { return "" }
        if (Test-Path $yol) {
            $script:sysvolPath = $yol
            # Sonraki calistirmalarda tekrar sorulmasin
            try { Set-Content -Path $kayitDosyasi -Value $yol -Encoding UTF8 -Force } catch { }
            Write-Host "[i] Paket klasoru kaydedildi: $kayitDosyasi" -ForegroundColor DarkGray
            return $yol
        }
        Write-Host "[!] Klasor bulunamadi veya erisilemiyor: $yol" -ForegroundColor Red
    }
}

# --- Fonksiyon: sunucuyu 60 sn uyarili yeniden baslatir (once shutdown /m, olmazsa 445 gecici servis) ---
# Donus: "PLANLANDI" = yeniden baslatma planlandi, "ZATEN_PLANLI" = sunucuda bekleyen kapatma var, $null = basarisiz
function Restart-SunucuViaSMB {
    param([string]$Hedef, [int]$GecikmeSn = 60)
    $mesaj = "DotNet_Kontrol: IIS/.NET guvenlik guncellemesi icin sunucu $GecikmeSn sn icinde yeniden baslatilacak. Lutfen islerinizi kaydedin."

    # --- LOKAL mod: hedef bu makine. Uzak kapatma istegi yerine dogrudan shutdown calistirilir. ---
    if ($lokalMod) {
        # Cikis kodu once SIFIRLANIR: shutdown.exe hic calismazsa (engellenmis, bulunamadi)
        # $LASTEXITCODE onceki komutun degerinde kalir ve 0 ise basari sanilirdi.
        $global:LASTEXITCODE = $null
        & shutdown.exe /r /t $GecikmeSn /c $mesaj /d p:2:18 2>&1 | Out-Null
        $yerelKod = $LASTEXITCODE
        if ($null -eq $yerelKod) {
            Write-Log "[!] [$Hedef] shutdown.exe calistirilamadi (cikis kodu alinamadi). Yeniden baslatma PLANLANMADI." "Red"
            return $null
        }
        if ($yerelKod -eq 0) {
            Write-Log "[OK] [$Hedef] Yeniden baslatma planlandi ($GecikmeSn sn sonra). Iptal icin: shutdown /a" "Green"
            return "PLANLANDI"
        }
        if ($yerelKod -eq 1190) {
            Write-Log "[i] [$Hedef] Sunucuda zaten planli bir yeniden baslatma var; bizim komutumuz gonderilmedi. Bu plan iptal edilebilir, dogrulayin." "Yellow"
            return "ZATEN_PLANLI"
        }
        Write-Log "[!] [$Hedef] Yeniden baslatma komutu calismadi (kod: $yerelKod). Sunucuyu elle yeniden baslatin." "Red"
        return $null
    }

    # 1. yol: shutdown /m (uzak kapatma istegi; SMB adlandirilmis kanal / RPC), neden kodu: planli guvenlik duzeltmesi
    # Cikis kodu once sifirlanir (bkz. lokal daldaki aciklama): bayat kod basari sanilmasin.
    $global:LASTEXITCODE = $null
    & shutdown.exe /r /m "\\$Hedef" /t $GecikmeSn /c $mesaj /d p:2:18 2>&1 | Out-Null
    $ilkKod = $LASTEXITCODE
    if ($null -eq $ilkKod) {
        Write-Log "[i] [$Hedef] shutdown.exe calistirilamadi; 445 uzerinden gecici servis yolu denenecek." "Yellow"
        $ilkKod = -1
    }
    if ($ilkKod -eq 0) {
        Write-Log "[OK] [$Hedef] Yeniden baslatma komutu gonderildi ($GecikmeSn sn sonra). Iptal icin: shutdown /a /m \\$Hedef" "Green"; return "PLANLANDI"
    }
    # 1190 = sunucuda zaten planlanmis bir kapatma/yeniden baslatma var
    if ($ilkKod -eq 1190) {
        Write-Log "[i] [$Hedef] Sunucuda zaten planli bir yeniden baslatma var; bizim komutumuz gonderilmedi. Bu plan iptal edilebilir, dogrulayin." "Yellow"; return "ZATEN_PLANLI"
    }

    # 2. yol: gecici servis ile hedefte shutdown calistir; sonucu dosyaya yazilir ve dogrulanir
    $uzakRb = "\\$Hedef\C$\Windows\Temp\DotNet_Kontrol_Reboot.ps1"
    $uzakRbSonuc = "\\$Hedef\C$\Windows\Temp\DotNet_Kontrol_Reboot.txt"
    $sonuc = $null
    try {
        Remove-Item $uzakRbSonuc -Force -ErrorAction SilentlyContinue
        Set-Content -Path $uzakRb -Value "& shutdown.exe /r /t $GecikmeSn /c `"$mesaj`" /d p:2:18; `"`$LASTEXITCODE`" | Out-File C:\Windows\Temp\DotNet_Kontrol_Reboot.txt -Encoding ASCII" -Encoding UTF8 -Force -ErrorAction Stop
        if (Invoke-ViaSMBService -Target $Hedef -RemotePs1Path "C:\Windows\Temp\DotNet_Kontrol_Reboot.ps1") {
            # Sonuc dosyasini en fazla 45 sn bekle (60 sn uyari suresi dolmadan)
            $bekleme = 0
            while (-not (Test-Path $uzakRbSonuc) -and $bekleme -lt 45) { Start-Sleep -Seconds 1; $bekleme++ }
            if (Test-Path $uzakRbSonuc) {
                $kod = "$(Get-Content $uzakRbSonuc -Raw)".Trim()
                if ($kod -eq '0') { $sonuc = "PLANLANDI" } elseif ($kod -eq '1190') { $sonuc = "ZATEN_PLANLI" } else { $ilkKod = "$ilkKod / servis yolu: $kod" }
            } else {
                $ilkKod = "$ilkKod / servis yolu: 45 sn icinde sonuc yok"
            }
        }
    } catch { }   # bilerek bos: sonuc okunamazsa $sonuc oldugu gibi kalir, cagiran basarisiz sayar
    # Temizlik
    sc.exe "\\$Hedef" delete "DotNet_TempSvc" 2>$null | Out-Null
    Remove-Item $uzakRb, $uzakRbSonuc -Force -ErrorAction SilentlyContinue

    if ($sonuc -eq "PLANLANDI") {
        Write-Log "[OK] [$Hedef] Yeniden baslatma 445 servis yoluyla planlandi ($GecikmeSn sn sonra). Iptal icin: shutdown /a /m \\$Hedef" "Green"
    } elseif ($sonuc -eq "ZATEN_PLANLI") {
        Write-Log "[i] [$Hedef] Sunucuda zaten planli bir yeniden baslatma var; bizim komutumuz gonderilmedi. Bu plan iptal edilebilir, dogrulayin." "Yellow"
    } else {
        Write-Log "[!] [$Hedef] Yeniden baslatma gonderilemedi (kod: $ilkKod). Sunucuyu elle yeniden baslatin." "Red"
    }
    return $sonuc
}

# --- Fonksiyon: tek bir yama paketini hedefe kurar (445/lokal + DISM); donus: exit kodu veya $null ---
# Iki tip de ayni yolu kullanir: .msu expand edilir, icindeki .cab dosyalari DISM'e verilir.
# $Tip bu fonksiyonun ICINDE kullanilmaz (PSScriptAnalyzer da boyle uyarir): zaman asimi
# suresini ve reboot gerekliligini CAGIRAN taraf $Tip'e gore belirler (LCU her zaman reboot
# ister). Parametre, cagrinin hangi yama icin yapildigini kayit/teshis amaciyla tasir ve
# imzayi bozmamak icin KALDIRILMAZ (cagrilar konumsal arguman kullanir).
function Install-YamaViaSMB {
    param([string]$Sunucu, [string]$KB, [string]$Mimari, [string]$Tip, [int]$ZamanAsimiDk)

    # --- KB bicim kontrolu (fail-closed) ---
    # $KB rapordaki KB sutununun ilk kelimesinden gelir. Bos veya "-" olursa dosya arama
    # kalibi "**x64*.msu" haline gelir ve klasordeki RASTGELE bir .msu kurulabilirdi.
    if ($KB -notmatch '^(?i)KB\d{6,8}$') {
        Yaz-Mesaj "[!] [$Sunucu] HATA: Gecersiz KB degeri ('$KB'). Kurulum YAPILMADI; raporu kontrol edip yeniden tarayin." "Red"
        return $null
    }
    if ($Mimari -notmatch '^(?i)(x64|arm64|x86)$') {
        Yaz-Mesaj "[!] [$Sunucu] HATA: Gecersiz mimari degeri ('$Mimari'). Kurulum YAPILMADI." "Red"
        return $null
    }

    # --- Paketi bul: once SYSVOL. LOKAL modda SYSVOL'e erisim yoksa klasor yolu sorulur. ---
    $yamaDosyasi = Get-ChildItem -Path $sysvolPath -Filter "*$KB*$Mimari*.msu" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $yamaDosyasi -and $lokalMod) {
        # Klasor yolu bir kez sorulur ve sonraki paketler icin hatirlanir
        if ($null -eq $script:yerelPaketKlasoru) {
            Write-Host "  [i] Paket klasorunde bulunamadi ($sysvolPath)." -ForegroundColor Yellow
            # Yol dogrulanir: yazim hatasi "paket yok" gibi gorunup tum kurulumlari sessizce dusurmesin
            while ($true) {
                $girilenYol = "$(Read-Host "  MSU paketlerinin bulundugu klasor yolu (bos = kurulum yapilmasin)")".Trim()
                if (-not $girilenYol) { $script:yerelPaketKlasoru = ""; break }
                if (Test-Path -Path $girilenYol -PathType Container) { $script:yerelPaketKlasoru = $girilenYol; break }
                Write-Host "  [!] Klasor bulunamadi veya klasor degil: $girilenYol" -ForegroundColor Red
            }
        }
        if ($script:yerelPaketKlasoru) {
            $yamaDosyasi = Get-ChildItem -Path $script:yerelPaketKlasoru -Filter "*$KB*$Mimari*.msu" -ErrorAction SilentlyContinue | Select-Object -First 1
        }
    }
    if (-not $yamaDosyasi) {
        $arananYer = if ($lokalMod -and $script:yerelPaketKlasoru) { "$sysvolPath ve $script:yerelPaketKlasoru" } else { $sysvolPath }
        Yaz-Mesaj "[!] [$Sunucu] HATA: $($KB.ToUpper()) ($Mimari) paketi bulunamadi: $arananYer" "Red"
        return $null
    }

    $boyutMB = [math]::Round($yamaDosyasi.Length / 1MB, 1)
    Yaz-Mesaj "    [1/2] $($yamaDosyasi.Name) ($boyutMB MB) hedef sunucuya kopyalaniyor..." "Yellow"

    # --- Uzak yama klasorunu sifirdan olustur ve paketi kopyala (disk dolu / erisim hatasi yakalanir) ---
    # LOKAL modda hedef bu makinedir: UNC yerine yerel yol kullanilir
    $uzakDir = if ($lokalMod) { "C:\Windows\Temp\DotNet_Kontrol_Patch" } else { "\\$Sunucu\C$\Windows\Temp\DotNet_Kontrol_Patch" }

    # --- Onceki kurulum hala suruyor olabilir mi? ---
    # Klasor var, install.ps1 var ama exitcode.txt yoksa onceki deneme bitmemistir.
    # Bu durumda klasor SILINMEZ: calisan DISM paketi/cab'lari oradan okuyor, silmek kurulumu bozar.
    if ((Test-Path "$uzakDir\install.ps1") -and -not (Test-Path "$uzakDir\exitcode.txt")) {
        # Terk edilmis deneme mi, gercekten calisan bir kurulum mu? Yas ile ayrilir.
        # (Script hedefte hic baslamadiysa -AppLocker, imza politikasi, CLM- sonuc dosyasi
        #  hic olusmaz ve bu klasor eskiden KALICI kilit yaratiyordu.)
        $terkSinirDk = [math]::Max(($ZamanAsimiDk * 2), 90)
        $yas = $null
        try { $yas = (Get-Date) - (Get-Item "$uzakDir\install.ps1" -ErrorAction Stop).LastWriteTime } catch { }
        # Loglar son 5 dakikada degistiyse kurulum CALISIYOR demektir; yasina bakilmaz.
        # Canlilik testi: (a) log dosyasi KILITLI mi (kesin olcut), (b) son 5 dk'da degismis mi.
        # (a) sarttir: SMB uzerinde acik tutulan dosyanin tarihi bayat kalabiliyor, bu yuzden
        # yalniz LastWriteTime'a bakmak calisan bir DISM'i "terk edilmis" sanmaya yol acardi.
        $logTaze = $false
        foreach ($logAdi in @("kurulum.log", "dism.log", "adimlar.log")) {
            if (Test-DosyaKilitli "$uzakDir\$logAdi") { $logTaze = $true; continue }
            try {
                $lg = Get-Item "$uzakDir\$logAdi" -ErrorAction Stop
                if (((Get-Date) - $lg.LastWriteTime).TotalMinutes -lt 5) { $logTaze = $true }
            } catch { }   # bilerek bos: log okunamazsa $logTaze false kalir; kilitli dosya
                          # Test-DosyaKilitli ile ayrica yakalandigi icin calisan DISM bozulmaz
        }
        if ($yas -and $yas.TotalMinutes -gt $terkSinirDk -and -not $logTaze) {
            Yaz-Mesaj "[i] [$Sunucu] Onceki kurulum denemesi $([int]$yas.TotalMinutes) dk once baslamis ve sonuc birakmamis." "Yellow"
            Yaz-Mesaj "    $terkSinirDk dk siniri asildigi icin TERK EDILMIS sayiliyor; klasor sifirlanip yeniden denenecek." "DarkGray"
        } else {
            $kalanMetni = if ($yas) { "$([int]$yas.TotalMinutes) dk once baslamis" } else { "baslangic zamani okunamadi" }
            Yaz-Mesaj "[!] [$Sunucu] Onceki kurulum denemesi henuz bitmemis (sonuc dosyasi yok, $kalanMetni). Yeni kurulum BASLATILMADI." "Red"
            Yaz-Mesaj "    Calisan DISM'i bozmamak icin klasore dokunulmadi: $uzakDir" "DarkGray"
            Yaz-Mesaj "    Bitti mi diye bakin: Test-Path $uzakDir\exitcode.txt  -> True ise sunucuyu yeniden tarayin." "DarkGray"
            if ($logTaze) { Yaz-Mesaj "    Loglar son 5 dakikada degismis: kurulum HALA CALISIYOR." "DarkGray" }
            else { Yaz-Mesaj "    $terkSinirDk dk gectikten sonra yeniden denerseniz terk edilmis sayilip sifirlanir." "DarkGray" }
            return $null
        }
    }

    # --- Bu yama onceki calistirmada zaten kurulmus mu? ---
    # Zaman asimi yuzunden terk edilen bir kurulum arkada tamamlanmis olabilir. Sonuc dosyasi
    # duruyorsa paketi (yuzlerce MB) tekrar kopyalamak ve DISM'i tekrar calistirmak gereksizdir.
    if ((Test-Path "$uzakDir\exitcode.txt") -and (Test-Path "$uzakDir\kb.txt")) {
        $oncekiKB = "$(Get-Content "$uzakDir\kb.txt" -Raw -ErrorAction SilentlyContinue)".Trim()
        $oncekiKod = "$(Get-Content "$uzakDir\exitcode.txt" -Raw -ErrorAction SilentlyContinue)".Trim()
        # Sonuc dosyasinin yasina BAKILMAZ: ayni KB icin basarili bir kayit varsa kurulum tekrarlanmaz.
        # Kayit kullanildiktan sonra klasor silindigi icin ayni kayit ikinci kez kullanilamaz.
        if ($oncekiKB -eq $KB -and $oncekiKod -match '^(0|3010)$') {
            Yaz-Mesaj "[OK] [$Sunucu] $($KB.ToUpper()) onceki denemede kurulmus gorunuyor (ExitCode: $oncekiKod). Kurulum tekrarlanmadi; paket kopyalanmadi." "Green"
            if ($oncekiKod -eq "3010") {
                Yaz-Mesaj "    Onceki kayit 3010 (yeniden baslatma gerekli) idi; durum 'KURULDU (reboot bekliyor)' yazilir ve reboot sorulur." "DarkGray"
            } else {
                Yaz-Mesaj "    Bu kayit onceki bir turdan kalmadir. Yamanin devrede olup olmadigi ancak YENI TARAMA ile anlasilir;" "DarkGray"
                Yaz-Mesaj "    bu yuzden durum 'DOGRULANMADI' yazilir ve bu yama icin yeniden baslatma onerilmez." "DarkGray"
            }
            # Is bitti: gecici klasor temizlenir
            Remove-Item $uzakDir -Recurse -Force -ErrorAction SilentlyContinue
            # Onceki kod 3010 ise reboot GERCEKTEN bekleniyordu: bu bilgi kaybolmamali (-9).
            # Kod 0 ise yalnizca dogrulama eksik (-8), bu yama icin reboot onerilmez.
            if ($oncekiKod -eq "3010") { return -9 }
            return -8
        }
        # Baska bir KB'ye ait veya hatali sonuc: dikkate alinmaz, asagidaki normal kurulum klasoru sifirlar
    }

    try {
        if (Test-Path $uzakDir) { Remove-Item $uzakDir -Recurse -Force -ErrorAction Stop }
        New-Item -Path $uzakDir -ItemType Directory -ErrorAction Stop | Out-Null
        Copy-Item -Path $yamaDosyasi.FullName -Destination "$uzakDir\yama.msu" -Force -ErrorAction Stop
    } catch {
        $hata = $_.Exception.Message -replace "[\r\n]+", " "
        if ($hata -match "being used by another process|baska bir islem tarafindan|kullaniliyor") {
            # Klasordeki bir dosya kilitli: neredeyse her zaman hala calisan bir DISM demektir
            Yaz-Mesaj "[!] [$Sunucu] Onceki kurulum hala calisiyor (dosya kilitli). Yeni kurulum BASLATILMADI." "Red"
            Yaz-Mesaj "    Bitmesini bekleyin, sonra sunucuyu yeniden tarayin. Klasor: $uzakDir" "DarkGray"
        } else {
            Yaz-Mesaj "[!] [$Sunucu] HATA: Paket kopyalanamadi (disk dolu veya erisim sorunu olabilir): $hata" "Red"
        }
        return $null
    }

    # --- Hedefte calisacak kurulum scripti (tek tirnakli here-string: degiskenler HEDEFTE cozulur) ---
    # Tek script hem .NET MSU hem Windows LCU icin kullanilir. DISM, .msu paketini yalniz
    # Windows 11 21H2 ve sonrasi (build 22000+) imajlarda dogrudan kabul eder; Server 2019/2022
    # gibi daha eski build'lerde hata 50 (0x32 ERROR_NOT_SUPPORTED) doner. Bu yuzden paket
    # HER ZAMAN expand edilip icindeki .cab kurulur: bu yol tum surumlerde calisir.
    # Hata kodlari: -1 = cab yok, -2 = expand hatasi, -3 = dism.exe yok, -4 = yetersiz disk,
    #               -5 = kurulabilir paket yok, -6 = dism calistirilamadi, -7 = beklenen KB kurulmadi
    $kurulumScript = @'
# --- Kurulum klasoru ve loglar ---
$dir = 'C:\Windows\Temp\DotNet_Kontrol_Patch'
$log = "$dir\kurulum.log"       # expand/dism ciktisi (yonlendirme yazar)
$adimLog = "$dir\adimlar.log"   # adim kayitlari ayri dosyada: iki farkli kodlama ayni dosyayi bozmasin
# Beklenen KB numarasi yerel taraftan dosya ile gelir (here-string tek tirnakli, yerel degisken cozulmez)
$kbBeklenen = "$(Get-Content "$dir\kb.txt" -Raw -ErrorAction SilentlyContinue)".Trim()

# --- Sonuc kodunu atomik yaz (once .tmp, sonra ad degistir; yarim dosya okunmasin) ---
function Yaz-Sonuc([string]$kod) {
    $kod | Out-File "$dir\exitcode.tmp" -Encoding ASCII
    Move-Item "$dir\exitcode.tmp" "$dir\exitcode.txt" -Force
}

# --- DISM'i cagir ve cikis kodunu GUVENLI oku ---
# Onemli: dism hic calismazsa $LASTEXITCODE onceki komutun degerinde kalir ve 0 ise
# kurulmayan paket "basarili" sanilir (fail-open). Bu yuzden once $null yapilir.
function Kur-Cab([string]$cabYolu) {
    $global:LASTEXITCODE = $null
    & dism.exe /online /add-package "/packagepath:$cabYolu" /norestart /quiet "/logpath:$dir\dism.log" *>> $log
    if ($null -eq $LASTEXITCODE) { return -6 }
    return $LASTEXITCODE
}

# --- Bos disk alani kontrolu: expand + CBS evreleme paket boyutunun katlarini ister ---
$msu = Get-Item "$dir\yama.msu"
$bos = (Get-PSDrive C).Free
$gerekli = if ($msu.Length -gt 300MB) { [math]::Max($msu.Length * 4, 4GB) } else { [math]::Max($msu.Length * 4, 1GB) }
if ($bos -lt $gerekli) { Yaz-Sonuc '-4'; exit }

# --- dism.exe yoksa yanlis basari yazmamak icin -3 ile cik ---
if (-not (Test-Path "$env:windir\System32\dism.exe")) { Yaz-Sonuc '-3'; exit }

# --- MSU paketini ac ---
& expand.exe -F:* "$dir\yama.msu" "$dir" *>> $log
$expandKod = $LASTEXITCODE

# --- Kurulabilir .cab dosyalarini bul. WSUSSCAN.cab yalniz tarama meta verisidir, kurulmaz. ---
$cabs = @(Get-ChildItem -Path $dir -Filter '*.cab' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'WSUSSCAN' })
if ($cabs.Count -eq 0) {
    if ($expandKod -ne 0) { Yaz-Sonuc '-2' } else { Yaz-Sonuc '-1' }
    exit
}

# --- Sira onemli: Servicing Stack (SSU) once kurulur, yoksa LCU 0x800f0823 ile dusebilir ---
$ssuListe = @($cabs | Where-Object { $_.Name -match 'SSU|ServicingStack' })
$paketListe = @($cabs | Where-Object { $_.Name -notmatch 'SSU|ServicingStack' } | Sort-Object Name)

# --- SSU paketleri: hata belirleyici degil (genelde "zaten yuklu"), loglanip gecilir ---
$ssuReboot = $false
foreach ($c in $ssuListe) {
    $k = Kur-Cab $c.FullName
    "SSU $($c.Name) -> $k" | Out-File -Append -Encoding ASCII $adimLog
    if ($k -eq 3010) { $ssuReboot = $true }
}

# --- Asil paket(ler): ilk hatada durulur; 3010 yapiskan, kurulan cab adlari toplanir ---
$sonKod = -5
$kuruldu = @()
foreach ($c in $paketListe) {
    $k = Kur-Cab $c.FullName
    "PAKET $($c.Name) -> $k" | Out-File -Append -Encoding ASCII $adimLog
    if ($k -eq 0 -or $k -eq 3010) {
        $kuruldu += $c.Name
        # Bir paket reboot istediyse sonuc 3010 kalir; sonraki 0 bunu silmemeli
        if ($sonKod -ne 3010) { $sonKod = $k }
    } else {
        $sonKod = $k
        break
    }
}
# SSU reboot istediyse genel sonuc da reboot ister
if ($sonKod -eq 0 -and $ssuReboot) { $sonKod = 3010 }

# --- Dogrulama: kurulan cab'lardan en az biri beklenen KB'yi icermeli (yanlis paket raporlanmasin) ---
if (($sonKod -eq 0 -or $sonKod -eq 3010) -and $kbBeklenen) {
    if (-not (@($kuruldu | Where-Object { $_ -like "*$kbBeklenen*" }).Count)) {
        "DOGRULAMA: beklenen $kbBeklenen kurulan cab adlarinda yok: $($kuruldu -join ', ')" | Out-File -Append -Encoding ASCII $adimLog
        $sonKod = -7
    }
}
Yaz-Sonuc "$sonKod"
'@
    Set-Content -Path "$uzakDir\install.ps1" -Value $kurulumScript -Encoding UTF8 -Force
    # Beklenen KB numarasi: kurulum scripti bunu okuyup dogrulama yapar
    Set-Content -Path "$uzakDir\kb.txt" -Value $KB -Encoding ASCII -Force

    # --- Kurulumu baslat ---
    $baslangic = Get-Date
    $svcSurec = $null
    $dismLogYolu = "$uzakDir\dism.log"
    # CBS.log kurulum boyunca surekli buyur; asil ilerleme gostergesi budur
    $cbsLogYolu = if ($lokalMod) { "C:\Windows\Logs\CBS\CBS.log" } else { "\\$Sunucu\C$\Windows\Logs\CBS\CBS.log" }
    $oncekiImza = ""
    $sonLogSaati = ""
    # Ilerleme olcumu: log son satiri degisiyorsa kurulum ilerliyordur
    $sinirDk = $ZamanAsimiDk
    $sonIlerleme = Get-Date
    $sonYazi = Get-Date
    # Ilk ilerleme satiri erken gelsin, sonrakiler normal aralikla
    $ilkYazildi = $false
    if ($lokalMod) {
        # LOKAL: gecici servis gerekmez. Ayri surecte senkron calistirilir (kurulum kodundaki exit
        # ana scripti kapatmasin). DISM bitene kadar bu satirda beklenir.
        Yaz-Mesaj "    [2/2] Bu sunucuda DISM kurulumu calisiyor (en fazla $ZamanAsimiDk dk bekleniyor)..." "Yellow"
        # Senkron & cagrisi yerine WaitForExit: takilan bir DISM scripti sonsuza kadar bloklamasin
        $yerelSurec = Start-Process -FilePath "powershell.exe" `
            -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$uzakDir\install.ps1`"" `
            -WindowStyle Hidden -PassThru
        # 5 sn'lik parcalar halinde beklenir: boylece ilerleme yazilabilir ve sure uzatilabilir
        while (-not $yerelSurec.WaitForExit(5000)) {
            $imza = Get-IlerlemeImzasi -CbsLog $cbsLogYolu -DismLog $dismLogYolu
            if ($imza -and $imza -ne $oncekiImza) { $oncekiImza = $imza; $sonIlerleme = Get-Date; $sonLogSaati = Get-LogSaati $imza }
            if (((Get-Date) - $sonYazi).TotalSeconds -ge $(if ($ilkYazildi) { $ilerlemeAraligiSn } else { $ilkIlerlemeSn })) {
                $sonYazi = Get-Date
                $ilkYazildi = $true
                $mbMetni = if ($sonLogSaati) { "  (son log: $sonLogSaati)" } else { "" }
                Yaz-Mesaj "    ... $(Format-Sure ((Get-Date) - $baslangic)) / en fazla $sinirDk dk$mbMetni" "DarkGray"
            }
            if (((Get-Date) - $baslangic).TotalMinutes -ge $sinirDk) {
                # Sure doldu: son 3 dk icinde log buyuduyse kurulum ilerliyordur, sure uzatilir
                if (((Get-Date) - $sonIlerleme).TotalMinutes -lt 3 -and ($sinirDk - $ZamanAsimiDk) -lt $enFazlaUzatmaDk) {
                    $sinirDk += $uzatmaAdimiDk
                    Yaz-Mesaj "    [i] Sure doldu ama kurulum ilerliyor; $uzatmaAdimiDk dk uzatildi (sinir: $sinirDk dk)." "DarkGray"
                } else {
                    # Surec DURDURULMAZ: yarim kalan bir DISM islemi sistemi bozabilir
                    Yaz-Mesaj "[!] [$Sunucu] Kurulum $sinirDk dakika icinde bitmedi. DISM hala calisiyor olabilir, surec durdurulmadi. Log: $dismLogYolu" "Red"
                    return $null
                }
            }
        }
        $yerelCikis = $yerelSurec.ExitCode
    } else {
        Yaz-Mesaj "    [2/2] Uzak sunucuda DISM kurulumu baslatiliyor (en fazla $ZamanAsimiDk dk bekleniyor)..." "Yellow"
        $svcSurec = Invoke-ViaSMBService -Target $Sunucu -RemotePs1Path "C:\Windows\Temp\DotNet_Kontrol_Patch\install.ps1"
        if (-not $svcSurec) {
            Yaz-Mesaj "[!] [$Sunucu] Uzak kurulum servisi baslatilamadi." "Red"
            return $null
        }
    }
    $exitFile = "$uzakDir\exitcode.txt"
    # Hedefte script hic basladi mi? install.ps1 calisirsa ilk saniyelerde kurulum.log olusur.
    # Olusmuyorsa (AppLocker, imza politikasi, Constrained Language Mode, powershell engeli)
    # beklemenin anlami yok: tam zaman asimi kadar bosa beklemek yerine erken cikilir.
    # Sayac servis olusturulduktan SONRA baslar: uzak sc.exe cagrilari tek baslarina 30-45 sn
    # surebiliyor; sayac once baslarsa mesru bir kurulum "hic calismadi" sanilip iptal edilirdi.
    $baslamaSaati = Get-Date
    $baslamaSiniriSn = 180
    $kurulumLogYolu = "$uzakDir\kurulum.log"
    # LOKAL modda kurulum yukarida bitti; bu dongu yalniz uzak mod icin anlamlidir.
    # Ilerleme satiri yalniz ANA AKISTA yazilir; paralel iste ana akis tek elden yazar.
    while (-not $lokalMod -and -not (Test-Path $exitFile)) {
        # Erken tani: belirlenen sure gecti ve hedefte HICBIR log olusmadiysa script calismamistir
        if (((Get-Date) - $baslamaSaati).TotalSeconds -ge $baslamaSiniriSn -and
            -not (Test-Path $kurulumLogYolu) -and -not (Test-Path $dismLogYolu)) {
            Yaz-Mesaj "[!] [$Sunucu] Kurulum scripti hedefte $baslamaSiniriSn sn icinde HIC calismamis (log olusmadi)." "Red"
            Yaz-Mesaj "    Muhtemel sebep: AppLocker / script imza politikasi / Constrained Language Mode veya powershell.exe engeli." "DarkGray"
            Yaz-Mesaj "    Klasor ve gecici servis temizlendi; bu sunucuda yama elle kurulmali: $uzakDir" "DarkGray"
            # Gecici servis de silinmeli: aksi halde hedefte binPath'i olmayan bir servis kaydi kalir
            if (-not $lokalMod) { sc.exe "\\$Sunucu" delete "DotNet_TempSvc" 2>$null | Out-Null }
            Remove-Item $uzakDir -Recurse -Force -ErrorAction SilentlyContinue
            return -10
        }
        $imza = Get-IlerlemeImzasi -CbsLog $cbsLogYolu -DismLog $dismLogYolu
        if ($imza -and $imza -ne $oncekiImza) { $oncekiImza = $imza; $sonIlerleme = Get-Date; $sonLogSaati = Get-LogSaati $imza }
        if (-not $paralelIs -and ((Get-Date) - $sonYazi).TotalSeconds -ge $(if ($ilkYazildi) { $ilerlemeAraligiSn } else { $ilkIlerlemeSn })) {
            $sonYazi = Get-Date
            $ilkYazildi = $true
            $mbMetni = if ($sonLogSaati) { "  (son log: $sonLogSaati)" } else { "" }
            Yaz-Mesaj "    ... $(Format-Sure ((Get-Date) - $baslangic)) / en fazla $sinirDk dk$mbMetni" "DarkGray"
        }
        if (((Get-Date) - $baslangic).TotalMinutes -ge $sinirDk) {
            # Sure doldu: son 3 dk icinde log buyuduyse kurulum ilerliyordur, sure uzatilir
            if (((Get-Date) - $sonIlerleme).TotalMinutes -lt 3 -and ($sinirDk - $ZamanAsimiDk) -lt $enFazlaUzatmaDk) {
                $sinirDk += $uzatmaAdimiDk
                Yaz-Mesaj "    [i] [$Sunucu] Sure doldu ama kurulum ilerliyor; $uzatmaAdimiDk dk uzatildi (sinir: $sinirDk dk)." "DarkGray"
            } else {
                break
            }
        }
        Start-Sleep -Seconds 5
        # sc start reddedildiyse bos yere beklemeye devam etme
        if (Get-ServisBaslatmaHatasi $svcSurec) { break }
    }
    if (-not $lokalMod) { sc.exe "\\$Sunucu" delete "DotNet_TempSvc" 2>$null | Out-Null }

    if (-not (Test-Path $exitFile)) {
        if ($lokalMod) {
            # Surec bitti ama sonuc dosyasi yok: kurulum scripti hic calismamis olabilir (AppLocker, CLM, imza politikasi)
            Yaz-Mesaj "[!] [$Sunucu] Kurulum scripti sonuc uretmedi (powershell cikis kodu: $yerelCikis). ExecutionPolicy/AppLocker engeli olabilir. Klasor: $uzakDir" "Red"
            Remove-Item "$uzakDir\yama.msu" -Force -ErrorAction SilentlyContinue
            return $null
        }
        Yaz-Mesaj "[!] [$Sunucu] Kurulum $sinirDk dakika icinde bitmedi$(Get-ServisBaslatmaHatasi $svcSurec). DISM hedefte hala calisiyor olabilir; surec durdurulmadi. Birkac dakika sonra yeniden tarayin, kurulmus gorunebilir. Klasor: $uzakDir" "Red"
        # DISM hala calisiyor olabilecegi icin paket SILINMEZ; elle temizlenmesi gerekir
        return $null
    }

    # --- Sonucu yorumla; bos/bozuk dosya basari sayilmaz (fail-closed) ---
    $gecenSure = [math]::Round(((Get-Date) - $baslangic).TotalSeconds)
    $hamKod = "$(Get-Content $exitFile -Raw)".Trim()
    if ($hamKod -notmatch '^-?\d+$') {
        Yaz-Mesaj "[!] [$Sunucu] HATA ($gecenSure sn): Cikis kodu okunamadi ('$hamKod'). Loglar: $uzakDir" "Red"
        Remove-Item "$uzakDir\yama.msu" -Force -ErrorAction SilentlyContinue
        Remove-Item "$uzakDir\*.cab" -Force -ErrorAction SilentlyContinue
        return $null
    }
    $exitCode = [int]$hamKod
    $hex = '0x{0:X8}' -f $exitCode

    switch ($exitCode) {
        { $_ -in 0, 3010 } {
            Yaz-Mesaj "[OK] [$Sunucu] BASARILI ($gecenSure sn): $($KB.ToUpper()) kuruldu (ExitCode: $exitCode)" "Green"
            # Basarili: gecici klasoru temizle
            Remove-Item $uzakDir -Recurse -Force -ErrorAction SilentlyContinue
        }
        { $_ -eq -1 } { Yaz-Mesaj "[!] [$Sunucu] HATA: Paket acildi ama $($KB.ToUpper()) .cab dosyasi bulunamadi. Loglar: $uzakDir" "Red" }
        { $_ -eq -2 } { Yaz-Mesaj "[!] [$Sunucu] HATA: expand ile .msu acilamadi. Log: $uzakDir\kurulum.log" "Red" }
        { $_ -eq -3 } { Yaz-Mesaj "[!] [$Sunucu] HATA: Hedefte dism.exe bulunamadi." "Red" }
        { $_ -eq -4 } { Yaz-Mesaj "[!] [$Sunucu] HATA: Hedefte yetersiz disk alani (buyuk paketlerde en az 4 GB bos alan gerekir). Paket: $boyutMB MB" "Red" }
        { $_ -eq -5 } { Yaz-Mesaj "[!] [$Sunucu] HATA: Paket acildi ama kurulabilir .cab bulunamadi (yalniz SSU/meta dosyalari). Loglar: $uzakDir" "Red" }
        { $_ -eq -6 } { Yaz-Mesaj "[!] [$Sunucu] HATA: dism.exe calistirilamadi (cikis kodu alinamadi). Kurulum YAPILMADI. Loglar: $uzakDir" "Red" }
        { $_ -in -8, -9 } { Yaz-Mesaj "[i] [$Sunucu] $($KB.ToUpper()) icin onceki turdan kalan basarili kayit kullanildi; kurulum tekrarlanmadi." "Yellow" }
        { $_ -eq -7 } { Yaz-Mesaj "[!] [$Sunucu] HATA: Kurulan paket beklenen $($KB.ToUpper()) degil. Kurulum dogrulanamadi, SYSVOL'deki dosyayi kontrol edin. Log: $uzakDir\adimlar.log" "Red" }
        { $_ -eq 50 } { Yaz-Mesaj "[!] [$Sunucu] HATA ($hex): DISM bu paketi kabul etmedi (ERROR_NOT_SUPPORTED). Paket bu surum icin olmayabilir. Log: $uzakDir\dism.log" "Red" }
        { $_ -eq -2146498530 } { Yaz-Mesaj "[!] [$Sunucu] HATA ($hex): Paket bu sisteme uygulanamiyor (yanlis build, .NET surumu veya ESU aboneligi yok). Log: $uzakDir\dism.log" "Red" }
        { $_ -eq -2146498525 } { Yaz-Mesaj "[!] [$Sunucu] HATA ($hex): Servicing Stack Update (SSU) eksik. Once ilgili SSU paketini kurun, sonra tekrar deneyin. Log: $uzakDir\dism.log" "Red" }
        { $_ -eq -2146498513 } { Yaz-Mesaj "[!] [$Sunucu] HATA ($hex): Bekleyen bir kurulum/reboot var; once sunucu yeniden baslatilmali. Log: $uzakDir\dism.log" "Red" }
        default { Yaz-Mesaj "[!] [$Sunucu] HATA ($gecenSure sn): Kurulum basarisiz (ExitCode: $exitCode / $hex). Log: $uzakDir\dism.log" "Red" }
    }
    # Basarisiz hallerde paket ve expand edilen .cab dosyalari silinir (LCU ~1 GB; hedefin diski dolmasin).
    # kurulum.log ve dism.log tani icin birakilir.
    if ($exitCode -notin 0, 3010) {
        Remove-Item "$uzakDir\yama.msu" -Force -ErrorAction SilentlyContinue
        Remove-Item "$uzakDir\*.cab" -Force -ErrorAction SilentlyContinue
    }
    return $exitCode
}

# --- Fonksiyon: kurulum sonuclarini sutunlara isler ve genel durumu tazeler ---
# Is biter bitmez cagrilir; boylece paralel asamada konsol kapansa bile rapor guncel kalir.
function Uygula-KurulumSonucu {
    param($Plan)
    foreach ($r in @($Plan.Sonuclar)) {
        if ($null -ne $r.Kod -and $r.Kod -eq -9) {
            # Onceki turdan kalan kayit 3010 idi: paket kurulu, reboot hala bekleniyor.
            $Plan.RebootGerekli = $true
            $Plan.Hedef.($r.Sutun) = "KURULDU (reboot bekliyor)"
        } elseif ($null -ne $r.Kod -and $r.Kod -eq -8) {
            # Onceki turdan kalan basarili kayit kullanildi: kurulum TEKRARLANMADI ve olcum YAPILMADI.
            # Gereksiz uretim reboot'u onerilmemesi icin RebootGerekli isaretlenmez; yeni tarama istenir.
            $Plan.Hedef.($r.Sutun) = "DOGRULANMADI (yeniden tarayin)"
        } elseif ($null -ne $r.Kod -and $r.Kod -in 0, 3010) {
            # Kurulum basarili. "KURULDU" yazilir ama GUNCEL DENMEZ: yamanin devreye girdigi
            # ancak reboot sonrasi UBR/dosya surumu yeniden okunarak dogrulanir.
            # Windows LCU her zaman reboot ister; DISM 3010 yerine 0 dondurse de reboot istenir.
            if ($r.Kod -eq 3010 -or $r.Tip -eq "LCU") { $Plan.RebootGerekli = $true }
            $Plan.Hedef.($r.Sutun) = "KURULDU (reboot bekliyor)"
        } else {
            # Basarisiz is: durum ZAFIYETLI kalir ve sunucu listeden dusmez (fail-closed)
            $Plan.BasarisizVar = $true
        }
    }
    $Plan.Hedef.Genel_Durum = Get-GenelDurum -NemesIIS $Plan.Hedef.NemesIIS_Durum -Oob $Plan.Hedef.CVE105519_Durum
}

# --- Fonksiyon: bir sunucudaki yamalari sirayla kurar, sonuc listesi dondurur ---
# Ayni kod hem ana akista (LOKAL veya tek sunucu) hem paralel is icinde calisir.
function Invoke-SunucuKurulumu {
    param([string]$Sunucu, [string]$Mimari, $Isler)
    $sonuc = @()
    foreach ($is in $Isler) {
        Yaz-Mesaj "  --- $($is.KB) ($($is.Tip)) ---" "Cyan"
        $kod = Install-YamaViaSMB -Sunucu $Sunucu -KB $is.KB -Mimari $Mimari -Tip $is.Tip -ZamanAsimiDk $is.Dk
        $sonuc += [PSCustomObject]@{ Sutun = $is.Sutun; Tip = $is.Tip; Kod = $kod }
    }
    return ,$sonuc
}

# --- Paralel kurulum isi: tek sunucunun tum yamalarini kurar, ekrana YAZMAZ ---
# Mesajlar toplanip is bitince ana akis tarafindan tek seferde yazilir.
$kurulumIsi = {
    param([string]$srv, [string]$mimari, $isler, [hashtable]$fnler, [hashtable]$ayarlar)

    # Fonksiyonlarin bekledigi script kapsami degiskenleri
    $sysvolPath = $ayarlar.SysvolPath
    $lokalMod = $false
    # Paralel iste ilerleme satiri yazilmaz; ana akis tek elden yazar
    $paralelIs = $true
    # Yalniz LOKAL modda kullanilir; burada $lokalMod $false oldugu icin okunmaz
    $yerelPaketKlasoru = $null
    $uzatmaAdimiDk = $ayarlar.UzatmaAdimiDk
    $enFazlaUzatmaDk = $ayarlar.EnFazlaUzatmaDk
    $ilerlemeAraligiSn = $ayarlar.IlerlemeAraligiSn
    $ilkIlerlemeSn = $ayarlar.IlkIlerlemeSn

    # Ekran yerine listeye yazan Yaz-Mesaj surumu
    $mesajlar = New-Object System.Collections.ArrayList
    function Yaz-Mesaj { param([string]$Mesaj, [string]$Renk = "Gray") [void]$mesajlar.Add([PSCustomObject]@{ M = $Mesaj; R = $Renk }) }

    # Ana scriptteki fonksiyonlari bu calisma alaninda tanimla (kod tekrari yok)
    foreach ($ad in $fnler.Keys) { Set-Item -Path "function:$ad" -Value ([scriptblock]::Create($fnler[$ad])) }

    $bas = Get-Date
    $sonuc = Invoke-SunucuKurulumu -Sunucu $srv -Mimari $mimari -Isler $isler
    return [PSCustomObject]@{ Sunucu = $srv; Sonuclar = $sonuc; Mesajlar = @($mesajlar); Sure = ((Get-Date) - $bas) }
}

# --- Calisma modu: L = bu sunucuda (lokal), U = sunucu listesini uzaktan tara ---
Write-Host ""
Write-Host "[?] Calisma modu secimi:" -ForegroundColor Cyan
Write-Host "    L = LOKAL : yalniz BU sunucuya kurulum yapilir (445 gerekmez)" -ForegroundColor Gray
Write-Host "    U = UZAK  : rapordaki sunuculara 445/SMB uzerinden kurulum yapilir" -ForegroundColor Gray
Write-Host "    Not: bu script sunucular.txt OKUMAZ; hangi sunucuda ne eksik bilgisi RAPORDAN gelir." -ForegroundColor DarkGray
Write-Host "    DotNet_1_Tarama.ps1 hangi modda calistirildiysa burada AYNI mod secilmelidir." -ForegroundColor DarkGray
$modSecim = "$(Read-Host "Mod (L / U, bos = U)")".Trim()
$lokalMod = ($modSecim -match '^[Ll]$')
Write-Host ""
if ($lokalMod) {
    # LOKAL modda ciktilar Temp altina yazilir: her sunucuda kalici bir klasor birakmamak icin.
    # Rapor CSV'si ve kurulum logu buraya gider; sunucuda C:\DotNet_Kontrol olusturulmaz.
    $anaKlasor = "C:\Windows\Temp"
    Write-Host "[*] LOKAL mod: $env:COMPUTERNAME kontrol edilecek." -ForegroundColor Cyan
} else {
    Write-Host "[*] UZAK mod: sunucu listesi 445/SMB uzerinden taranacak." -ForegroundColor Cyan
}

# --- Calisma klasoru yoksa olustur ---
if (-not (Test-Path $anaKlasor)) { New-Item -Path $anaKlasor -ItemType Directory -Force | Out-Null }

# --- Ciktilar "sonuc" alt klasorune: kok klasor betiklerle kalabalik olmasin ---
[void](Initialize-SonucKlasoru -Kok $anaKlasor)

# --- Rapor secimi: klasordeki EN YENI DotNet_Kontrol_Raporu_*.csv ---
$sonRapor = Get-CiktiDosyalari -Desen "DotNet_Kontrol_Raporu_*.csv" |
    Where-Object { $_.Name -match '^DotNet_Kontrol_Raporu_\d{8}_\d{4}\.csv$' } | Sort-Object Name -Descending | Select-Object -First 1
# Eski NemesIIS raporlari bilerek yoksayilir: sutun duzeni farkli, iki CVE bilgisi yok
$eskiRaporVar = @(Get-CiktiDosyalari -Desen "NemesIIS_Tarama_Raporu_*.csv")
if ($eskiRaporVar.Count -gt 0) {
    Write-Host "[i] Eski NemesIIS raporlari ($($eskiRaporVar.Count) dosya) yoksayildi; bu script yalniz DotNet_Kontrol_Raporu_*.csv okur." -ForegroundColor DarkGray
}
if (-not $sonRapor) {
    # Arama iki yere birden bakar; tek klasor yazmak eski raporlari kokte olan
    # operatoru yanlis sonuca goturur.
    $bakilanYerler = if ($sonucKlasor -ne $anaKlasor) { "$sonucKlasor ve $anaKlasor" } else { $sonucKlasor }
    Write-Host "[!] HATA: $bakilanYerler klasorunde tarama raporu yok." -ForegroundColor Red
    Write-Host "    Once DotNet_1_Tarama.ps1 calistirilmalidir; bu script hangi sunucuda ne eksik bilgisini rapordan okur." -ForegroundColor DarkGray
    return
}

# --- TAZELIK KAPISI: rapor zamani dosya adindan okunur (dosya sonradan guncellense de degismez) ---
$taramaZamani = $null
try { $taramaZamani = [datetime]::ParseExact(($sonRapor.BaseName -replace '^DotNet_Kontrol_Raporu_', ''), 'yyyyMMdd_HHmm', $null) } catch { }
if ($null -eq $taramaZamani) {
    # Zaman okunamadiysa raporun ne kadar eski oldugu BILINMEZ -> bayat sayilir (fail-closed)
    Write-Host "[!] HATA: Rapor zamani dosya adindan okunamadi: $($sonRapor.Name)" -ForegroundColor Red
    Write-Host "    Dosya adi degistirilmis olabilir. DotNet_1_Tarama.ps1 ile yeni tarama yapin." -ForegroundColor DarkGray
    return
}
$raporYasiSaat = ((Get-Date) - $taramaZamani).TotalHours
# GELECEK TARIHLI RAPOR REDDEDILIR: yas negatif olursa "24 saatten eski" kontrolu false kalir
# ve dosya adi sirasi (Descending) onu zaten en basa koyar. Boyle bir dosya ya saat hatasindan
# ya da elle olusturulmustur; ikisi de guvenilmez.
if ($raporYasiSaat -lt -0.1) {
    Write-Host "[!] HATA: Rapor tarihi GELECEKTE: $($taramaZamani.ToString('dd.MM.yyyy HH:mm'))" -ForegroundColor Red
    Write-Host "    Sunucu saati yanlis olabilir veya dosya elle olusturulmus olabilir." -ForegroundColor DarkGray
    Write-Host "    Bu dosya adi siralamada hep en basta geldigi icin, klasorde gecerli bir rapor olsa bile" -ForegroundColor DarkGray
    Write-Host "    o okunamaz. Dosyayi klasorden KALDIRIN ya da DotNet_1_Tarama.ps1 ile yeni tarama yapin." -ForegroundColor DarkGray
    Write-Host "    Dosya: $($sonRapor.FullName)" -ForegroundColor DarkGray
    return
}
$zamanMetni = "$($taramaZamani.ToString('dd.MM.yyyy HH:mm')), $([int]$raporYasiSaat) saat once"
Write-Host ""
Write-Host "[i] Rapor: $($sonRapor.FullName) ($zamanMetni)" -ForegroundColor Cyan
if ($raporYasiSaat -gt $raporEnFazlaSaat) {
    Write-Host "[!] HATA: Rapor $raporEnFazlaSaat saatten eski, kullanilmaz." -ForegroundColor Red
    Write-Host "    Bu surede yama baska bir yoldan kurulmus ya da sunucu degismis olabilir;" -ForegroundColor DarkGray
    Write-Host "    kurulu bir paket tekrar kurulmaya calisilirsa DISM reddeder (0x800F081E)." -ForegroundColor DarkGray
    Write-Host "    DotNet_1_Tarama.ps1 ile yeni tarama yapin." -ForegroundColor DarkGray
    return
}
$raporYolu = $sonRapor.FullName
$rapordanDevam = $true

# --- Kurulum logu (her calistirmada yeni dosya) ---
$logYolu = Join-Path $sonucKlasor "DotNet_Kontrol_Kurulum_Log_$zamanDamgasi.txt"


try {
    # Tarihli sutun basliklari ic isimlere cevrilir, sonra eksik sutun kontrolu yapilir
    $sonuclar = @(Convert-RaporBasliklari (@(Import-Csv -Path $raporYolu -ErrorAction Stop)))
} catch {
    Write-Host "[!] HATA: Rapor okunamadi ($($_.Exception.Message)). Yeni tarama icin scripti tekrar calistirip Y secin." -ForegroundColor Red; return
}
# Bos rapor: sutun kontrolu icin satir gerekir, yoksa temiz cikis yapilir
if ($sonuclar.Count -eq 0) {
    Write-Host "[!] HATA: Rapor bos ($raporYolu). Yeni tarama yapin (Y)." -ForegroundColor Red; return
}
# Sutun dogrulamasi: yeni formatta olmayan bir CSV ile devam edilirse kurulum mantigi coker
# (Sutun VAR ama hucre BOS olabilir; bos Genel Durum hicbir filtreye takilmaz, asagida kapatilir.)
$eksikSutun = @("Sunucu","Mimari","IsletimSistemi","OS_Build","NemesIIS_KB","NemesIIS_Durum","CVE105519_KB","CVE105519_Durum","Genel_Durum","Sistem_Reboot") |
    Where-Object { $_ -notin $sonuclar[0].PSObject.Properties.Name }
if ($eksikSutun.Count -gt 0) {
    Write-Host "[!] HATA: Rapor yeni formatta degil, eksik sutunlar: $($eksikSutun -join ', '). Yeni tarama yapin (Y)." -ForegroundColor Red; return
}
# Genel Durum sutunu CSV'den oldugu gibi kullanilmaz, iki zafiyet sutunundan YENIDEN HESAPLANIR.
# Boylece elle duzenlenmis dosyadaki bos, bosluklu veya taninmayan hucreler ("ok", " ZAFIYETLI")
# sessizce suzgecten dusmez; Get-GenelDurum taninmayan tarafi BILINMIYOR sayar.
$degisenDurum = 0
foreach ($satir in $sonuclar) {
    $eskiDurum = "$($satir.Genel_Durum)"
    $yeniDurum = Get-GenelDurum -NemesIIS "$($satir.NemesIIS_Durum)" -Oob "$($satir.CVE105519_Durum)"
    if ($eskiDurum -ne $yeniDurum) { $satir.Genel_Durum = $yeniDurum; $degisenDurum++ }
}
if ($degisenDurum -gt 0) {
    Write-Host "[i] Rapordaki $degisenDurum satirin Genel Durum degeri zafiyet sutunlarindan yeniden hesaplandi." -ForegroundColor DarkGray
}
Write-Host "[*] Rapordan devam: $($sonuclar.Count) sunucu kaydi yuklendi, tarama atlandi." -ForegroundColor Cyan
# Kurulum sonuclari AYNI dosyaya yazilir; dosya yeni 14 sutunlu duzene gecer.
Write-Host "[i] Kurulum sonuclari ayni dosyaya yazilacak: $(Split-Path $raporYolu -Leaf)" -ForegroundColor DarkGray
Write-Host "[i] Dosya yeni duzene (14 sutun) gecer; eski bir raporsa icindeki baslangic/bitis/sure sutunlari silinir." -ForegroundColor DarkGray
Write-Host "[i] Zafiyet tarihleri: NemesIIS = $nemesIISTarihi, CVE-2026-105519 = $oobTarihi" -ForegroundColor DarkGray
Write-Host ""

# Uzak modda kullanilmaz; yine de TANIMLI olmasi icin burada olusturulur. Asagidaki
# kosul -or ile kisa devre yapar ama tanimsiz degiskene guvenmek kirilgandir.
$lokalIzinli = New-Object System.Collections.Hashtable ([StringComparer]::OrdinalIgnoreCase)

# --- LOKAL MOD: rapordan YALNIZ bu makinenin satiri alinir ---
# NEDEN (kritik): lokal modda rapor C:\Windows\Temp'ten okunur. Orada baska bir makinenin
# ya da tum filonun raporu bulunabilir. Suzgec olmadan "tumu" secildiginde 40 sunucunun
# KB'si sirayla BU makineye kurulmaya calisilir ve makine yeniden baslatilir.
# Orijinal tek-script surumunde lokal modda "rapordan devam" yolu HIC yoktu; bolunmeyle
# ortaya cikan bu yol bu yuzden makine adiyla sinirlandirilir.
if ($lokalMod) {
    $buMakine = $env:COMPUTERNAME
    $kendiSatirlar = @($sonuclar | Where-Object {
        $ad = "$($_.Sunucu)".Trim()
        # Rapor "ORNEK-SRV01", "ornek-srv01.ornek.local" veya "ALAN\ORNEK-SRV01" bicimlerinde olabilir
        if ($ad -like "*\*") { $ad = $ad.Split('\')[-1] }
        $ad.Split('.')[0] -eq $buMakine
    })
    if ($kendiSatirlar.Count -eq 0) {
        Write-Host "[!] HATA: Raporda bu makinenin ($buMakine) satiri yok." -ForegroundColor Red
        Write-Host "    Rapor baska bir makineye ait olabilir. Bu sunucuda DotNet_1_Tarama.ps1 (L modu) calistirin." -ForegroundColor DarkGray
        return
    }
    if ($kendiSatirlar.Count -lt $sonuclar.Count) {
        Write-Host "[i] LOKAL mod: rapordaki $($sonuclar.Count) satirdan yalniz bu makinenin ($buMakine) satiri kullanilacak." -ForegroundColor DarkGray
    }
    # RAPOR KISALTILMAZ. Onceki surum $sonuclar'i tek satira indiriyordu ve ayni dosyaya
    # geri yaziyordu: filo raporunun bir kopyasi bu klasordeyse 40 satirlik rapor 1 satira
    # inip diskte oyle kaliyor, digerlerindeki ZAFIYETLI bilgisi kayboluyordu.
    # Bunun yerine rapor oldugu gibi kalir, YALNIZ aksiyon listesi bu makineyle sinirlanir.
    foreach ($ks in $kendiSatirlar) { $lokalIzinli["$($ks.Sunucu)".Trim()] = $true }
}

# --- Paket envanteri: eksik paket uyarisi sunucu secilmeden ONCE gorulmelidir ---
Test-PaketEksikligi -Sonuclar $sonuclar



# --- 4. Aksiyon gereken sunucular: sunucu secilir, eksik HER IKI yama sirayla kurulur, reboot bir kez sorulur ---
# Bu turda islenen sunucular tekrar listeye girmesin (sonsuz dongu olmasin)
$islenen = @{}
# Olculemedigi icin atlanan sunucu sayisi: kapanis satirinin rengini bu belirler
$olculemeyenSayi = 0
while ($true) {
    # Aksiyon gerekenler: zafiyetli VEYA yamasi kurulu ama reboot bekleyen (yama devrede degil) sunucular
    # LOKAL modda yalniz BU makinenin satirlari islenebilir (bkz. yukaridaki $lokalIzinli).
    $hedefSunucular = @($sonuclar | Where-Object {
        ($_.Genel_Durum -like "*ZAFIYET*" -or $_.Genel_Durum -like "*REBOOT BEKLIYOR*") -and
        (-not $islenen.ContainsKey($_.Sunucu)) -and
        ((-not $lokalMod) -or $lokalIzinli.ContainsKey("$($_.Sunucu)".Trim()))
    })
    if ($hedefSunucular.Count -eq 0) {
        # Bu satir bir kez yazilir. Yeni taramanin ILK turunda yazilmaz: tarama ozeti
        # "Aksiyon gerektiren sunucu yok." cumlesini zaten yazdi (rapordan devamda ozet yok).
        # FAIL-CLOSED: olculemedigi icin atlanan sunucu varsa bu satir YESIL olamaz.
        # Atlanan sunucu $islenen'e yazildigi icin listeden duser; "aksiyon kalmadi"
        # cumlesi o sunuculari olculmus ve temiz gibi gosterirdi.
        if ($olculemeyenSayi -gt 0) {
            Write-Host "[!] Aksiyon listesi bosaldi, ancak $olculemeyenSayi sunucu OLCULEMEDI ve atlandi." -ForegroundColor Yellow
            Write-Host "    Bu sunucular GUNCEL SAYILMAZ. Sebepleri kurulum logunda: $logYolu" -ForegroundColor Yellow
            Write-Host "    Erisim sorunu giderildikten sonra scripti tekrar calistirin." -ForegroundColor DarkGray
        } elseif ($islenen.Count -gt 0 -or $rapordanDevam) {
            Write-Host "[OK] Aksiyon bekleyen sunucu kalmadi." -ForegroundColor Green
        }
        break
    }
    Write-Host "[!] Aksiyon bekleyen $($hedefSunucular.Count) sunucu:" -ForegroundColor Red

    # --- Zafiyetli sunuculari numarali tablo olarak listele (hangi sunucuda hangi yama eksik) ---
    $no = 0
    $hedefSunucular | ForEach-Object {
        $no++
        $eksik = @()
        if ($_.NemesIIS_Durum -eq "ZAFIYETLI") { $eksik += ($_.NemesIIS_KB -split ' ')[0] }
        if ($_.CVE105519_Durum -eq "ZAFIYETLI") { $eksik += ($_.CVE105519_KB -split ' ')[0] }
        # Kurulacak yama yoksa sunucu yalniz yeniden baslatma bekliyordur.
        # Analiz, yamanin yalniz ISCI SURECTE devrede olmadigini tespit ettiyse KB metnine
        # "recycle" notunu yazar; o notu BURAYA tasiriz, cunku operator yalniz bu tabloyu
        # gorur ve canli bir web sunucusunu gereksiz yeniden baslatmamalidir.
        $eksikMetni = if ($eksik.Count -gt 0) { $eksik -join " + " }
                      elseif ("$($_.NemesIIS_KB)" -like "*recycle*") { "app pool recycle (veya yeniden baslatma)" }
                      else { "yalniz yeniden baslatma" }
        [PSCustomObject]@{ No = $no; Sunucu = $_.Sunucu; IsletimSistemi = $_.IsletimSistemi; OS_Build = $_.OS_Build; Yapilacak = $eksikMetni }
    } | Format-Table -AutoSize | Out-Host

    # --- Secim: "1,3,5-8" / "T" = tumu / bos = cikis; gecersiz giriste tekrar sorar ---
    $secilenler = @()
    $adet = $hedefSunucular.Count
    while ($true) {
        $soruMetni = if ($adet -eq 1) { "Devam icin 1 yazin (bos = cikis)" } else { "Islem yapilacak numaralar (ornek: 1,3,5-8 | T = tumu | bos = cikis)" }
        $giris = "$(Read-Host $soruMetni)".Trim()
        if (-not $giris) { break }
        if ($giris -match '^[Tt]$') { $secilenler = $hedefSunucular; break }

        $numaralar = @(); $hatali = @()
        foreach ($parca in ($giris -split '[,; ]+' | Where-Object { $_ })) {
            if ($parca -match '^([0-9]{1,6})-([0-9]{1,6})$') {
                # Aralik: ters yazildiysa duzelt, sinir disindaysa hatali say
                $bas = [int]$Matches[1]; $son = [int]$Matches[2]
                if ($bas -gt $son) { $bas, $son = $son, $bas }
                if ($bas -lt 1 -or $son -gt $adet) { $hatali += $parca } else { $numaralar += $bas..$son }
            } elseif ($parca -match '^[0-9]{1,6}$') {
                # Tek numara
                if ([int]$parca -lt 1 -or [int]$parca -gt $adet) { $hatali += $parca } else { $numaralar += [int]$parca }
            } else {
                $hatali += $parca
            }
        }
        if ($hatali.Count -gt 0) {
            Write-Host "[!] Gecersiz giris: $($hatali -join ', ') (1-$adet arasi numara, bosluksuz aralik ornek 5-8, veya T yazin). Tekrar deneyin." -ForegroundColor Red
            continue
        }
        # Tekrarlari ayikla, numaralari sunuculara cevir
        $secilenler = @($numaralar | Sort-Object -Unique | ForEach-Object { $hedefSunucular[$_ - 1] })
        break
    }

    # --- Bos secim: scriptten cik ---
    if ($secilenler.Count -eq 0) { Write-Host "[i] Cikis yapildi." -ForegroundColor Cyan; break }

    # ===== KURULUM ONCESI YENIDEN OLCUM (ONAYDAN ONCE YAPILIR) =====
    # SIRA ONEMLI: olcum ONAY sorusundan ONCE yapilir. Daha onceki halinde onay BAYAT rapora
    # gore aliniyordu: rapor "yalniz yeniden baslatma" derken taze olcum ZAFIYETLI bulursa,
    # operatorun hic onaylamadigi bir DISM kurulumu yapiliyordu ($topluRebootOnayi true
    # oldugu icin sunucu basina reboot sorusu da atlaniyordu).
    # Olcum YAPILAMAZSA sunucu bu turda ATLANIR (fail-closed) ve $islenen'e yazilir; aksi
    # halde listeye tekrar girip sonsuz dongu olusur.
    $olcumAlanlari = @("Erisim","IIS_Kurulu","IsletimSistemi","OS_Build","Mimari","DotNet4","DotNet35",
                       "NemesIIS_KB","NemesIIS_Durum","CVE105519_KB","CVE105519_Durum","Sistem_Reboot")
    Write-Host ""
    Write-Host "[*] Kurulum oncesi $($secilenler.Count) sunucu yeniden olculuyor (rapor $([int]$raporYasiSaat) saat eski)..." -ForegroundColor Cyan
    Write-Host "    Sunucu basina ust sinir $sunucuBasinaSureDk dk; olculemeyen sunucu atlanir." -ForegroundColor DarkGray
    $olcumGecenler = New-Object System.Collections.ArrayList
    $olcumSira = 0
    foreach ($olcumHedefi in $secilenler) {
        $olcumSira++
        Write-Host "    [$olcumSira/$($secilenler.Count)] $($olcumHedefi.Sunucu) ..." -ForegroundColor DarkGray -NoNewline
        $taze = Invoke-TekSunucuTaramasi -Sunucu $olcumHedefi.Sunucu -Lokal:$lokalMod
        if ($null -eq $taze) {
            Write-Host " OLCULEMEDI, atlandi" -ForegroundColor Yellow
            Add-Content -Path $logYolu -Value "$(Get-Date -Format 'HH:mm:ss') - $($olcumHedefi.Sunucu): kurulum oncesi olcum basarisiz, atlandi" -ErrorAction SilentlyContinue
            $islenen[$olcumHedefi.Sunucu] = $true
            $olculemeyenSayi++
            continue
        }
        # Taze sonucta alan EKSIKSE sessizce bayat deger birakilmaz: olcum basarisiz sayilir.
        # Aksi halde taze ve bayat veri karisir; karisimdan cikan karar olculmus sayilamaz.
        $eksikAlan = @($olcumAlanlari | Where-Object { @($taze.PSObject.Properties.Name) -notcontains $_ })
        if ($eksikAlan.Count -gt 0) {
            Write-Host " OLCUM EKSIK ($($eksikAlan -join ', ')), atlandi" -ForegroundColor Yellow
            Add-Content -Path $logYolu -Value "$(Get-Date -Format 'HH:mm:ss') - $($olcumHedefi.Sunucu): olcumde eksik alan ($($eksikAlan -join ', ')), atlandi" -ErrorAction SilentlyContinue
            $islenen[$olcumHedefi.Sunucu] = $true
            $olculemeyenSayi++
            continue
        }
        # Rapor satiri taze olcumle guncellenir; Genel Durum iki zafiyet sutunundan URETILIR.
        # "Sunucu" alani BILEREK kopyalanmaz: rapordaki ad (IP/FQDN olabilir) korunur.
        foreach ($alan in $olcumAlanlari) {
            if (@($olcumHedefi.PSObject.Properties.Name) -contains $alan) { $olcumHedefi.$alan = $taze.$alan }
        }
        $olcumHedefi.Genel_Durum = Get-GenelDurum -NemesIIS "$($olcumHedefi.NemesIIS_Durum)" -Oob "$($olcumHedefi.CVE105519_Durum)"
        if ($olcumHedefi.Genel_Durum -notlike "*ZAFIYET*" -and $olcumHedefi.Genel_Durum -notlike "*REBOOT BEKLIYOR*") {
            # DIKKAT: "aksiyon gerekmiyor" cumlesi YALNIZ gercekten temiz cikan hal icin.
            # BILINMIYOR / KONTROL EDILEMEDI gibi haller olculemedi demektir, temiz demek degil.
            $durumMetni = "$($olcumHedefi.Genel_Durum)".Trim()
            if ($durumMetni -eq "GUNCEL" -or $durumMetni -like "KAPSAM DISI*") {
                Write-Host " $durumMetni, aksiyon gerekmiyor" -ForegroundColor (Get-DurumRengi $durumMetni)
            } else {
                Write-Host " $durumMetni - KURULUM YAPILMIYOR, elle inceleyin" -ForegroundColor (Get-DurumRengi $durumMetni)
            }
            continue
        }
        Write-Host " $($olcumHedefi.Genel_Durum)" -ForegroundColor (Get-DurumRengi "$($olcumHedefi.Genel_Durum)")
        [void]$olcumGecenler.Add($olcumHedefi)
        # Her sunucudan SONRA yazilir: olcum uzun surer ve Ctrl+C ile kesilirse o ana
        # kadarki taze olcumler kaybolmasin (dongu sonundaki tek yazim yetmiyordu).
        [void](Export-Rapor -Sonuclar $sonuclar -Yol $raporYolu -Sessiz)
    }
    # Taze olcum rapora yazilir: sonraki tur ve sonraki calistirma bunu gorur.
    [void](Export-Rapor -Sonuclar $sonuclar -Yol $raporYolu -Sessiz)
    $secilenler = @($olcumGecenler)
    if ($secilenler.Count -eq 0) {
        Write-Host "[i] Yeniden olcum sonrasi islem yapilacak sunucu kalmadi." -ForegroundColor Cyan
        Write-Host ""
        continue
    }

    # --- Son onay: secilen sunucularin adlarini goster; E degilse listeye don ---
    Write-Host ""
    Write-Host "[?] Secilen $($secilenler.Count) sunucu: $(($secilenler | ForEach-Object { $_.Sunucu }) -join ', ')" -ForegroundColor Yellow
    # --- Secilenlerde kurulacak yama yoksa bu onayin kendisi yeniden baslatma onayidir:
    #     $topluRebootOnayi ile sunucu basina ikinci kez sorulmaz ---
    $topluRebootOnayi = (@($secilenler | Where-Object { $_.NemesIIS_Durum -eq "ZAFIYETLI" -or $_.CVE105519_Durum -eq "ZAFIYETLI" }).Count -eq 0)
    if ($topluRebootOnayi) {
        Write-Host "[i] Kurulacak yama yok; yalniz yeniden baslatma yapilacak (60 sn uyarili)." -ForegroundColor Yellow
        if ($lokalMod) {
            Write-Host "[!] DIKKAT: bu sunucu yeniden baslatilacak, oturumunuz kapanacak." -ForegroundColor Red
        }
        $onay = Read-Host "Yeniden baslatilsin mi? (E/H)"
    } else {
        $kurulumYeri = if ($lokalMod) { "BU sunucuda" } else { "secilen sunucularda 445/SMB uzerinden" }
        Write-Host "[i] Eksik yamalar $kurulumYeri sirayla kurulur (once .NET, sonra Windows LCU), reboot sunucu basina BIR kez sorulur." -ForegroundColor Yellow
        $onay = Read-Host "Islem baslatilsin mi? (E/H)"
    }
    if ($onay -notmatch "^[Ee]") { Write-Host "[i] Iptal edildi, listeye donuluyor." -ForegroundColor Cyan; Write-Host ""; continue }

    Add-Content -Path $logYolu -Value "$(Get-Date -Format 'HH:mm:ss') - Secilen sunucular: $(($secilenler | ForEach-Object { $_.Sunucu }) -join ', ')"
    # Zamanlama: kurulumun sunucu basina ne kadar surdugu olculur (planlama icin)
    $turBaslangic = Get-Date
    $sunucuSureleri = @()
    # ===== 0. ASAMA: BEKLEYEN YENIDEN BASLATMA KARARI =====
    # Yalniz BEKLEYEN YENIDEN BASLATMASI OLAN sunucular icin sorulur; digerleri hic sorulmadan kurulur.
    # Birden fazla sunucu varsa once toplu karar sunulur, istenirse tek tek sorulur.
    $rebootKarari = @{}
    $bekleyenler = @($secilenler | Where-Object {
        ($_.NemesIIS_Durum -eq "ZAFIYETLI" -or $_.CVE105519_Durum -eq "ZAFIYETLI") -and
        "$($_.Sistem_Reboot)" -like "VAR*"
    })
    if ($bekleyenler.Count -gt 0) {
        Write-Host ""
        Write-Host "[!] Secilen $($secilenler.Count) sunucudan $($bekleyenler.Count) tanesinde bekleyen yeniden baslatma var:" -ForegroundColor Yellow
        foreach ($b in $bekleyenler) {
            # Sistem_Reboot degeri "VAR (kaynak)" bicimindedir; yalniz kaynak yazilir
            $bKaynak = "$($b.Sistem_Reboot)" -replace '^VAR \(', '' -replace '\)$', ''
            Write-Host "      $($b.Sunucu)  (kaynak: $bKaynak)" -ForegroundColor Yellow
        }
        Write-Host "      Digerlerinde bekleyen yeniden baslatma yok, onlara bu soru sorulmaz." -ForegroundColor DarkGray
        Write-Host "      Kurulum cogu zaman yine calisir; DISM reddederse 0x800f082F doner." -ForegroundColor DarkGray

        if ($bekleyenler.Count -eq 1) {
            # Tek sunucu: dogrudan o sunucunun karari
            $tekSec = "$(Read-Host "  $($bekleyenler[0].Sunucu) icin: R = once yeniden baslat | K = yine de kur | A = atla (bos = K)")".Trim()
            $rebootKarari[$bekleyenler[0].Sunucu] = if ($tekSec -match '^[RrAa]$') { $tekSec.ToUpper() } else { "K" }
        } else {
            # Coklu: once hepsi icin tek karar; S secilirse sunucu basina sorulur
            $topluSec = "$(Read-Host "  HEPSI icin: R = once yeniden baslat | K = yine de kur | A = atla | S = tek tek sor (bos = K)")".Trim()
            if ($topluSec -match '^[Ss]$') {
                foreach ($b in $bekleyenler) {
                    $bSec = "$(Read-Host "  $($b.Sunucu) icin: R | K | A (bos = K)")".Trim()
                    $rebootKarari[$b.Sunucu] = if ($bSec -match '^[RrAa]$') { $bSec.ToUpper() } else { "K" }
                }
            } else {
                $hepsiKarar = if ($topluSec -match '^[RrAa]$') { $topluSec.ToUpper() } else { "K" }
                foreach ($b in $bekleyenler) { $rebootKarari[$b.Sunucu] = $hepsiKarar }
            }
        }
    }

    # ===== 1. ASAMA: PLAN (etkilesimli) =====
    # Kurulacak isler belirlenir, bekleyen sistem reboot'u sorulari BURADA sorulur.
    # Paralel kurulum sirasinda soru sorulamayacagi icin tum sorular once alinir.
    $planlar = @()
    foreach ($hedef in $secilenler) {
        $srv = $hedef.Sunucu

        # Bu sunucuda kurulacak isler: sira onemli (once kucuk .NET paketi, sonra buyuk Windows LCU)
        $isler = @()
        if ($hedef.NemesIIS_Durum -eq "ZAFIYETLI") {
            $isler += [PSCustomObject]@{ KB = ($hedef.NemesIIS_KB -split ' ')[0]; Tip = "DOTNET"; Sutun = "NemesIIS_Durum"; Dk = $dotnetKurulumDk }
        }
        if ($hedef.CVE105519_Durum -eq "ZAFIYETLI") {
            $isler += [PSCustomObject]@{ KB = ($hedef.CVE105519_KB -split ' ')[0]; Tip = "LCU"; Sutun = "CVE105519_Durum"; Dk = $lcuKurulumDk }
        }

        # Reboot YALNIZ bizim yamamiz icin istenir; sunucudaki bekleyen sistem reboot'u buraya girmez.
        # "KURULDU (yeniden baslatma planlandi)" eslenmez, yoksa ayni sunucuya her turda shutdown gonderilirdi.
        $rebootGerekli = ($hedef.NemesIIS_Durum -like "KURULDU (reboot bekliyor)*" -or
                          $hedef.CVE105519_Durum -like "KURULDU (reboot bekliyor)*")
        $atlandi = $false
        $basarisizVar = $false

        # --- 0. asamada alinan bekleyen-yeniden-baslatma karari uygulanir (burada soru sorulmaz) ---
        if ($isler.Count -gt 0 -and $rebootKarari.ContainsKey($srv)) {
            if ($rebootKarari[$srv] -eq "R") {
                $rbOnce = Restart-SunucuViaSMB -Hedef $srv -GecikmeSn 60
                if ($rbOnce -eq "PLANLANDI") { $hedef.Sistem_Reboot = "YOK" }
                Write-Log "[i] [$srv] Yama kurulmadi; yeniden baslatma sonrasi tekrar tarayin." "Yellow"
                $isler = @(); $atlandi = $true; $rebootGerekli = $false
            } elseif ($rebootKarari[$srv] -eq "A") {
                Write-Log "[i] [$srv] Atlandi (bekleyen yeniden baslatma)." "Yellow"
                $isler = @(); $atlandi = $true; $rebootGerekli = $false
            }
        }

        # --- Guvenlik agi: ne kurulacak yama ne gereken reboot kaldiysa sunucu islendi sayilmaz ---
        if ($isler.Count -eq 0 -and -not $rebootGerekli -and -not $atlandi) {
            Write-Log "[!] [$srv] Kurulacak yama ve gereken yeniden baslatma bulunamadi; durum degismedi, yeniden tarayin." "Yellow"
            $basarisizVar = $true
        }

        $planlar += [PSCustomObject]@{
            Hedef = $hedef; Sunucu = $srv; Mimari = $hedef.Mimari; Isler = $isler
            RebootGerekli = $rebootGerekli; Atlandi = $atlandi; BasarisizVar = $basarisizVar
            Sonuclar = @(); Sure = [TimeSpan]::Zero
        }
    }

    # ===== 2. ASAMA: KURULUM =====
    # Paket klasoru burada kesinlesir; paralel islere bu deger aktarilir.
    $kurulacakVar = @($planlar | Where-Object { $_.Isler.Count -gt 0 }).Count -gt 0
    if ($kurulacakVar -and -not (Get-PaketKlasoru)) {
        Write-Host "[!] Paket klasoru verilmedi; kurulum yapilamaz. Yalniz yeniden baslatma islemleri surecek." -ForegroundColor Red
        foreach ($plan in $planlar) { $plan.Isler = @(); $plan.BasarisizVar = $true }
    }
    # UZAK modda birden fazla sunucu varsa ayni anda en fazla $esZamanliKurulum sunucuda calisir.
    # LOKAL modda veya tek sunucuda havuz kurmaya gerek yoktur, dogrudan calistirilir.
    $kurulacak = @($planlar | Where-Object { $_.Isler.Count -gt 0 })
    if ($kurulacak.Count -gt 0) {
        if ($lokalMod -or $kurulacak.Count -eq 1) {
            $kSayac = 0
            foreach ($plan in $kurulacak) {
                $kSayac++
                Write-Host ""
                Write-Host "=== [$kSayac/$($kurulacak.Count)] $($plan.Sunucu) - $($plan.Isler.Count) yama: $(($plan.Isler | ForEach-Object { $_.KB }) -join ', ') ===" -ForegroundColor Cyan
                $isBas = Get-Date
                $plan.Sonuclar = Invoke-SunucuKurulumu -Sunucu $plan.Sunucu -Mimari $plan.Mimari -Isler $plan.Isler
                $plan.Sure = (Get-Date) - $isBas
                # Sonuc hemen islenir ve rapora yazilir (kesinti olursa veri kaybolmasin)
                Uygula-KurulumSonucu -Plan $plan
                [void](Export-Rapor -Sonuclar $sonuclar -Yol $raporYolu)
            }
        } else {
            Write-Host ""
            Write-Host "[*] Kurulum basliyor: $($kurulacak.Count) sunucu, ayni anda en fazla $esZamanliKurulum" -ForegroundColor Cyan

            # Paralel ise tasinacak fonksiyonlar ve ayarlar
            $fnler = @{
                'Invoke-ViaSMBService'     = ${function:Invoke-ViaSMBService}.ToString()
                'Get-ServisBaslatmaHatasi' = ${function:Get-ServisBaslatmaHatasi}.ToString()
                'Format-Sure'              = ${function:Format-Sure}.ToString()
                'Install-YamaViaSMB'       = ${function:Install-YamaViaSMB}.ToString()
                'Invoke-SunucuKurulumu'    = ${function:Invoke-SunucuKurulumu}.ToString()
                'Get-DosyaUzunlugu'        = ${function:Get-DosyaUzunlugu}.ToString()
                'Get-IlerlemeImzasi'       = ${function:Get-IlerlemeImzasi}.ToString()
                'Get-LogSaati'             = ${function:Get-LogSaati}.ToString()
                # Install-YamaViaSMB terk edilmis kurulum klasorunu Test-DosyaKilitli ile anlar.
                # Enjekte edilmezse paralel is CommandNotFound ile duser (fail-closed dal yakalar
                # ama sebep gorunmez). Orijinalde de eksikti.
                'Test-DosyaKilitli'        = ${function:Test-DosyaKilitli}.ToString()
            }
            $ayarlarK = @{ SysvolPath = $sysvolPath; UzatmaAdimiDk = $uzatmaAdimiDk; EnFazlaUzatmaDk = $enFazlaUzatmaDk; IlerlemeAraligiSn = $ilerlemeAraligiSn; IlkIlerlemeSn = $ilkIlerlemeSn }

            # Alt sinir korumasi: 1'den kucuk deger verilirse dongu hic is baslatmadan donerdi
            if ($esZamanliKurulum -lt 1) { $esZamanliKurulum = 1 }
            $havuzK = [RunspaceFactory]::CreateRunspacePool(1, $esZamanliKurulum)
            $havuzK.Open()
            $kuyrukK = New-Object System.Collections.Queue
            foreach ($plan in $kurulacak) { $kuyrukK.Enqueue($plan) }
            $calisanK = New-Object System.Collections.ArrayList
            $sonYaziK = Get-Date
            # Ilk ilerleme satiri $ilkIlerlemeSn sonra, sonrakiler $ilerlemeAraligiSn araliklarla
            $ilkYaziK = $false
            try {
                while ($kuyrukK.Count -gt 0 -or $calisanK.Count -gt 0) {

                    # --- Bos yer varsa siradaki sunucunun kurulumunu baslat ---
                    while ($calisanK.Count -lt $esZamanliKurulum -and $kuyrukK.Count -gt 0) {
                        $plan = $kuyrukK.Dequeue()
                        $psK = [PowerShell]::Create()
                        $psK.RunspacePool = $havuzK
                        [void]$psK.AddScript($kurulumIsi, $true).AddArgument($plan.Sunucu).AddArgument($plan.Mimari).AddArgument($plan.Isler).AddArgument($fnler).AddArgument($ayarlarK)
                        [void]$calisanK.Add([PSCustomObject]@{ Plan = $plan; PS = $psK; Handle = $psK.BeginInvoke(); Baslangic = Get-Date; SonImza = ""; SonDegisim = Get-Date })
                        Write-Host "  [>] $($plan.Sunucu) basladi: $(($plan.Isler | ForEach-Object { $_.KB }) -join ', ')" -ForegroundColor Cyan
                    }

                    # --- Biten isleri topla: mesajlari tek seferde yaz ---
                    foreach ($isK in @($calisanK)) {
                        if ($isK.Handle.IsCompleted) {
                            $r = $null
                            $isHatasi = ""
                            try { $r = $isK.PS.EndInvoke($isK.Handle) | Select-Object -Last 1 }
                            catch { $isHatasi = ($_.Exception.Message -replace "[\r\n]+", " ") }
                            # Is icindeki hata akisi da okunur: sebep kaybolmasin
                            try {
                                # Hata akisi okunamazsa mevcut mesaj korunur (asagidaki bos catch)
                                if ($isK.PS.Streams.Error.Count -gt 0) {
                                    $isHatasi = ($isHatasi + " | " + (($isK.PS.Streams.Error | ForEach-Object { "$_" }) -join " ; ")).Trim(" |")
                                }
                            } catch { }
                            $isK.PS.Dispose()

                            # Ayrinti satirlari (kopyalama, DISM baslatma, ilerleme) LOGA yazilir.
                            # Ekrana yalniz sonuc satirlari ([OK] / [!]) cikar: is bitince gecmise ait
                            # adim satirlari ekranda "simdi oluyor" gibi gorunup takibi bozuyordu.
                            $ekranSatiriVar = $false
                            if ($r -and $r.PSObject.Properties['Mesajlar']) {
                                foreach ($m in @($r.Mesajlar)) {
                                    Add-Content -Path $logYolu -Value "$(Get-Date -Format 'HH:mm:ss') - $($m.M)"
                                    if ("$($m.M)".TrimStart() -match '^\[(OK|!)\]') {
                                        Write-Host "  $($m.M)" -ForegroundColor $m.R
                                        $ekranSatiriVar = $true
                                    }
                                }
                            }
                            if (-not $ekranSatiriVar) {
                                Write-Host "  [i] [$($isK.Plan.Sunucu)] Kurulum bitti (ayrinti: $logYolu)" -ForegroundColor Gray
                            }

                            # FAIL-CLOSED: sonuc nesnesi beklenen bicimde VE her yama icin bir kayit
                            # icermiyorsa kurulum yapilmamis sayilir. Aksi halde sunucu sessizce listeden duserdi.
                            $beklenenAdet = @($isK.Plan.Isler).Count
                            if ($r -and $r.PSObject.Properties['Sonuclar'] -and @($r.Sonuclar).Count -eq $beklenenAdet) {
                                $isK.Plan.Sonuclar = $r.Sonuclar
                                $isK.Plan.Sure = $r.Sure
                            } else {
                                $neden = if ($isHatasi) { $isHatasi } else { "is beklenen sonucu dondurmedi ($beklenenAdet yama bekleniyordu)" }
                                Write-Log "[!] [$($isK.Plan.Sunucu)] Kurulum isi tamamlanamadi: $neden" "Red"
                                $isK.Plan.Sonuclar = @()
                                $isK.Plan.BasarisizVar = $true
                            }

                            # Sonuc hemen islenir ve rapora yazilir (kesinti olursa veri kaybolmasin)
                            Uygula-KurulumSonucu -Plan $isK.Plan
                            [void](Export-Rapor -Sonuclar $sonuclar -Yol $raporYolu)
                            $calisanK.Remove($isK)
                        }
                    }

                    # --- 30 sn'de bir calisan sunucularin durumu: gecen sure ve dism.log boyutu ---
                    $araliK = if ($ilkYaziK) { $ilerlemeAraligiSn } else { $ilkIlerlemeSn }
                    if ($calisanK.Count -gt 0 -and ((Get-Date) - $sonYaziK).TotalSeconds -ge $araliK) {
                        $sonYaziK = Get-Date
                        $ilkYaziK = $true
                        # Calisan tum sunucular TEK satirda: ekran satir satir akmasin
                        $ilerlemeParcalari = @()
                        foreach ($isK in $calisanK) {
                            # Ilerleme: CBS.log + dism.log toplami. Mutlak boyut degil, BASLANGICTAN BERI ARTIS yazilir.
                            $kok = "\\$($isK.Plan.Sunucu)\C$\Windows"
                            $imzaK = Get-IlerlemeImzasi -CbsLog "$kok\Logs\CBS\CBS.log" -DismLog "$kok\Temp\DotNet_Kontrol_Patch\dism.log"
                            if ($imzaK -and $imzaK -ne $isK.SonImza) { $isK.SonImza = $imzaK; $isK.SonDegisim = Get-Date }
                            $saatK = Get-LogSaati $imzaK
                            # Son satir 5 dakikadir degismiyorsa "durgun" uyarisi verilir
                            $durumK = if (-not $imzaK) { "hazirlik" }
                                      elseif (((Get-Date) - $isK.SonDegisim).TotalMinutes -ge 5) { "DURGUN (son log $saatK)" }
                                      else { "ilerliyor (son log $saatK)" }
                            $ilerlemeParcalari += "$($isK.Plan.Sunucu) $(Format-Sure ((Get-Date) - $isK.Baslangic)) / $durumK"
                        }
                        Write-Host "    ... $($ilerlemeParcalari -join '  |  ')" -ForegroundColor DarkGray
                    }
                    Start-Sleep -Milliseconds 500
                }
            } finally {
                $havuzK.Close(); $havuzK.Dispose()
            }
        }
    }

    # ===== 3. ASAMA: SONUCLARI ISLE VE REBOOT (etkilesimli) =====
    foreach ($plan in $planlar) {
        $hedef = $plan.Hedef
        $srv = $plan.Sunucu
        $rebootGerekli = $plan.RebootGerekli
        $basarisizVar = $plan.BasarisizVar
        $atlandi = $plan.Atlandi
        # Reboot-only sunucuda operator hangi sunucuda oldugunu gorsun
        if ($plan.Isler.Count -eq 0 -and $rebootGerekli) {
            Write-Host ""
            Write-Host "=== $srv - yeniden baslatma ===" -ForegroundColor Cyan
        }

        # Not: kurulum sonuclari 2. asamada is biter bitmez islendi ve rapora yazildi.
        # Burada yalniz yeniden baslatma ve sunucu isaretlemesi kaldi.

        # --- Reboot: sunucu basina BIR kez sorulur (varsayilan H) ---
        if ($rebootGerekli) {
            if ($topluRebootOnayi) {
                # Toplu onay yeniden baslatma onayiydi: ayni soru sunucu basina tekrar sorulmaz
                $rb = "E"
            } else {
                if ($lokalMod) {
                    Write-Host "  [!] DIKKAT: bu sunucu yeniden baslatilacak, oturumunuz kapanacak." -ForegroundColor Red
                }
                $rb = "$(Read-Host "  [?] $srv yeniden baslatilsin mi? (60 sn uyarili, E/H, bos = H)")".Trim()
            }
            if ($rb -match '^[Ee]') {
                $rbSonuc = Restart-SunucuViaSMB -Hedef $srv -GecikmeSn 60
                if ($rbSonuc -eq "PLANLANDI") {
                    # Yeniden baslatma BIZIM komutumuzla planlandi: kurulu yamalarin durumu guncellenir
                    foreach ($sutun in @("NemesIIS_Durum","CVE105519_Durum")) {
                        if ($hedef.$sutun -like "KURULDU*") { $hedef.$sutun = "KURULDU (yeniden baslatma planlandi)" }
                    }
                    $hedef.Sistem_Reboot = "YOK"
                } elseif ($rbSonuc -ne "ZATEN_PLANLI") {
                    # Yeniden baslatma hic gonderilemedi: sunucu "islendi" sayilmaz, listede kalir
                    $basarisizVar = $true
                }
            } else {
                # Reboot reddedildi: sunucu "islendi" sayilmaz, ayni oturumda tekrar secilebilsin diye listede kalir
                Write-Log "[i] [$srv] Yeniden baslatma ertelendi; yamalar reboot sonrasi devreye girer, sunucu listede kaliyor." "Yellow"
                $atlandi = $true
            }
        }

        # --- Genel durumu yeniden hesapla, sunucuyu bu turda islendi olarak isaretle ---
        # Not: kurulum sonrasi durum en iyi halde "YENIDEN TARAYIN" olur; GUNCEL kararini yalniz yeni tarama verir.
        $hedef.Genel_Durum = Get-GenelDurum -NemesIIS $hedef.NemesIIS_Durum -Oob $hedef.CVE105519_Durum
        if ($plan.Sure.TotalSeconds -gt 0) {
            $sunucuSureleri += $plan.Sure.TotalSeconds
            Write-Log "[i] [$srv] Kurulum suresi: $(Format-Sure $plan.Sure)" "Cyan"
        }
        # Yalniz hatasiz tamamlanan sunucu "islendi" sayilir: basarisiz kurulum listede kalir ve tekrar denenebilir
        if ($srv -and -not $basarisizVar -and -not $atlandi) { $islenen[$srv] = $true }
        elseif ($basarisizVar) { Write-Log "[i] [$srv] Islem tamamlanamadi; sunucu listede kaliyor (tekrar denenebilir)." "Yellow" }
        [void](Export-Rapor -Sonuclar $sonuclar -Yol $raporYolu)
    }

    Write-Host ""
    # Tur ozeti: toplam ve sunucu basina ortalama sure (kac sunucuyu kac dakikada bitiririz)
    $turSure = (Get-Date) - $turBaslangic
    Write-Host "[i] Turun toplam suresi (duvar saati): $(Format-Sure $turSure)" -ForegroundColor Cyan
    if ($sunucuSureleri.Count -gt 0) {
        # Paralel calisildiginda sunucu sureleri ust uste biner; toplamlari duvar saatiyle tutmaz
        $ortSn = [math]::Round(($sunucuSureleri | Measure-Object -Average).Average)
        $enUzunSn = [math]::Round(($sunucuSureleri | Measure-Object -Maximum).Maximum)
        Write-Host "[i] Kurulum yapilan $($sunucuSureleri.Count) sunucuda, sunucu basina ortalama: $(Format-Sure ([TimeSpan]::FromSeconds($ortSn)))  |  en uzun: $(Format-Sure ([TimeSpan]::FromSeconds($enUzunSn)))" -ForegroundColor Cyan
    }
    Write-Host "[i] Kurulum islem gunlugu kaydedildi: $logYolu" -ForegroundColor Cyan
    Write-Host ""
}
