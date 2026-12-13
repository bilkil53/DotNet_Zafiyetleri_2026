# =====================================================================
# DotNet_1_Tarama.ps1  --  YALNIZ TARAMA VE RAPOR
# Windows/IIS sunucularinda iki zafiyeti tek taramada OLCER ve rapor yazar:
#   1) NemesIIS  (CVE-2026-142748) -> .NET Framework yamasi, System.Web.dll surumu
#   2) CVE-2026-105519             -> band disi Windows LCU, OS build + UBR
# BU SCRIPT HICBIR SEY KURMAZ VE HICBIR SUNUCUYU YENIDEN BASLATMAZ.
# Kurulum ve yeniden baslatma isi DotNet_2_Yamalama.ps1 dosyasindadir; o script bu
# scriptin yazdigi raporu okur.
# Iki calisma modu (acilista sorulur):
#   L = LOKAL : yalniz bu sunucu olculur. Liste, 445 ve gecici servis kullanilmaz.
#   U = UZAK  : alan denetleyicisi uzerinden sunucular.txt listesi 445/SMB ile taranir.
# Cikti: her sunucu icin TEK satir, 14 sutunlu CSV (UTF-8).
# Surum: 2026-12-12 (DotNet_Kontrol.ps1 5411d75 surumunden bolundu).
# =====================================================================

# --- Yarida kalan taramanin en fazla kac saat eski olabilecegi ---
# Tasinan satirlar O ANDA olculmus degildir; pencere bu yuzden DAR tutulur. 24 saat
# secilirse dun gece olculmus bir satir bugunun raporuna taze gibi girerdi.
$kismiEnFazlaSaat = 4

# --- Paylasilan kutuphane: ayarlar, KB tablolari, durum mantigi, tarama kodu ---
# Ayni klasorde olmak zorundadir; yoksa calisma guvenli sekilde durur.
$ortakYolu = Join-Path $PSScriptRoot "DotNet_4_Ortak.ps1"
if (-not (Test-Path $ortakYolu -PathType Leaf)) {
    Write-Host "[!] HATA: DotNet_4_Ortak.ps1 bulunamadi: $ortakYolu" -ForegroundColor Red
    Write-Host "    Dort dosya ayni klasorde olmalidir (DotNet_0_Ana_Menu, DotNet_1_Tarama, DotNet_2_Yamalama, DotNet_3_Iz_Arama + DotNet_4_Ortak)." -ForegroundColor DarkGray
    return
}
. $ortakYolu

# --- Yonetici kontrolu: bu script tek basina da calistirilabilir, ana menuye guvenilmez ---
if (-not (Test-Yonetici)) { return }

# --- Calisma modu: L = bu sunucuda (lokal), U = sunucu listesini uzaktan tara ---
Write-Host ""
Write-Host "[?] Calisma modu secimi:" -ForegroundColor Cyan
Write-Host "    L = LOKAL : yalniz BU sunucu kontrol edilir (liste ve 445 gerekmez)" -ForegroundColor Gray
Write-Host "    U = UZAK  : $anaKlasor klasorundeki sunucular.txt listesi 445/SMB ile taranir" -ForegroundColor Gray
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

# --- 1. Sunucu listesi: LOKAL modda liste yoktur, hedef bu makinedir ---
if ($lokalMod) {
    $sunucular = @($env:COMPUTERNAME)
} else {
    $sunucular = @(Get-SunucuListesi -Klasor $anaKlasor)
    # Bos liste: sebebi Get-SunucuListesi ekrana yazdi (dosya yok, okunamadi veya gecerli ad yok)
    if ($sunucular.Count -eq 0) { return }
}


# --- 2. Tarama: tek sunucuyu tarayan is (paralel calisir, ekrana yazmaz, sonuc nesnesi dondurur) ---

if ($lokalMod) {
    # --- LOKAL tarama: havuz, port kontrolu ve gecici servis yok; analiz bu makinede calisir ---
    Write-Host "[*] $env:COMPUTERNAME uzerinde kontrol basliyor..." -ForegroundColor Cyan
    $taramaBaslangic = Get-Date
    try {
        $res = Invoke-LokalAnaliz -AnalizKodu $uzakAnalizKodu
        # Sekil dogrulamasi (uzak moddaki kuralin aynisi): beklenen alanlari tasimayan sonuc
        # kullanilmaz, aksi halde durumu bos bir satir ozete girmeden sessizce kaybolur.
        if (-not ($res.PSObject.Properties['Genel_Durum'] -and $res.PSObject.Properties['NemesIIS_Durum'] -and
                  $res.PSObject.Properties['CVE105519_Durum'] -and "$($res.Genel_Durum)".Trim())) {
            throw "Analiz sonucu beklenen alanlari icermiyor (bozuk JSON)"
        }
        # Analiz kodu uzak modla ayni oldugu icin Erisim alanina "OK (445)" yazar;
        # lokal modda 445 kullanilmadigi icin bu alan duzeltilir (rapor ve ekran dogru olsun).
        # "Analiz hatasi: ..." metni EZILMEZ: ekranda teshis edilebilen tek bilgi odur.
        if ($res.PSObject.Properties['Erisim'] -and "$($res.Erisim)" -notlike "Analiz hatasi*") {
            $res.Erisim = "OK (lokal)"
        }
    } catch {
        # Yerel analiz calismadi: fail-closed, sonuc GUNCEL sayilmaz
        $res = [PSCustomObject]@{
            Sunucu=$env:COMPUTERNAME; Erisim=($_.Exception.Message -replace "[\r\n]+", " "); IIS_Kurulu=$false
            IsletimSistemi="-"; OS_Build="-"; Mimari="-"; DotNet4="-"; DotNet35="-"
            NemesIIS_KB="-"; NemesIIS_Durum="ERISILEMEDI"; CVE105519_KB="-"; CVE105519_Durum="ERISILEMEDI"
            Genel_Durum="ERISILEMEDI"; Sistem_Reboot="-"
        }
    }
    $taramaBitis = Get-Date
    # Baslangic/bitis/sure artik CSV'ye yazilmaz; asagida yalniz ekrana yazilir.
    $sonuclar = @($res)
    Write-Host ""

    # --- Rapor: tek satir CSV + ekranda ayrintili liste ---
    $raporYolu = Join-Path $sonucKlasor "DotNet_Kontrol_Raporu_$zamanDamgasi.csv"
    # Donus degeri ATILMAZ: rapor yazilamadiysa (CSV Excel'de acik, disk dolu) "kaydedildi"
    # denmemeli ve DotNet_2_Yamalama.ps1'e yonlendirilmemeli; o script olmayan raporu bulamaz.
    $raporYazildi = Export-Rapor -Sonuclar $sonuclar -Yol $raporYolu
    Write-SunucuDetay -Satir $sonuclar[0]
    Write-Ozet -Sonuclar $sonuclar
    # Zamanlama: lokal kontrol tek sunucuda ne kadar suruyor (kurulum suresi ayrica yazilir)
    Write-Host "[i] Kontrol baslangic: $($taramaBaslangic.ToString('dd.MM.yyyy HH:mm:ss'))" -ForegroundColor Cyan
    Write-Host "[i] Kontrol bitis    : $($taramaBitis.ToString('dd.MM.yyyy HH:mm:ss'))  (Sure: $(Format-Sure ($taramaBitis - $taramaBaslangic)))" -ForegroundColor Cyan
    if ($raporYazildi) { Write-Host "[i] Rapor kaydedildi: $raporYolu" -ForegroundColor Cyan }
    else { Write-Host "[!] RAPOR YAZILAMADI: $raporYolu" -ForegroundColor Red }
    Write-Host ""
} else {
    # --- Paralel tarama ayarlari ve havuz ---
    # En fazla $esZamanliTarama is ayni anda calisir; biri bitince siradaki sunucu baslar.
    $toplam = $sunucular.Count
    Write-Host "[*] Tarama basliyor: ayni anda en fazla $esZamanliTarama sunucu, sunucu basina en fazla $sunucuBasinaSureDk dk" -ForegroundColor Cyan
    # Havuz, es zamanli is sayisindan 20 fazla acilir: durdurulamayan (takili) isler runspace tuttugu
    # icin 20 pay birakilir. 20 takili sunucudan sonra yeni isler baslamayabilir, bu yuzden uyarilir.
    $havuz = [RunspaceFactory]::CreateRunspacePool(1, $esZamanliTarama + 20)
    $havuz.Open()
    $portFn = ${function:Test-Port445}.ToString()
    $smbFn = ${function:Invoke-ViaSMBService}.ToString()
    $hataFn = ${function:Get-ServisBaslatmaHatasi}.ToString()

    # Not: erisilemeyen sunucu icin standart sonuc nesnesi (New-HataSonucu) DotNet_4_Ortak.ps1'dedir.

    # --- YARIDA KALAN TARAMA: kaldigi yerden devam ---
    # Tarama sirasinda her 10 sunucuda "_kismi.csv" yazilir. Tarama yarida kesilirse
    # (Ctrl+C, konsol kapanmasi, oturum dusmesi) o dosya diskte kalir. Burada bulunur ve
    # olculmus sunucular TEKRAR TARANMAZ; boylece 300 sunucunun 150'si olculmusse
    # bastan taramak gerekmez.
    # FAIL-CLOSED: yalniz GERCEKTEN olculmus satirlar atlanir. Erisilemeyen sunucu
    # (ERISILEMEDI) ve analiz hatasi alan sunucu olculmus SAYILMAZ, yeniden denenir.
    # Buyuk/kucuk harf duyarsiz tablo: ToLower() kullanilmaz, tr-TR'de "I" harfi
    # noktasiz "i" olur ve sunucu adlari eslesmez.
    $olculmusler = New-Object System.Collections.Hashtable ([StringComparer]::OrdinalIgnoreCase)
    $kismiAdaylar = @(Get-CiktiDosyalari -Desen "DotNet_Kontrol_Raporu_*_kismi.csv" |
        Where-Object { $_.Name -match '^DotNet_Kontrol_Raporu_\d{8}_\d{4}_kismi\.csv$' } |
        Sort-Object Name -Descending)
    if ($kismiAdaylar.Count -gt 0) {
        $kismiDosya = $kismiAdaylar[0]
        $kismiZaman = $null
        try { $kismiZaman = [datetime]::ParseExact(($kismiDosya.BaseName -replace '^DotNet_Kontrol_Raporu_', '' -replace '_kismi$', ''), 'yyyyMMdd_HHmm', $null) } catch { }
        if ($null -eq $kismiZaman) {
            Write-Host "[i] Yarim kayit bulundu ama zamani okunamadi, yoksayildi: $($kismiDosya.Name)" -ForegroundColor DarkGray
        } elseif (((Get-Date) - $kismiZaman).TotalHours -lt -0.1) {
            # GELECEK TARIHLI DOSYA: yas negatif olur ve "cok eski" kontrolunu GECER;
            # ustelik dosya adi sirasinda hep basta gelir. Saat kaymasi ya da elle
            # olusturulmus bir dosya olabilir, ikisi de guvenilmez.
            Write-Host "[!] Yarim kayit tarihi GELECEKTE ($($kismiDosya.Name)), yoksayildi. Bastan taranacak." -ForegroundColor Yellow
            Write-Host "    Sunucu saatini kontrol edin veya bu dosyayi klasorden kaldirin." -ForegroundColor DarkGray
        } elseif (((Get-Date) - $kismiZaman).TotalHours -gt $kismiEnFazlaSaat) {
            Write-Host "[i] Yarim kayit $kismiEnFazlaSaat saatten eski ($($kismiDosya.Name)), yoksayildi. Bastan taranacak." -ForegroundColor DarkGray
        } else {
            $kismiSatirlar = @()
            try { $kismiSatirlar = @(Convert-RaporBasliklari (@(Import-Csv -LiteralPath $kismiDosya.FullName -ErrorAction Stop))) } catch {
                Write-Host "[i] Yarim kayit okunamadi ($($_.Exception.Message)), yoksayildi." -ForegroundColor DarkGray
            }
            # Sutun dogrulamasi: eksik sutunlu bir dosyadan atlama karari verilemez
            $kismiEksikSutun = @()
            if ($kismiSatirlar.Count -gt 0) {
                $kismiEksikSutun = @(@("Sunucu","Genel_Durum","NemesIIS_Durum","CVE105519_Durum") |
                    Where-Object { $_ -notin $kismiSatirlar[0].PSObject.Properties.Name })
            }
            if ($kismiSatirlar.Count -gt 0 -and $kismiEksikSutun.Count -gt 0) {
                Write-Host "[i] Yarim kayit beklenen sutunlari tasimiyor, yoksayildi: $($kismiDosya.Name)" -ForegroundColor DarkGray
            } elseif ($kismiSatirlar.Count -gt 0) {
                foreach ($ks in $kismiSatirlar) {
                    $ad = "$($ks.Sunucu)".Trim()
                    if (-not $ad) { continue }
                    $durum = "$($ks.Genel_Durum)".Trim()
                    $erisim = "$($ks.Erisim)".Trim()
                    # Olculmus SAYILMAYANLAR:
                    #  - bos durum (elle bozulmus satir)
                    #  - ERISILEMEDI (445 yanit vermedi, C$ yok, JSON gelmedi)
                    #  - analiz hedefte hata verdi
                    # DIKKAT: analiz hatasinin metni Genel_Durum'da DEGIL, Erisim sutununda
                    # durur ("Analiz hatasi: ..."); Genel_Durum o halde "KONTROL EDILEMEDI"
                    # olur. Onceki surum Genel_Durum'da "analiz hatasi" aradigi icin bu
                    # satirlar hic yakalanmiyor ve olculmus sayilip tasiniyordu.
                    if (-not $durum) { continue }
                    if ($durum -eq "ERISILEMEDI") { continue }
                    if ($erisim -like "Analiz hatasi*") { continue }
                    $olculmusler[$ad] = $ks
                }
                # Listedeki sunuculardan kacinin olcumu zaten var
                $hazirSayi = @($sunucular | Where-Object { $olculmusler.ContainsKey($_) }).Count
                if ($hazirSayi -gt 0) {
                    $yenidenSayi = $toplam - $hazirSayi
                    Write-Host ""
                    Write-Host "[i] Yarida kalmis tarama bulundu: $($kismiDosya.FullName) ($($kismiZaman.ToString('dd.MM.yyyy HH:mm')))" -ForegroundColor Cyan
                    Write-Host "    Olculmus sunucu: $hazirSayi  |  Taranacak sunucu: $yenidenSayi" -ForegroundColor Cyan
                    Write-Host "    Erisilemeyen ve analiz hatasi alan sunucular olculmus SAYILMAZ, yeniden denenir." -ForegroundColor DarkGray
                    $devamSecim = "$(Read-Host "D = kaldigi yerden devam | B = bastan tara (bos = bastan)")".Trim()
                    if ($devamSecim -notmatch '^[Dd]$') {
                        $olculmusler.Clear()
                        Write-Host "[*] Bastan taraniyor." -ForegroundColor Cyan
                    } else {
                        Write-Host "[*] Kaldigi yerden devam: $hazirSayi sunucu atlanacak." -ForegroundColor Cyan
                    }
                    Write-Host ""
                }
            }
        }
    }

    # --- Sira (henuz baslamayanlar), calisanlar ve sonuc dizisi ---
    # Devam modunda olculmus sunucu kuyruga ALINMAZ; sonucu dogrudan yerine yazilir.
    # Boylece nihai rapor yine TUM sunuculari icerir, yalniz tekrar taranmaz.
    $kuyruk = New-Object System.Collections.Queue
    $calisanlar = New-Object System.Collections.ArrayList
    $siraliSonuclar = New-Object object[] $toplam
    $sayac = 0
    $atlananSayi = 0
    for ($i = 0; $i -lt $toplam; $i++) {
        if ($olculmusler.ContainsKey($sunucular[$i])) {
            $tasinan = $olculmusler[$sunucular[$i]]
            # Tasinan satir ISARETLENIR: raporu okuyan kisi hangi satirin bu kosuda
            # olculdugunu, hangisinin onceki yarim kayittan geldigini gormelidir.
            try { $tasinan.Erisim = "Onceki turdan ($($kismiZaman.ToString('HH:mm')))" } catch { }
            $siraliSonuclar[$i] = $tasinan
            $atlananSayi++
        } else {
            $kuyruk.Enqueue($i)
        }
    }
    # Ilerleme sayaci atlananlari da sayar, yoksa "12/300" yaniltici olur
    $sayac = $atlananSayi
    if ($atlananSayi -gt 0) {
        Write-Host "[*] $atlananSayi sunucu onceki taramadan alindi, $($kuyruk.Count) sunucu taranacak." -ForegroundColor Cyan
    }
    $takilanVar = $false
    # Takilan sunucular: temizlik tarama bittikten sonra yapilir (bkz. asagidaki temizlik blogu)
    $takilanSunucular = New-Object System.Collections.ArrayList
    # Tarama sirasinda ara kayit icin kullanilan yol; bitiste de ayni dosyaya yazilir
    # Ara kayit AYRI bir ada yazilir ("_kismi"). NEDEN: tarama yarida kesilirse (Ctrl+C, konsol
    # kapanmasi) diskte nihai rapor adiyla YARIM bir dosya kalirdi. DotNet_2_Yamalama.ps1 yalniz
    # DotNet_Kontrol_Raporu_<zaman>.csv deseni arar; yarim dosya o desene UYMADIGI icin
    # kurulum eksik veriyle baslamaz. Nihai rapor yalniz tarama tamamlanirsa yazilir.
    $araRaporYolu = Join-Path $sonucKlasor "DotNet_Kontrol_Raporu_${zamanDamgasi}_kismi.csv"
    $taramaBaslangic = Get-Date

    try {
        while ($kuyruk.Count -gt 0 -or $calisanlar.Count -gt 0) {

            # --- Bos yer varsa siradaki sunuculari baslat ---
            while ($calisanlar.Count -lt $esZamanliTarama -and $kuyruk.Count -gt 0) {
                $no = $kuyruk.Dequeue()
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $havuz
                [void]$ps.AddScript($taramaIsi, $true).AddArgument($sunucular[$no]).AddArgument($uzakAnalizKodu).AddArgument($portFn).AddArgument($smbFn).AddArgument($hataFn).AddArgument($portZamanAsimiMs).AddArgument($uzakCiktiBeklemeSn)
                [void]$calisanlar.Add([PSCustomObject]@{ Sira = $no; Sunucu = $sunucular[$no]; PS = $ps; Handle = $ps.BeginInvoke(); Baslangic = Get-Date })
            }

            # --- Biten veya suresi dolan isleri topla ---
            foreach ($is in @($calisanlar)) {
                $res = $null; $bitti = $false
                if ($is.Handle.IsCompleted) {
                    try { $res = $is.PS.EndInvoke($is.Handle) | Select-Object -Last 1 } catch { }
                    # Is beklenmedik sekilde hata verdi: fail-closed, ERISILEMEDI say
                    if (-not $res) {
                        $res = New-HataSonucu $is.Sunucu "Tarama isi hata verdi"
                    } elseif (-not ($res.PSObject.Properties['Genel_Durum'] -and
                                    $res.PSObject.Properties['NemesIIS_Durum'] -and
                                    $res.PSObject.Properties['CVE105519_Durum'] -and
                                    "$($res.Genel_Durum)".Trim())) {
                        # Beklenen alanlari tasimayan sonuc (bozuk/baska surumun JSON'u) kullanilmaz:
                        # aksi halde durumu bos bir satir ne ozete ne aksiyon listesine girer, sessizce kaybolur.
                        $res = New-HataSonucu $is.Sunucu "Tarama sonucu beklenen alanlari icermiyor (bozuk JSON)"
                    }
                    $is.PS.Dispose()
                    $bitti = $true
                } elseif (((Get-Date) - $is.Baslangic).TotalMinutes -ge $sunucuBasinaSureDk) {
                    # Sunucu takildi: durdurmayi dene (beklemeden), yerine yeni sunucu baslasin
                    $res = New-HataSonucu $is.Sunucu "Tarama $sunucuBasinaSureDk dk icinde bitmedi (sunucu takildi)"
                    [void]$is.PS.BeginStop($null, $null)
                    # Is durduruldugu icin kendi temizligini yapamaz. Temizlik BURADA yapilmaz:
                    # takili bir sunucuya sc.exe/Remove-Item 30-45 sn blokladigi icin tum dongu dururdu.
                    # Sunucu adi biriktirilir, tarama bittikten sonra temizlenir.
                    [void]$takilanSunucular.Add($is.Sunucu)
                    # Havuz payi (20) doldugu anda uyar: sonraki sonuclar guvenilmez olur
                    if ($takilanSunucular.Count -eq 20) {
                        Write-Host "[!] 20 sunucu takildi; havuz payi doldu. Bundan sonraki sonuclar guvenilmez olabilir." -ForegroundColor Red
                    }
                    $takilanVar = $true
                    $bitti = $true
                }
                if ($bitti) {
                    $sayac++
                    # Sure bilgisi CSV'ye yazilmaz; bu sunucunun suresi asagidaki ekran satirinda gosterilir.
                    $sunucuSure = Format-Sure ((Get-Date) - $is.Baslangic)
                    $siraliSonuclar[$is.Sira] = $res
                    # Ekran rengi: zafiyet/erisim hatasi kirmizi, guncel yesil, kapsam disi gri
                    $renk = Get-DurumRengi "$($res.Genel_Durum)"
                    # Sebep metni yalniz ERISILEMEDI'de degil, olculemeyen satirlarda da gosterilir:
                    # aksi halde "KONTROL EDILEMEDI" goren kisi sebebi ogrenmek icin CSV acmak zorunda kalir.
                    $ek = if ($res.Genel_Durum -eq "ERISILEMEDI" -or "$($res.Genel_Durum)" -like "*KONTROL EDILEMEDI*") {
                        "($($res.Erisim))"
                    } else { "[NemesIIS: $($res.NemesIIS_Durum) | 105519: $($res.CVE105519_Durum)]" }
                    Write-Host "[$sayac/$toplam] $($is.Sunucu) -> $($res.Genel_Durum) $ek ($sunucuSure)" -ForegroundColor $renk
                    $calisanlar.Remove($is)
                    # Ara kayit: uzun taramalarda oturum koparsa o ana kadarki sonuclar kaybolmasin.
                    # Her 10 sunucuda bir yazilir; dosya tarama bitiminde zaten tekrar yazilir.
                    if ($sayac % 10 -eq 0) {
                        [void](Export-Rapor -Sonuclar @($siraliSonuclar | Where-Object { $_ }) -Yol $araRaporYolu -Sessiz)
                    }
                }
            }

            # --- Ilerleme cubugu: tamamlanan sayi ve su an calisan sunucular (ekrana satir eklemez) ---
            Write-Progress -Activity "DotNet_Kontrol taramasi" -Status "$sayac/$toplam tamamlandi - calisan: $(($calisanlar | ForEach-Object { $_.Sunucu }) -join ', ')" -PercentComplete ([int](100 * $sayac / [math]::Max($toplam, 1)))
            Start-Sleep -Milliseconds 300
        }
    } finally {
        # Ilerleme cubugunu kaldir
        Write-Progress -Activity "DotNet_Kontrol taramasi" -Completed
        if ($takilanSunucular.Count -ge 20) {
            Write-Host "[!] $($takilanSunucular.Count) sunucu takildi; havuzda bos runspace kalmamis olabilir. Bu turdaki bazi sonuclar guvenilmez, taramayi tekrarlayin." -ForegroundColor Red
        }
        # Ctrl+C ile kesilse bile havuzu kapat; takili is varsa kapanisi bekleme
        if ($takilanVar -or $calisanlar.Count -gt 0) { [void]$havuz.BeginClose($null, $null) } else { $havuz.Close(); $havuz.Dispose() }
    }
    $taramaBitis = Get-Date
    $sonuclar = @($siraliSonuclar | Where-Object { $_ })
    Write-Host ""

    # --- Takilan sunuculardaki artiklari temizle (gecici servis + uzak check scripti) ---
    # Tarama bittikten sonra yapilir: her biri 30-45 sn surebilir, tarama dongusunu bloklamamali.
    if ($takilanSunucular.Count -gt 0) {
        Write-Host "[*] Takilan $($takilanSunucular.Count) sunucuda artik temizligi yapiliyor (uzun surebilir)..." -ForegroundColor Yellow
        foreach ($takilan in $takilanSunucular) {
            sc.exe "\\$takilan" delete "DotNet_TempSvc" 2>$null | Out-Null
            Remove-Item "\\$takilan\C$\Windows\Temp\DotNet_Kontrol_Check.ps1" -Force -ErrorAction SilentlyContinue
        }
        Write-Host "[i] Temizlik bitti. Not: is durdurulamadiysa hedefte DotNet_TempSvc yeniden olusmus olabilir, kontrol edin." -ForegroundColor DarkGray
    }

    # --- 3. Raporlama: CSV (14 sutun, sabit sira) + ekran tablosu ---
    $raporYolu = Join-Path $sonucKlasor "DotNet_Kontrol_Raporu_$zamanDamgasi.csv"
    $raporYazildi = Export-Rapor -Sonuclar $sonuclar -Yol $raporYolu
    $sonuclar | Format-Table Sunucu, IsletimSistemi, OS_Build, NemesIIS_Durum, CVE105519_Durum, Genel_Durum -AutoSize

    # --- Ozet sayilari: hangi zafiyet kac sunucuda (lokal mod ile ayni fonksiyon) ---
    Write-Ozet -Sonuclar $sonuclar

    # --- Genel tarama baslangic, bitis ve toplam sure ---
    $toplamSure = $taramaBitis - $taramaBaslangic
    Write-Host "[i] Tarama baslangic: $($taramaBaslangic.ToString('dd.MM.yyyy HH:mm:ss'))" -ForegroundColor Cyan
    Write-Host "[i] Tarama bitis    : $($taramaBitis.ToString('dd.MM.yyyy HH:mm:ss'))  (Sure: $(Format-Sure $toplamSure))" -ForegroundColor Cyan
    # Sunucu basina ortalama: sonraki taramalarin ne kadar surecegini kestirmek icin
    if ($sonuclar.Count -gt 0) {
        Write-Host "[i] Sunucu basina ortalama: $([math]::Round($toplamSure.TotalSeconds / $sonuclar.Count, 1)) sn (ayni anda $esZamanliTarama sunucu ile)" -ForegroundColor Cyan
    }
    if ($raporYazildi) {
        Write-Host "[i] Tarama raporu kaydedildi: $raporYolu" -ForegroundColor Cyan
        # Tarama tamamlandi: yarim kayitlar artik yanlis yonlendirmesin diye silinir.
        # YALNIZ bu kosunun dosyasi degil, klasorde kalmis TUM _kismi dosyalari silinir;
        # aksi halde eski bir yarim kayit sonraki kosuda "devam" diye onerilirdi.
        Get-CiktiDosyalari -Desen "DotNet_Kontrol_Raporu_*_kismi.csv" |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }
    } else {
        Write-Host "[!] RAPOR YAZILAMADI: $raporYolu" -ForegroundColor Red
        Write-Host "    Dosya Excel'de acik veya salt okunur olabilir. DotNet_2_Yamalama.ps1 bu raporu bulamaz." -ForegroundColor DarkGray
        if (Test-Path $araRaporYolu) { Write-Host "    Yarim kayit burada: $araRaporYolu" -ForegroundColor DarkGray }
    }
    # --- Kac satir onceki yarim kayittan tasindi: raporu okuyan bunu bilmeli ---
    if ($atlananSayi -gt 0) {
        Write-Host "[i] $atlananSayi satir onceki yarim kayittan alindi (bu kosuda olculmedi)." -ForegroundColor Yellow
        Write-Host "    Raporda bu satirlarin Erisim sutununda 'Onceki turdan' yazar." -ForegroundColor DarkGray
    }

    # --- Listeden eksik sunucu var mi: bu bilgiyi YALNIZ bu script bilir (2_Yamalama liste okumaz) ---
    # Orijinalde bu uyari rapordan-devam dalindaydi; o dal kaldirildigi icin buraya tasindi.
    if ($sonuclar.Count -lt $sunucular.Count) {
        Write-Host "[!] DIKKAT: Listede $($sunucular.Count) sunucu var, raporda $($sonuclar.Count) satir." -ForegroundColor Yellow
        Write-Host "    $($sunucular.Count - $sonuclar.Count) sunucu hic olculemedi; bunlar GUNCEL SAYILMAZ." -ForegroundColor Yellow
    }
    Write-Host ""
}

# --- Bitis: kurulum AYRI scripttedir; rapor oradan okunur ---
Write-Host "[i] Tarama bitti. Bu script kurulum YAPMAZ." -ForegroundColor Cyan
# Mod ve rapor yolu burada TEKRAR yazilir: DotNet_2_Yamalama.ps1 modu kendisi sorar ve yalniz o modun
# klasorune bakar. Farkli mod secilirse baska bir raporla kurulum yapilabilir.
$modAdi = if ($lokalMod) { "LOKAL" } else { "UZAK" }
Write-Host "[i] Mod: $modAdi  |  Rapor klasoru: $sonucKlasor" -ForegroundColor Cyan
Write-Host "    DotNet_2_Yamalama.ps1 calistirirken AYNI modu secin, yoksa baska bir rapor okunur." -ForegroundColor DarkGray

# FAIL-CLOSED: "aksiyon yok" cumlesi yalniz HER satir GUNCEL veya KAPSAM DISI ise yazilir.
# Daha onceki hali yalniz ZAFIYET/REBOOT arardi; ERISILEMEDI veya BILINMIYOR satirlari
# else dalina duser ve ekranin son satiri yesil "aksiyon yok" derdi. Olculemeyen sunucu
# temiz gorunemez.
$aksiyonGerekenler = @($sonuclar | Where-Object {
    "$($_.Genel_Durum)" -like "*ZAFIYET*" -or "$($_.Genel_Durum)" -like "*REBOOT BEKLIYOR*" })
$olculemeyenler = @($sonuclar | Where-Object {
    $d = "$($_.Genel_Durum)".Trim()
    $d -ne "GUNCEL" -and $d -notlike "KAPSAM DISI*" -and
    $d -notlike "*ZAFIYET*" -and $d -notlike "*REBOOT BEKLIYOR*" })
if ($aksiyonGerekenler.Count -gt 0) {
    Write-Host "[!] Aksiyon gereken $($aksiyonGerekenler.Count) sunucu var. Kurulum icin: DotNet_2_Yamalama.ps1" -ForegroundColor Yellow
    Write-Host "    Rapor 24 saatten eski olursa DotNet_2_Yamalama.ps1 onu reddeder ve yeni tarama ister." -ForegroundColor DarkGray
}
if ($olculemeyenler.Count -gt 0) {
    Write-Host "[!] $($olculemeyenler.Count) sunucuda olcum YAPILAMADI (erisim yok veya karar verilemedi)." -ForegroundColor Yellow
    Write-Host "    Bunlar GUNCEL SAYILMAZ; sebebi rapordaki Genel Durum ve Erisim sutunlarinda yazili." -ForegroundColor Yellow
}
if ($aksiyonGerekenler.Count -eq 0 -and $olculemeyenler.Count -eq 0) {
    Write-Host "[i] Tum sunucular olculdu, aksiyon gereken sunucu yok." -ForegroundColor Green
}
Write-Host ""
