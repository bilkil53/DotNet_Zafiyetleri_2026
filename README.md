# DotNet_Zafiyetleri_2026

[![İndirme](https://img.shields.io/github/downloads/bilkil53/DotNet_Zafiyetleri_2026/total?label=indirme&color=2ea44f)](https://github.com/bilkil53/DotNet_Zafiyetleri_2026/releases/latest)
[![Sürüm](https://img.shields.io/github/v/release/bilkil53/DotNet_Zafiyetleri_2026?label=s%C3%BCr%C3%BCm)](https://github.com/bilkil53/DotNet_Zafiyetleri_2026/releases/latest)
[![Lisans](https://img.shields.io/badge/lisans-MIT-blue)](LICENSE)

Aralık 2026'da yayınlanan iki IIS güvenlik açığı için PowerShell araç takımı. İki ayrı soruyu yanıtlar: **"yamalı mıyım"** ve **"denendim mi"**.

| Soru | Hangi dosyalar |
|---|---|
| Sunucularım yamalı mı? | [`DotNet_1_Tarama.ps1`](DotNet_1_Tarama.ps1) (ölçer) + [`DotNet_2_Yamalama.ps1`](DotNet_2_Yamalama.ps1) (kurar) |
| Bu sunucuda istismar denemesi izi var mı? | [`DotNet_3_Iz_Arama.ps1`](DotNet_3_Iz_Arama.ps1) (salt okunur) |

İkisi birbirinden bağımsızdır: yama durumu temiz çıkan bir sunucuda da iz araması yapılabilir, tersi de geçerlidir.

> ### ⚠️ Önce test ortamında deneyin
>
> Bu araç **canlı sunuculara uzaktan güncelleme kurar ve sunucuyu yeniden başlatabilir**. Üretime uygulamadan önce bir test ortamında (ya da üretim dışı birkaç sunucuda) baştan sona çalıştırın:
>
> 1. `DotNet_1_Tarama.ps1` ile ölçün — bu adım hiçbir şey kurmaz, salt okunurdur.
> 2. Test sunucusunda `DotNet_2_Yamalama.ps1` ile kurulumu ve yeniden başlatmayı deneyin; süresini ve kesinti etkisini görün.
> 3. Ancak sonuçtan emin olduktan sonra üretime geçin ve kurulumu bakım penceresinde yapın.
>
> `DotNet_3_Iz_Arama.ps1` salt okunur çalışır; hiçbir şey kurmaz veya değiştirmez, bu yüzden üretimde doğrudan çalıştırılabilir.

> ### 🔎 İz arama sonuçları yüzeysel bir ön sorgulamadır
>
> `DotNet_3_Iz_Arama.ps1` **ayrıntılı bir adli inceleme değildir.** Sınırlı sayıda kaynağa, sınırlı bir zaman penceresinde, anlık olarak bakar. Sonucu bir **ön eleme** olarak okuyun:
>
> - **Bulgu çıkmaması temiz olduğunuz anlamına gelmez.** Loglar dönmüş, kapatılmış ya da silinmiş olabilir; süreç kontrolü anlık görüntüdür, kısa ömürlü bir kabuk görülmez.
> - **Bulgu çıkması istismar edildiğiniz anlamına gelmez.** Kalıplar CVE'ye özgü imza değildir; tarayıcılar ve hatalı istemciler de üretir.
> - **Asıl sonuç için ayrıntılı kontroller gerekir:** EDR/Defender uyarıları, Sysmon (Event ID 1) ve Security 4688 süreç kayıtları, tam IIS ve HTTPERR log analizi, web kökü bütünlük karşılaştırması, ağ tarafı kayıtlar. Şüphe varsa adli inceleme uzmanına başvurun.

## Dört script ve bir kütüphane

Tek büyük dosya yerine, her işlem ayrı bir dosyadadır: hangi dosyanın ne yaptığı adından bellidir ve ölçüm yapan kod ile kuran kod aynı dosyada durmaz.

| Dosya | Ne yapar | Ne **yapmaz** |
|---|---|---|
| [`DotNet_0_Ana_Menu.ps1`](DotNet_0_Ana_Menu.ps1) | Yalnız seçim yapar: 1 / 2 / 3 arasından birini **aynı konsolda** çalıştırır. Başlamadan önce dosyaların tamamının klasörde olup olmadığına bakar, eksik olanı adıyla söyler | Kendisi tarama, kurulum veya arama yapmaz; hiçbir sunucuya bağlanmaz |
| [`DotNet_1_Tarama.ps1`](DotNet_1_Tarama.ps1) | Ölçer: iki zafiyeti tek taramada kontrol eder ve sunucu başına tek satır, 14 sütunlu CSV rapor yazar | Hiçbir yama kurmaz, hiçbir sunucuyu yeniden başlatmaz. Bitişte "bu script kurulum YAPMAZ" yazar ve aksiyon gereken sunucu varsa DotNet_2_Yamalama.ps1'e yönlendirir |
| [`DotNet_2_Yamalama.ps1`](DotNet_2_Yamalama.ps1) | Raporu okur, eksik yamaları 445/SMB üzerinden DISM ile kurar, yeniden başlatmayı yönetir ve sonucu **aynı rapora** yazar | Sunucu listesi (`sunucular.txt`) okumaz; hangi sunucuda ne eksik bilgisi yalnız rapordan gelir. 24 saatten eski raporu kabul etmez. Kurulum tek başına `GUNCEL` yazmaz |
| [`DotNet_3_Iz_Arama.ps1`](DotNet_3_Iz_Arama.ps1) | Tek sunucuda istismar denemesi izi arar ve bulguları CSV'ye yazar | Yama kurmaz, hiçbir dosya/servis/ayar/kayıt değiştirmez, ağa istek atmaz, istismar kodu içermez |
| [`DotNet_4_Ortak.ps1`](DotNet_4_Ortak.ps1) | Paylaşılan kütüphane: ayarlar, KB tabloları, rapor sütun tanımları, durum mantığı ve tarama kodu burada **tek kopya** halinde durur. Diğer scriptler bu dosyayı dot-source ile dahil eder | Doğrudan çalıştırılmaz — çift tıklanırsa uyarı verip çıkar. İçinde soru soran veya işlem başlatan kod yoktur |

- **Hepsi aynı klasörde bulunmalıdır.** `DotNet_0_Ana_Menu.ps1` bunu başta doğrular ve eksik dosyayı adıyla bildirir; `DotNet_1_Tarama.ps1` ile `DotNet_2_Yamalama.ps1` de `DotNet_4_Ortak.ps1` yoksa çalışmayı güvenli şekilde durdurur.
- **Her script yönetici kontrolünü kendisi yapar.** Bu yüzden menüden geçmeden tek tek de çalıştırılabilirler; menüye güvenilmez.
- `DotNet_3_Iz_Arama.ps1` kütüphaneyi kullanmaz, kendi ayarlarıyla tek başına çalışır (yönetici kontrolü onun içinde de vardır).
- Bu dört script, daha önce tek dosya olan `DotNet_Kontrol.ps1`'in bölünmüş hâlidir. Tek dosyalı sürüm depodan kaldırıldı; iki kopya kalırsa KB tablosu veya durum metni birinde güncellenip diğerinde eski kalabilirdi. Tek dosyalı sürüm artık depoda bulunmuyor.

---

## Hızlı başlangıç

Depoyu indirip klasoru oldugu gibi kullanabilirsiniz; **calisma klasoru scriptlerin bulundugu klasordur**, ayar degistirmek gerekmez. Ornek: `C:\scripts\DotNet_Zafiyetleri_2026-main`

```powershell
# Asagidaki ornekte indirilen klasor $K degiskeninde tutulur
$K = "C:\scripts\DotNet_Zafiyetleri_2026-main"

# 1) Indirilen dosyalarin "internetten geldi" isaretini kaldir
#    Yoksa acik bir PowerShell'de "is not digitally signed" hatasi alinir
Get-ChildItem "$K\*.ps1" | Unblock-File

# 2) Sozdizimi kontrolu - bes satirin hepsi "0 hata" demeli
Get-ChildItem "$K\*.ps1" | ForEach-Object {
    $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$e)
    "$($_.Name): $($e.Count) hata"
}

# 3) Taranacak sunucular - dosya adi TAM OLARAK sunucular.txt olmali
#    Ornek dosya depoda var: sunucular.ornek.txt
Copy-Item "$K\sunucular.ornek.txt" "$K\sunucular.txt"
notepad "$K\sunucular.txt"

# 4) Yonetici PowerShell'de menuyu acin
powershell -ExecutionPolicy Bypass -File "$K\DotNet_0_Ana_Menu.ps1"
```

Menüden **1 (Tarama)** seçin, rapor oluşsun; sonra **2 (Kurulum/yamalama)** seçin. Bu sıra zorunludur: kurulum script'i hangi sunucuda hangi yamanın eksik olduğunu **yalnız raporu okuyarak** bilir.

Yama paketlerini (`.msu`) önceden indirip bir klasöre koymanız gerekir — hangi paketlerin gerektiği [aşağıda](#hangi-paketler-indirilecek) yazılı. Kurulum script'i paket klasörünü ilk gerektiğinde sorar ve kaydeder.

İz araması bağımsızdır, sırası yoktur: tek bir sunucuda çalıştırılır ve hiçbir şeyi değiştirmez.

---

## Hangi iki zafiyet

| Zafiyet | Ne olduğu | Yama | Tespit ölçütü |
|---|---|---|---|
| **CVE-2026-142748** ("NemesIIS") | ASP.NET / .NET Framework uzaktan kod çalıştırma | 8 Aralık 2026 .NET Framework güncellemesi | `System.Web.dll` dosya sürümü — **64-bit ve 32-bit kopyaların en düşüğü** (GAC kopyası ayrıca kontrol edilir), ayrıca çalışan `w3wp.exe` işçilerinin yüklediği sürüm |
| **CVE-2026-105519** | IIS path equivalence, erişim kısıtı atlatma (CVSS 8.1, aktif istismar, CISA KEV) | 10 Aralık 2026 band dışı (OOB) Windows güncellemesi | OS build + UBR revizyonu |

Her sunucu için **tek satır** rapor üretilir; iki zafiyetin durumu ayrı sütunlarda görünür.

> **Kapsam: yalnız sunucular.** İstemci işletim sistemleri (Windows 10 / 11) `ProductType` ile ayrılır ve üzerlerinde **zafiyet ölçümü yapılmaz**: .NET sürümü okunmaz, KB kontrolü çalışmaz, kurulum menüsüne girmezler. Raporda yalnız `KAPSAM DISI (istemci)` satırı, işletim sistemi adı ve build bilgisi görünür; böylece listeye yanlışlıkla eklenmiş bir istemci fark edilir. Script içinde istemciye özel KB numarası da yer almaz.

---

## Ekran görüntüleri

### Tarama ve özet
Her sunucu için tek satır sonuç, ardından yalnız dolu olan durumların listelendiği özet. Renkler duruma göre: zafiyet ve erişim hatası kırmızı, bekleyen iş sarı, kapsam dışı gri, güncel yeşil.

![Tarama ve özet](ekran/01-tarama.png)

### Eksik paket uyarısı ve kurulum menüsü
Paket klasöründe bulunmayan yamalar kurulum öncesi bildirilir. Menüde her sunucuda ne yapılacağı yazar.

![Eksik paket ve menü](ekran/02-menu.png)

### Paralel kurulum
Aynı anda üç sunucuda kurulum. İlerleme satırı, logun son yazılma saatini göstererek işin gerçekten devam ettiğini belli eder.

![Paralel kurulum](ekran/03-kurulum.png)

### Lokal mod
Sunucunun kendi üzerinde çalıştırıldığında tek sunucunun ayrıntılı durumu.

![Lokal mod](ekran/04-lokal.png)

> Ekran görüntüleri bölünme öncesi tek dosyalı sürümden alınmıştır; ekrandaki satırlar ve akış aynıdır, yalnız dosya adı değişmiştir.

---

## Gereksinimler

- **PowerShell 5.1** (Windows'un kendi sürümü yeterli, ek modül yok)
- **Yönetici hakkı** — her script yönetici değilse çalışmayı reddeder
- **Beş dosya aynı klasörde** (`DotNet_0_Ana_Menu.ps1`, `DotNet_1_Tarama.ps1`, `DotNet_2_Yamalama.ps1`, `DotNet_3_Iz_Arama.ps1`, `DotNet_4_Ortak.ps1`)
- **Yalnızca SMB / TCP 445.** WinRM, RPC, WMI uzaktan erişimi gerekmez
  - Hedefte `C$` yönetimsel paylaşımına yazma yetkisi
  - Hedefte servis oluşturma yetkisi (`sc.exe \\sunucu create`)
- `.msu` yama paketlerinin bulunduğu ortak bir klasör (SYSVOL, dosya sunucusu vb.) — yalnız `DotNet_2_Yamalama.ps1` için gerekir, tarama paket istemez

### Ağ akışı (hangi trafik nereye gidiyor)

Scriptler **alan denetleyicisinin (DC) üzerinde** çalışır; ayrı bir yönetim makinesi yoktur. `.msu` paketleri DC içindeki `update` klasöründe durur.

```mermaid
flowchart LR
    subgraph DCB["Alan denetleyicisi (DC)"]
        direction TB
        PS["DotNet_1_Tarama.ps1 / DotNet_2_Yamalama.ps1<br/>yonetici PowerShell"]
        UP["update klasoru<br/>(SYSVOL icinde)<br/>*.msu"]
    end
    subgraph SRVB["Hedef sunucu (ORNEK-WEB01, ORNEK-APP01, ...)"]
        direction TB
        TMP["C:\Windows\Temp\DotNet_Kontrol_*<br/>analiz.ps1 / yama.msu / sonuc.json"]
        DISM["DISM + CBS<br/>TrustedInstaller"]
    end
    UP -->|"1. yerel disk okuma"| PS
    PS -->|"2. TCP 445 SMB: ps1 ve yama.msu yazilir"| TMP
    PS -->|"3. TCP 445: sc.exe ile gecici servis acilir"| DISM
    TMP --> DISM
    DISM -->|"4. sunucunun kendi icinde: expand + DISM, ag yok"| TMP
    TMP -->|"5. TCP 445: sonuc.json ve kurulum.log okunur"| PS
```

1. adım yalnız `DotNet_2_Yamalama.ps1` için geçerlidir; `DotNet_1_Tarama.ps1` paket okumaz.

Paket klasörü bizim kurulumumuzda DC'nin içindedir, bu yüzden 1. adım yerel disk okumasıdır. Ayar olarak başka bir paylaşım verilirse (`\\dosyasunucu\paketler` gibi) o adım **DC → dosya sunucusu** yönünde bir SMB okumasına dönüşür; sonraki adımlar aynı kalır.

**Dikkat:** paketi sunucular ortak alana gelip çekmiyor; **kopyalamayı DC başlatıyor** (`Copy-Item` ile `\\sunucu\C$\Windows\Temp` altına yazılıyor). Sunucuların paylaşıma erişmesi gerekmez, SYSVOL okuma izni aramaya da gerek yoktur. Paylaşım DC'nin içinde olduğu için sonuç değişmez: baytlar yine bir kez DC → sunucu yönünde akar.

| Yön | Protokol / port | Ne taşır |
|---|---|---|
| DC → sunucu | TCP 445 (SMB) | `analiz.ps1`, `yama.msu`, geçici servis komutları |
| DC → sunucu | TCP 445 (SVCCTL, named pipe) | `sc.exe create/start/delete` — geçici servis |
| DC → sunucu (aynı oturumun dönüş trafiği) | TCP 445 | `sonuc.json`, `kurulum.log`, `exitcode.txt` okuması — bağlantıyı **her zaman DC kurar**, sunucudan DC'ye kural açmak gerekmez |
| sunucu içi | — | `expand` + `DISM` + CBS; ağ kullanılmaz |
| DC → DNS | TCP/UDP 53 | Sunucu adlarının çözümlenmesi (liste IP ile verilirse gerekmez) |
| internet | — | **Gerekmez.** Paketler elle indirilip `update` klasörüne konur |

DC'nin internete çıkması gerekmez: paketler internete çıkan bir makineden indirilip DC'deki `update` klasörüne kopyalanır (aşağıda hangi paketlerin gerektiği yazılı).

### 445 üzerinden nasıl çalışıyor

1. Hedefin `C:\Windows\Temp` klasörüne küçük bir PowerShell dosyası yazılır (SMB).
2. `sc.exe \\sunucu create` ile geçici bir servis oluşturulur ve başlatılır.
3. **Kod hedefin kendi üzerinde**, LocalSystem yetkisiyle çalışır; sonucu JSON olarak yazar.
4. JSON SMB üzerinden okunur, geçici servis ve dosyalar silinir.

Servis gerçek bir servis olmadığı için `sc start` 1053 (zaman aşımı) döndürür; bu **beklenen** durumdur, komut yine çalışır.

Her şeyden önce 445 portu kısa bir sürede (`$portZamanAsimiMs`, varsayılan 5 sn) denenir. Yanıt gelmezse sunucu atlanır ve rapora **nedeni** yazılır: `DNS cozulemedi` (ad çözülemedi), `baglanti reddedildi` (sunucu açık ama 445 kapalı), `hedefe yol yok` ya da `zaman asimi` (kapalı ya da güvenlik duvarı). Çok sayıda sunucu birden `zaman asimi` yazıyorsa ilk bakılacak yer, taramanın yapıldığı makine ile hedefler arasındaki güvenlik duvarıdır. Çoğu `DNS cozulemedi` yazıyorsa sorun sunucu listesindeki adlardadır.

---

## Kurulum ve kullanım

### Dosyaların yerleşimi

Bes dosya AYNI klasorde durmalidir. Calisma klasoru **o klasordur**. Depo indirildiginde dosyalar bir alt klasora acildigi icin (`...\DotNet_Zafiyetleri_2026-main`) sabit bir yol yazmak yerine bu yol otomatik bulunur.

Betikler ve ayar dosyalari **kokte**, uretilen her sey **`sonuc\` alt klasorunde** durur. Boylece klasor onlarca rapor ve log arasinda kaybolmaz:

```
C:\scripts\DotNet_Zafiyetleri_2026-main\
    DotNet_0_Ana_Menu.ps1
    DotNet_1_Tarama.ps1
    DotNet_2_Yamalama.ps1
    DotNet_3_Iz_Arama.ps1
    DotNet_4_Ortak.ps1
    sunucular.txt                          <- siz olusturacaksiniz (ornek: sunucular.ornek.txt)
    paket_yolu.txt                         <- paket klasoru bir kez sorulup buraya kaydedilir
    sonuc\                                 <- ilk calistirmada kendisi olusur
        DotNet_Kontrol_Raporu_*.csv        <- 1_Tarama yazar
        DotNet_Kontrol_Raporu_*_kismi.csv  <- yarida kalan taramanin ara kaydi
        DotNet_Kontrol_Kurulum_Log_*.txt   <- 2_Yamalama yazar
        DotNet_Iz_Arama_*.csv              <- 3_Iz_Arama yazar
```

**`sonuc` klasoru acilamazsa ne olur?** Yetki yoksa, salt okunur bir paylasimda calisiyorsaniz ya da ayni adda bir dosya varsa islem **durmaz**: sebep ekrana yazilir ve ciktilar eskisi gibi kok klasore yazilir. Klasorun gercekten olustugu her seferinde olculur; `-Force` bazi hatalari sessizce yuttugu icin "olustu" varsayilmaz.

**Eski raporlariniz kaybolmaz.** Bu degisiklikten once uretilmis dosyalar kok klasorde kaldi. Rapor arayan her yer (yamalama tarafi, yarida kalan taramadan devam) **once `sonuc`, sonra kok klasore** bakar; iki yerdeki dosyalar birlikte degerlendirilir ve en yenisi secilir.

Sabit bir calisma klasoru istiyorsaniz `DotNet_4_Ortak.ps1` icindeki `$anaKlasor` satirina tam yol yazabilirsiniz; `sonuc` klasoru her zaman onun altinda acilir.

### Sıra: önce 1, sonra 2

```powershell
# Menu uzerinden (hangi dosyalarin eksik oldugunu da soyler)
powershell -ExecutionPolicy Bypass -File C:\scripts\DotNet_Zafiyetleri_2026-main\DotNet_0_Ana_Menu.ps1

# ya da dogrudan: once olcum, sonra kurulum
powershell -ExecutionPolicy Bypass -File C:\scripts\DotNet_Zafiyetleri_2026-main\DotNet_1_Tarama.ps1
powershell -ExecutionPolicy Bypass -File C:\scripts\DotNet_Zafiyetleri_2026-main\DotNet_2_Yamalama.ps1

# istismar denemesi izi arama (bagimsiz, tek sunucuda, salt okunur)
powershell -ExecutionPolicy Bypass -File C:\scripts\DotNet_Zafiyetleri_2026-main\DotNet_3_Iz_Arama.ps1
```

`DotNet_1_Tarama.ps1` çalışma klasörüne `DotNet_Kontrol_Raporu_yyyyMMdd_HHmm.csv` yazar. `DotNet_2_Yamalama.ps1` o klasördeki **en yeni** raporu kendisi bulur; sunucu listesine bakmaz, "hangi sunucuda ne eksik" bilgisini yalnız rapordan okur. Rapor yoksa hata verip durur ve önce `DotNet_1_Tarama.ps1`'i çalıştırmanızı ister.

### Yarıda kalan tarama kaldığı yerden devam eder

Uzun taramalar (yüzlerce sunucu) yarıda kesilebilir: Ctrl+C, konsolun kapanması, oturumun düşmesi. Tarama sırasında her 10 sunucuda ara kayıt yazılır ve bu kayıt `DotNet_Kontrol_Raporu_<zaman>_kismi.csv` adını alır.

Yeniden tarama başlatıldığında bu yarım kayıt bulunursa seçenek sunulur:

```
[i] Yarida kalmis tarama bulundu: DotNet_Kontrol_Raporu_20261212_0930_kismi.csv (12.12.2026 09:30)
    Olculmus sunucu: 150  |  Taranacak sunucu: 150
    D = kaldigi yerden devam | B = bastan tara (bos = bastan)
```

`D` seçilirse ölçülmüş 150 sunucu tekrar taranmaz, kalan 150 taranır ve **nihai rapor yine tüm sunucuları içerir**. Kurallar:

- **Ölçülmüş sayılmayanlar yeniden denenir:** erişim kurulamayan (`ERISILEMEDI`) ve analiz hedefte hata vermiş satırlar ölçüm sayılmaz; o sunucular yeniden taranır — kapalı olan bir sunucu bu sayede ikinci şansı alır. Analiz hatasının metni `Genel Durum` sütununda değil **`Erisim` sütununda** durur (`Analiz hatasi: ...`), süzgeç oraya bakar. Buna karşılık meşru bir `KONTROL EDILEMEDI` (örneğin build eşlenmedi) gerçek bir ölçüm sonucudur ve boşuna yeniden taranmaz.
- **Yarım kayıt 4 saatten eskiyse kullanılmaz** (`$kismiEnFazlaSaat`). Pencere bilinçli olarak dardır: taşınan satırlar o anda ölçülmüş değildir, 24 saat olsaydı dün gece ölçülmüş bir satır bugünün raporuna taze gibi girerdi.
- **Tarihi gelecekte olan yarım kayıt reddedilir.** Yaş negatif olacağı için "çok eski" kontrolünü geçer, üstelik dosya adı sıralamasında hep başta gelir.
- **Taşınan satırlar işaretlenir:** o satırların `Erisim` sütununa `Onceki turdan (HH:mm)` yazılır ve tarama sonunda kaç satırın taşındığı ekranda bildirilir. Raporu okuyan kişi hangi satırın bu koşuda ölçüldüğünü ayırt edebilir.
- Beklenen sütunları taşımayan veya zamanı okunamayan yarım kayıt yoksayılır, baştan taranır.
- Yarım kayıtta olup listede olmayan sunucu kullanılmaz; listede olup yarım kayıtta olmayan sunucu taranır.
- Tarama tamamlanıp nihai rapor yazıldığında klasördeki **tüm** `_kismi.csv` dosyaları silinir; aksi halde eski bir yarım kayıt sonraki koşuda "devam" diye önerilirdi.

Yarım kayıt, kurulum script'i tarafından **asla** kabul edilmez: `DotNet_2_Yamalama.ps1` yalnız `DotNet_Kontrol_Raporu_<zaman>.csv` desenini okur, `_kismi` eki o desene uymaz. Böylece eksik veriyle kurulum başlamaz.

### Rapor 24 saatten eski olursa kabul edilmez

`DotNet_2_Yamalama.ps1` içindeki `$raporEnFazlaSaat` ayarı varsayılan olarak **24**'tür. Rapor bundan eskiyse script çalışmayı reddeder ve yeni tarama ister. Rapor zamanı **dosya adından** okunur (dosya sonradan güncellense de değişmez); zaman okunamıyorsa rapor bayat sayılır (fail-closed).

Kabul edilen bir raporla devam edilirken de, **seçilen her sunucu kurulumdan hemen önce yeniden ölçülür**. Nedeni:

- Aradan geçen sürede yama başka bir yoldan (WSUS, elle kurulum, başka bir ekip) kurulmuş olabilir.
- Zaten kayıtlı bir paketi tekrar kurmaya çalışmak **DISM tarafından reddedilir** (`0x800F081E`). O zaman kurulum başarısız sayılır ve sunucu her turda listeye geri gelir.
- Ölçüm yapılamazsa sunucu o turda **atlanır**; körlemesine kurulum yapılmaz.
- Taze ölçüm rapora yazılır, böylece sonraki tur ve sonraki çalıştırma aynı bilgiyi görür. Yeniden ölçümde artık aksiyon gerekmediği anlaşılan sunucu listeden düşer.

Yeniden ölçüm **her iki modda** yapılır: UZAK modda hedef sunucu 445/SMB üzerinden yeniden ölçülür, LOKAL modda analiz bu makinede çalıştırılır. Ölçüm yapılamazsa sunucu o turda **atlanır** ve kurulum denenmez; ölçüm sonucunda bir alan eksik gelirse de ölçüm başarısız sayılır, taze ve bayat veri karıştırılmaz.

Ölçüm **onay sorusundan önce** yapılır. Sebebi: onay bayat rapora göre alınırsa, rapor "yalnız yeniden başlatma gerekiyor" derken taze ölçüm eksik yama bulabilir ve operatörün hiç onaylamadığı bir kurulum başlayabilirdi.

**LOKAL modda rapor yalnız bu makinenin satırıyla sınırlanır.** Sebebi: lokal modda rapor `C:\Windows\Temp\sonuc` altından okunur ve orada başka bir makinenin ya da tüm filonun raporu bulunabilir; süzgeç olmadan "tümü" seçildiğinde o sunucuların KB'leri sırayla bu makineye kurulmaya çalışılırdı. Raporda bu makinenin satırı yoksa script durur.

**Yarıda kesilen tarama kurulumu sürükleyemez.** `DotNet_1_Tarama.ps1` tarama sürerken her 10 sunucuda ara kayıt yazar, ama bunu `DotNet_Kontrol_Raporu_<zaman>_kismi.csv` adına yazar. Nihai rapor yalnız tarama tamamlanınca yazılır ve `DotNet_2_Yamalama.ps1` yalnız `DotNet_Kontrol_Raporu_<zaman>.csv` desenini kabul eder. Böylece Ctrl+C ile kesilmiş bir tarama, tam rapor gibi görünüp eksik veriyle kuruluma giremez. Rapor yazılamazsa (CSV Excel'de açık, disk dolu) "kaydedildi" denmez ve kurulum script'ine yönlendirilmez. Listede olup raporda olmayan sunucu varsa sayısı uyarı olarak yazılır — bu bilgiyi yalnız tarama script'i bilir, çünkü kurulum script'i listeyi okumaz.

Rapor tarihi **gelecekte** ise de reddedilir (saat hatası veya elle oluşturulmuş dosya); dosya adı sıralaması böyle bir dosyayı en başa koyduğu için bu kontrol ayrıca gerekir.

Kurulumdan sonra durumu **doğrulamanın tek yolu yeni bir taramadır**; kurulum tek başına `GUNCEL` yazdırmaz.

### Sunucu listesi

Liste dosyasının adı **tam olarak `sunucular.txt`** olmalıdır. Klasördeki başka bir `.txt` (örneğin `sunucular - Copy.txt`) otomatik kullanılmaz; dosya yoksa tarama hata verip durur.

**Active Directory'den kopyalanan tablo doğrudan yapıştırılabilir.** ADUC veya `Get-ADComputer` çıktısı sekmeyle ayrılmış sütunlar hâlinde gelir; her satırın **ilk sütunu** sunucu adı sayılır, geri kalan sütunlar atılır:

```
Name	Type	Description
ORNEK-AD01	Computer	
ORNEK-AD02	Computer	IIS sunucusu
"ORNEK-AD03"	Computer	
```

Bu dosyadan `ORNEK-AD01`, `ORNEK-AD02`, `ORNEK-AD03` okunur. Atlanan satırlar:

| Satır | Neden atlanır |
|---|---|
| `Name`, `Type`, `Description`, `Ad`, `Tur`, `Aciklama` | sütun başlığı |
| `Computer`, `Group`, `User`, `Bilgisayar`, `Grup`, `Kullanici` | tablo başlığının ikinci sütunu, tek başına geldiğinde |
| `---`, `===`, boş satır | ayraç |
| `#` ile başlayan satır | yorum |
| `\\sunucu\paylasim` | klasör/paylaşım yolu, sunucu adı değil |

Sunucu adı kuralı: harf veya rakamla başlar ve biter, arada `. _ -` olabilir, **en fazla 63 karakter**. Eşleştirme **büyük/küçük harfe duyarlı** yapılır; Türkçe yerel ayarda `I`/`ı` katlanmasının geçersiz bir adı geçerli göstermesi böylece engellenir. Kurala uymayan bir satır çıkarsa ekranda gösterilir ve **devam edilsin mi diye sorulur (E/H)**. Soru sorulamayan bir ortamda (zamanlanmış görev, girdi yönlendirilmiş) script **durur** — sessizce yanlış listeyle taramaz.

Tırnak içindeki adlar (`"ORNEK-WEB01"`) temizlenir, satır başındaki girintiler atılır, aynı sunucu farklı yazımlarla geçse bile bir kez taranır.

> **Bilinen sınır:** boşluk içermeyen bir grup/OU adı (örneğin `SQLServers`) ad kuralına uyduğu için liste satırı sayılır ve hayalet bir sunucu olarak taranmaya çalışılır. Sonuç `ERISILEMEDI` olur — rapora gürültü ekler, ama hiçbir zaman yanlış bir yeşil üretmez.

Paket klasörü ilk gerektiğinde (yalnız kurulum tarafında) sorulur ve `paket_yolu.txt` dosyasına kaydedilir; sonraki çalıştırmalarda tekrar sorulmaz.

### Hangi paketler indirilecek

Paketler [Microsoft Update Catalog](https://www.catalog.update.microsoft.com) üzerinden indirilir: aşağıdaki tablolarda KB numarasına tıklayınca doğrudan o paketin katalog sayfası açılır, oradan `.msu` dosyası indirilir. Sunucunuzun mimarisine uyan dosyayı seçin (genellikle **x64**).

**CVE-2026-105519 — Windows kümülatif güncellemesi (10 Aralık 2026)**
KB yalnız Windows build numarasına bağlıdır, .NET sürümü fark etmez. Tablolarda **yalnız sunucu paketleri** vardır; istemci (Windows 10/11) paketleri bu aracın kapsamında değildir.

| Build | İşletim sistemi | KB | Not |
|---|---|---|---|
| 14393 | Windows Server 2016 | [KB5143581](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5143581) | ESU aboneliği gerekir |
| 17763 | Windows Server 2019 | [KB5143582](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5143582) | |
| 20348 | Windows Server 2022 | [KB5143584](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5143584) | |
| 26100 | Windows Server 2025 | [KB5143580](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5143580) | hotpatch: [KB5143588](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5143588) |

**CVE-2026-142748 (NemesIIS) — .NET Framework güncellemesi (8 Aralık 2026)**
KB hem build'e hem kurulu .NET 4.x sürümüne bağlıdır. Tek paket hem .NET 3.5 hem 4.x tarafını yamalar.

| Build | İşletim sistemi | .NET 4.8.1 ise | .NET 4.8 / 4.6.2-4.7.2 ise |
|---|---|---|---|
| 14393 | Windows Server 2016 | — | 4.8 → [KB5137295](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5137295), eski → [KB5134786](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5134786) |
| 17763 | Windows Server 2019 | — | 4.8 → [KB5137289](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5137289), eski → [KB5137290](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5137290) |
| 20348 | Windows Server 2022 | [KB5137284](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5137284) | [KB5137287](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5137287) |
| 26100 | Windows Server 2025 | [KB5137282](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5137282) | [KB5137282](https://www.catalog.update.microsoft.com/Search.aspx?q=KB5137282) |

**Hangi .NET sürümünde olduğunuzu rapordan anlarsınız** — `DotNet4` sütunu:

| Sütun değeri | Anlamı |
|---|---|
| `4.8.9xxx.x` | .NET Framework 4.8.1 |
| `4.8.4xxx.x` | .NET Framework 4.8 |
| `4.7.xxxx.x` | .NET Framework 4.6.2 – 4.7.2 |

Pratik yol: önce `DotNet_1_Tarama.ps1` ile yalnız tarama yapın, sonra raporda `ZAFIYETLI` satırlarının `KB` sütunlarına bakın — orada hangi paketin gerektiği zaten yazar. `DotNet_2_Yamalama.ps1`, paket klasöründe bulunmayan KB'leri sunucu seçilmeden önce ayrıca uyarır.

### Paket dosyalarının adlandırması

Paketler `*<KB>*<mimari>*.msu` kalıbıyla aranır. Microsoft Update Catalog'dan indirilen dosya adları bu kalıba zaten uyar:

```
windows10.0-kb5143582-x64_a3fdd1b89a3ac5080ad6cf1168696b93db34c5fc.msu
windows10.0-kb5137287-x64-ndp48_f158b8233dc919e1e05eee762672afcd5d8b2904.msu
```

---

## Çalışma modları

Hem `DotNet_1_Tarama.ps1` hem `DotNet_2_Yamalama.ps1` açılışta sorar:

`DotNet_1_Tarama.ps1`:

```
[?] Calisma modu secimi:
    L = LOKAL : yalniz BU sunucu kontrol edilir (liste ve 445 gerekmez)
    U = UZAK  : C:\scripts\DotNet_Zafiyetleri_2026-main klasorundeki sunucular.txt listesi 445/SMB ile taranir
Mod (L / U, bos = U):
```

Klasör adı ekranda çalıştığınız klasöre göre görünür; sabit bir yol değildir.

`DotNet_2_Yamalama.ps1` aynı soruyu sorar ama metni farklıdır, çünkü o script listeyi okumaz:

```
[?] Calisma modu secimi:
    L = LOKAL : yalniz BU sunucuya kurulum yapilir (445 gerekmez)
    U = UZAK  : rapordaki sunuculara 445/SMB uzerinden kurulum yapilir
    Not: bu script sunucular.txt OKUMAZ; hangi sunucuda ne eksik bilgisi RAPORDAN gelir.
    DotNet_1_Tarama.ps1 hangi modda calistirildiysa burada AYNI mod secilmelidir.
Mod (L / U, bos = U):
```

| | LOKAL (L) | UZAK (U) |
|---|---|---|
| Nerede çalışır | Sunucunun kendi üzerinde | Alan denetleyicisinde |
| Sunucu listesi | Gerekmez | `sunucular.txt` (yalnız tarama okur) |
| 445 / geçici servis | Kullanılmaz | Kullanılır |
| Çıktı klasörü | `C:\Windows\Temp\sonuc` | Çalışma klasörünün `sonuc` alt klasörü |
| Paralel tarama | Yok (tek sunucu) | Aynı anda 5 sunucu |
| Paralel kurulum | Yok (tek sunucu) | Aynı anda 2 sunucu (`$esZamanliKurulum`) |
| Kurulum öncesi yeniden ölçüm | Var (analiz bu makinede çalışır) | Var (445/SMB ile) |

İki modda **aynı tespit ve kurulum kodu** çalışır (ikisi de `DotNet_4_Ortak.ps1`'den gelir); fark yalnızca kodun nereden başlatıldığıdır. LOKAL modda rapor ve log `C:\Windows\Temp\sonuc` altına yazılır (sunucuda kalıcı bir klasör bırakmamak için), bu yüzden `DotNet_2_Yamalama.ps1` LOKAL modda raporu da orada arar.

**`DotNet_3_Iz_Arama.ps1` bu konuda farklıdır:** LOKAL modda da raporu Temp'e değil, scriptlerin yanındaki `sonuc` klasörüne yazar. Salt okunur çalıştığı ve tek bir CSV ürettiği için bilinçli bırakılmış bir farktır; raporu scriptlerin yanında arayın.

**İki script aynı modda çalıştırılmalıdır.** `DotNet_1_Tarama.ps1` bitişte hangi modda çalıştığını ve raporu hangi klasöre yazdığını ekrana yazar; `DotNet_2_Yamalama.ps1` başka modda açılırsa başka bir klasöre bakar ve raporu hiç bulamaz.

---

## Akış

```
DotNet_1_Tarama.ps1:    Tarama ─▶ Rapor (CSV)

DotNet_2_Yamalama.ps1:  Rapor (24 saat kapisi) ─▶ Eksik paket uyarisi ─▶ Sunucu secimi ─▶ onay
                   ─▶ kurulum oncesi yeniden olcum ─▶ kurulum ─▶ yeniden baslatma
                   ─▶ sonuclar AYNI rapora yazilir
```

- Tarama paraleldir (aynı anda 5 sunucu), kurulum paraleldir (aynı anda **2** sunucu — paket hedefe kopyalandığı için bu bir bant genişliği ayarıdır). Tek sunucu seçildiyse veya LOKAL moddaysa havuz kurulmaz, doğrudan çalıştırılır.
- Kurulumda önce .NET paketi, sonra Windows LCU kurulur; yeniden başlatma sunucu başına **bir kez** sorulur.
- Kurulum, `.msu` paketini hedefte açar ve içindeki `.cab` dosyalarını DISM ile kurar. Servicing Stack (SSU) paketi varsa önce o kurulur.
- Rapor ara ara diske yazılır: tarama sırasında her 10 sunucuda bir, kurulum sırasında her iş bittiğinde. Oturum kopsa da o ana kadarki sonuçlar kaybolmaz.
- Hedefte kurulum scripti hiç çalışmazsa (AppLocker, imza politikası, Constrained Language Mode) geçici servis başlatıldıktan sonra 3 dakika içinde anlaşılır; o sunucu için zaman aşımı dolana kadar beklenmez, geçici servis ve klasör temizlenir.
- Sunucuda **bizim yamamızdan bağımsız** bekleyen bir yeniden başlatma varsa kurulumdan önce ne yapılacağı sorulur (önce yeniden başlat / yine de kur / atla); bu soru yalnız o sunucular için gelir.

---

## Rapor

Rapor, çalışma klasörüne `DotNet_Kontrol_Raporu_yyyyMMdd_HHmm.csv` adıyla yazılır (UTF-8, Excel'de doğrudan açılır). Depodaki [`ornek_rapor.csv`](ornek_rapor.csv) örnek çıktıdır. `DotNet_2_Yamalama.ps1` kurulum sonuçlarını **aynı dosyaya** yazar, yeni dosya açmaz.

Sütun sırası **sonuç önce** mantığındadır: soldan sağa okurken ilk gördüğünüz şey sunucunun adı ve genel durumudur, ayrıntılar sağa doğru gider.

| Sunucu | Genel Durum | NemesIIS … Durum | CVE-2026-105519 … Durum | Sistem Yeniden Baslatma Bekliyor | OS Build | DotNet4 |
|---|---|---|---|---|---|---|
| ORNEK-WEB01 | GUNCEL | GUNCEL | GUNCEL | YOK | 20348.6019 | 4.8.4813.0 |
| ORNEK-WEB02 | 1 ZAFIYET (105519) | GUNCEL | ZAFIYETLI | YOK | 17763.9245 | 4.8.4813.0 |
| ORNEK-APP01 | 2 ZAFIYET | ZAFIYETLI | ZAFIYETLI | YOK | 17763.9245 | 4.8.4805.0 |
| ORNEK-APP02 | REBOOT BEKLIYOR | GUNCEL | KURULDU (reboot bekliyor) | VAR (yama kurulumu) | 20348.5622 | 4.8.4813.0 |
| ORNEK-DC01 | KAPSAM DISI | KAPSAM DISI (IIS Yok) | KAPSAM DISI (IIS Yok) | YOK | 20348.6019 | - |
| ORNEK-ESKI01 | ERISILEMEDI | ERISILEMEDI | ERISILEMEDI | - | - | - |

**14 sütun, bu sırayla** (sütunların tanımı `DotNet_4_Ortak.ps1` içindeki tek tabloda durur, iki script de o tablodan okur):

| # | Sütun | Ne yazar |
|---|---|---|
| 1 | `Sunucu` | Listedeki sunucu adı (veya IP) |
| 2 | `Genel Durum` | Tek bakışta sonuç: `GUNCEL`, `2 ZAFIYET`, `1 ZAFIYET (105519)`, `REBOOT BEKLIYOR`, `YENIDEN TARAYIN`, `KONTROL EDILEMEDI`, `ERISILEMEDI`, `KAPSAM DISI`, `BILINMIYOR (durum okunamadi)`. Birden fazlası birleşebilir: `1 ZAFIYET (NemesIIS) + KONTROL EDILEMEDI` |
| 3 | `NemesIIS (CVE-2026-142748) Durum (8 Aralik 2026)` | .NET Framework yamasının durumu |
| 4 | `NemesIIS (CVE-2026-142748) KB` | Bu sunucuya gereken .NET KB numarası; kuruluysa `(Yuklu)` eklenir |
| 5 | `CVE-2026-105519 Durum (10 Aralik 2026)` | Windows kümülatif yamasının durumu |
| 6 | `CVE-2026-105519 KB` | Bu sunucuya gereken Windows KB numarası; kuruluysa `(Yuklu)` eklenir |
| 7 | `Sistem Yeniden Baslatma Bekliyor` | Bizim yamamızdan **bağımsız**, sunucuda önceden bekleyen yeniden başlatma: `VAR (kaynak)` / `YOK` |
| 8 | `Erisim` | 445/SMB bağlantı sonucu, hata varsa sebebi (LOKAL modda `OK (lokal)`) |
| 9 | `IIS Kurulu` | `True` / `False` — IIS yoksa sunucu kapsam dışıdır |
| 10 | `Isletim Sistemi` | Windows sürüm adı ve build |
| 11 | `OS Build` | Build + UBR (ör. `20348.6019`) — 105519 kararı buna bakar |
| 12 | `Mimari` | `x64` / `arm64` — indirilecek paketi belirler |
| 13 | `DotNet4` | `System.Web.dll` 4.x sürümü — gereken .NET KB'sini belirler. 64-bit ve 32-bit kopyalar farklıysa **en düşüğü** yazılır: `4.8.4813.0 (en dusuk; 64-bit ve 32-bit kopyalar farkli)` |
| 14 | `DotNet35` | `System.Web.dll` 2.0 sürümü (.NET 3.5); kurulu değilse `Yok`. Burada da en düşük kopya yazılır. GAC'ta kalmış artık bir kopya "kurulu" saydırmaz |

Başlangıç/bitiş saati ve süre bilgisi rapora yazılmaz: her sunucunun süresi tarama sırasında o sunucunun satırının sonunda ekranda görünür (`[12/47] ORNEK-WEB01 -> GUNCEL ... (51 sn)`), toplam ve sunucu başına ortalama süre de tarama bitiminde yazılır.

Rapordaki `Genel Durum` sütunu `DotNet_2_Yamalama.ps1` tarafından olduğu gibi kullanılmaz; iki zafiyet sütunundan **yeniden hesaplanır**. Böylece dosya elle düzenlenmişse (boş, boşluklu veya tanınmayan hücre) sunucu sessizce atlanmaz. Kaç satırın yeniden hesaplandığı ekranda yazılır.

### Durum değerleri

| Değer | Anlamı |
|---|---|
| `GUNCEL` | Yama kurulu ve devrede |
| `ZAFIYETLI` | Yama eksik, kurulum gerekiyor |
| `KURULDU (reboot bekliyor)` | Paket kurulu ama yeniden başlatılmadığı için **devrede değil** — zafiyetli sayılır. Taramada bunu tespit eden tek ölçüm, çalışan `w3wp.exe` işçisinin hâlâ eski `System.Web.dll`'i yüklü tutmasıdır (sunucudaki bekleyen yeniden başlatma kaydı bu karara **girmez**, o ayrı bir sütundur). 105519 tarafında ise "KB kurulu ama UBR hâlâ düşük" hâli bu durumu verir. Bu yolla bulunduğunda aksiyon tablosunda `app pool recycle (veya yeniden baslatma)` yazar — canlı bir web sunucusunu gereksiz yeniden başlatmamak için |
| `KURULDU (yeniden baslatma planlandi)` | Yeniden başlatma komutu gönderildi, doğrulama için yeni tarama gerekir |
| `DOGRULANMADI (yeniden tarayin)` | Önceki bir turdan kalan başarılı kurulum kaydı kullanıldı; kurulum tekrarlanmadı ve ölçüm yapılmadı. Yeniden başlatma önerilmez, yeni tarama gerekir |
| `KAPSAM DISI (IIS Yok)` | Sunucuda IIS kurulu değil |
| `KAPSAM DISI (istemci)` | İstemci işletim sistemi (Windows 10/11); ölçüm yapılmaz, işlem yapılmaz — bu araç yalnız sunucular içindir |
| `BILINMIYOR (...)` | Ölçüm yapılamadı ya da eşleme yok; karar verilemedi (asla `GUNCEL` yazılmaz). Görülebilecek biçimler: `build eslenmedi`, `.NET 4 surumu eslenmedi`, `.NET 3.5 hedef surumu bilinmiyor`, `.NET bulunamadi`, `durum okunamadi`, `analiz hatasi`, `System.Web.dll kopyasi okunamadi`, `GAC kopyasi eski`, `32-bit ve 64-bit kopyalar ayrismis` |
| `ERISILEMEDI` | Sunucuya ulaşılamadı |

`Genel Durum` bunları birleştirir: `1 ZAFIYET (105519) + KONTROL EDILEMEDI` gibi.

`Sistem Yeniden Baslatma Bekliyor` ayrı bir bilgidir: sunucuda **bizim yamamızla ilgisi olmayan**, bekleyen bir yeniden başlatma olup olmadığını ve kaynağını gösterir (`VAR (yama kurulumu)`, `VAR (Windows Update)`, `VAR (dosya degisikligi)`, `YOK`).

---

## Ayarlar

Ayarların tamamı `DotNet_4_Ortak.ps1` dosyasının başındadır; iki script de aynı değerleri oradan okur. İki ayar istisnadır, çünkü yalnız tek bir script onu kullanır: `$raporEnFazlaSaat` (`DotNet_2_Yamalama.ps1`, raporun yaşı) ve `$kismiEnFazlaSaat` (`DotNet_1_Tarama.ps1`, yarım kaydın yaşı).

| Değişken | Dosya | Varsayılan | Açıklama |
|---|---|---|---|
| `$anaKlasor` | `DotNet_4_Ortak.ps1` | *(scriptlerin bulunduğu klasör)* | Çalışma klasörü: liste, rapor ve loglar buraya yazılır. Varsayılan `$PSScriptRoot`, yani indirilen klasör olduğu gibi kullanılabilir. Sabit yol da yazılabilir |
| `$sysvolPath` | `DotNet_4_Ortak.ps1` | *(boş)* | Paket klasörü; boşsa sorulur ve kaydedilir |
| `$esZamanliTarama` | `DotNet_4_Ortak.ps1` | 5 | Aynı anda taranacak sunucu sayısı |
| `$esZamanliKurulum` | `DotNet_4_Ortak.ps1` | 2 | Aynı anda kurulum yapılacak sunucu sayısı. **Bant genişliği ayarıdır:** paket hedefe kopyalanır, LCU ~900 MB, yani 2 sunucu ~1,8 GB eşzamanlı trafik. Paket klasörünün bulunduğu sunucunun ağı darboğaz olursa bu değeri düşürün |
| `$portZamanAsimiMs` | `DotNet_4_Ortak.ps1` | 5000 | 445 portu ön kontrol süresi |
| `$uzakCiktiBeklemeSn` | `DotNet_4_Ortak.ps1` | 150 | Tarama sonucunun (JSON) bekleme süresi |
| `$sunucuBasinaSureDk` | `DotNet_4_Ortak.ps1` | 4 | Tarama için sunucu başına üst sınır (JSON beklemesinden küçük kalırsa otomatik yükseltilir) |
| `$dotnetKurulumDk` / `$lcuKurulumDk` | `DotNet_4_Ortak.ps1` | 20 / 30 | Kurulum zaman aşımı (dakika) |
| `$uzatmaAdimiDk` / `$enFazlaUzatmaDk` | `DotNet_4_Ortak.ps1` | 5 / 40 | Kurulum ilerliyorsa süre uzatma |
| `$ilkIlerlemeSn` / `$ilerlemeAraligiSn` | `DotNet_4_Ortak.ps1` | 30 / 180 | Ekrana ilerleme yazma aralığı |
| `$raporEnFazlaSaat` | `DotNet_2_Yamalama.ps1` | 24 | Raporun kabul edildiği en fazla yaş (saat) |
| `$kismiEnFazlaSaat` | `DotNet_1_Tarama.ps1` | 4 | Yarıda kalan taramanın kullanıldığı en fazla yaş (saat) |

`DotNet_3_Iz_Arama.ps1` ayarları kendi dosyasının başındadır: `$gunSayisi` (3 gün), `$dosyaBasinaEnFazlaMB` (50), `$toplamSureDk` (5), `$webKokEnFazlaBulgu` (50), `$ornekUzunluk` (240).

**Bu tavanlar bilerek düşüktür.** Betik sunucuyu yormadan üstünkörü bakmak için yazıldı; derin inceleme aracı değildir. Hedefteki arama süreci ayrıca `BelowNormal` önceliğe alınır, böylece `w3wp.exe` gibi gerçek iş yapan süreçlerin önünde beklemez. Daha geniş bir pencere gerekiyorsa bu üç değeri geçici olarak yükseltebilirsiniz; eksik bakılan her kaynak zaten "kapsam boşluğu" olarak raporlanır, sessizce "temiz" denmez.

### Kurulum süresi neden uzayabiliyor

DISM işin büyük kısmını CBS'e (TrustedInstaller) devreder ve `dism.log` bu sırada neredeyse büyümez. Script bu yüzden ilerlemeyi `C:\Windows\Logs\CBS\CBS.log` dosyasının **son satırından** izler. Süre dolduğunda log hâlâ ilerliyorsa bekleme uzatılır; durmuşsa kurulum terk edilir — ama **DISM asla durdurulmaz**, çünkü yarım kalan bir bileşen işlemi sistemi bozabilir.

---

## Tasarım ilkesi: fail-closed

Ölçülemeyen hiçbir şey "güncel" sayılmaz:

- Tarama hata verirse sunucu `ERISILEMEDI` olur, `GUNCEL` olmaz.
- Build veya .NET sürümü tabloda yoksa `BILINMIYOR` yazılır.
- `System.Web.dll` kararı **Framework kopyalarının en düşüğüne** göre verilir: 64-bit yamalı ama 32-bit kopya eskiyse sunucu yamalı sayılmaz. Bu hâlde `ZAFIYETLI` de yazılmaz — paket zaten kayıtlı olduğu için DISM yeniden kurulumu kabul etmez (`0x800F081E`) ve sunucu her turda kurulum listesine geri gelirdi. Yazılan değer `BILINMIYOR (32-bit ve 64-bit kopyalar ayrismis)` olur ve elle incelenmesi istenir.
- **GAC kopyası** daha düşükse `ZAFIYETLI` denmez (paket zaten kurulu olduğu için DISM kabul etmez ve sunucu her turda listeye geri gelirdi), `GUNCEL` de denmez: `BILINMIYOR (GAC kopyasi eski)` yazılır ve elle incelenmesi istenir.
- Bir **Framework** kopyası okunamadıysa (kilit, ACL) `BILINMIYOR (System.Web.dll kopyasi okunamadi)` yazılır — dosya var ama sürümü okunamadığında o taraf "kurulu değil" görünür; bu yüzden okunamayan kopya sayısı ayrıca tutulur ve diğer taraf yamalı olsa bile `GUNCEL` yazılmaz. Rapor sütununda `Okunamadi (1 kopya)` görünür.
- **GAC** kopyası okunamadıysa veya GAC klasörü listelenemediyse karar değişmez (GAC zaten yeşil/kırmızı kararının dışındadır), ama `GUNCEL` metni çekincesiz bırakılmaz: `(Yuklu; GAC kopyasi kontrolu eksik kaldi)` yazılır. Aynısı okunamayan bir işçi süreci için de geçerlidir.
- Diskte her şey yamalı olsa bile çalışan bir `w3wp.exe` işçisi eski DLL'i yüklü tutuyorsa `GUNCEL` yazılmaz.
- Taramada bozuk veya eksik alanlı bir sonuç (başka sürümün JSON'u, yarım çıktı) kullanılmaz; sunucu `ERISILEMEDI` sayılır.
- Tarama bitişindeki "aksiyon gereken sunucu yok" cümlesi yalnız **her satır** `GUNCEL` veya `KAPSAM DISI` ise yazılır. `ERISILEMEDI` ve `BILINMIYOR` satırları ayrı bir uyarı olarak sayılır; ölçülemeyen sunucu temiz görünmez.
- `DotNet_2_Yamalama.ps1` 24 saatten eski veya zamanı okunamayan raporu reddeder; kurulum öncesi ölçüm yapılamayan sunucuyu o turda atlar.
- Kurulum başarılı olsa bile durum en iyi hâlde `KURULDU (reboot bekliyor)` olur; `GUNCEL` kararını **yalnız yeni bir tarama** verebilir.
- Kurulum başarısızsa sunucu listede kalır, tekrar denenebilir.
- Zaten çalışan bir kurulumun klasörüne dokunulmaz; önceki denemede kurulmuş bir yama tekrar kurulmaz.
- Rapordaki KB hücresi bozuksa kurulum yapılmaz: KB değeri `KB` + 6-8 rakam kalıbına uymuyorsa `Gecersiz KB degeri` hatası verilir, yoksa klasördeki rastgele bir `.msu` kurulabilirdi.

---

## Hata kodları

| Kod | Anlamı |
|---|---|
| `0` / `3010` | Başarılı (3010 = yeniden başlatma gerekli) |
| `-1` | Paket açıldı ama `.cab` bulunamadı |
| `-2` | `expand` ile `.msu` açılamadı |
| `-3` | Hedefte `dism.exe` yok |
| `-4` | Hedefte yetersiz disk alanı |
| `-5` | Kurulabilir paket bulunamadı (yalnız SSU/meta) |
| `-6` | `dism.exe` çalıştırılamadı — kurulum **yapılmadı** |
| `-7` | Kurulan paket beklenen KB değil |
| `-8` | Önceki turdan kalan kayıt `0` idi: kurulum tekrarlanmadı, durum `DOGRULANMADI (yeniden tarayin)` yazıldı, yeniden başlatma önerilmedi |
| `-9` | Önceki turdan kalan kayıt `3010` idi: kurulum tekrarlanmadı, durum `KURULDU (reboot bekliyor)` yazıldı ve yeniden başlatma soruldu |
| `-10` | Kurulum scripti hedefte hiç çalışmadı (log oluşmadı); politika engeli olabilir, yama elle kurulmalı |
| `0x800F081E` | Paket bu sisteme uygulanamıyor (yanlış build/.NET sürümü veya zaten yüklü) |
| `0x800F0823` | Servicing Stack Update (SSU) eksik |
| `0x800F082F` | Bekleyen bir kurulum/yeniden başlatma var |
| `50` | DISM paketi kabul etmedi (`ERROR_NOT_SUPPORTED`) |

---

## Doğrulama durumu

Aşağıdaki kontroller yapıldı; **tam pilot test yapılmadı**. Hangi güvencenin nereden geldiği net olsun diye ikisi ayrı yazılmıştır.

Gerçek sunucularda bugüne kadar yapılanlar: **bir tarama koşusu** iki Windows Server 2019 makinesinde başarıyla çalıştı (ikisi de zaten yamalıydı, yani canlıda `ZAFIYETLI` kararı hiç üretilmedi) ve **bir iz araması** IIS kurulu olmayan bir alan denetleyicisinde çalıştı. **Kurulum ve yeniden başlatma canlıda hiç denenmedi.** İz aramanın uzak modu da hiç çalıştırılmadı.

**Yapılan kontroller**

| Kontrol | Sonuç |
|---|---|
| Beş dosyanın sözdizimi (PowerShell ayrıştırıcısı, `Parser::ParseFile`) | 0 hata |
| Hedef sunucuda çalışan analiz kodu (439 satır, here-string içinde) | 0 hata |
| Kurulum kodu (81 satır, here-string içinde) | 0 hata |
| `Get-GenelDurum` durum birleştirme tablosu (16 durum) | Tamamı doğru |
| Fail-closed özellik testi: 63 geçersiz/elle yazılmış durum metni | Hiçbiri `GUNCEL` üretmedi |
| `GUNCEL DEGIL`, `GUNCELLENMEDI`, `YARI GUNCEL` gibi yakın metinler | Yeşile geçmiyor (beyaz liste tam eşleşme arar) |
| `Convert-RaporBasliklari` (Türkçe tarihli başlıklar → iç sütun adları) | Doğru |
| Karar zinciri, **gerçek PowerShell'de çalıştırılarak** (ölçülemeyen kopya, 32/64-bit ayrışma, GAC, build/sürüm eşlemeleri) | 16/16 doğru |
| İz arama veri yolu: hedef JSON yazar → DC okuyup tek CSV'de birleştirir | 5/5 doğru (tek elemanlı dizi, boş liste, özel karakter, çok sunucu, kırpma) |
| Yarıda kalan taramadan devam süzgeci | 10/10 doğru |
| Beş dosyada ASCII dışı karakter, parantez/here-string dengesi | 0 / dengeli |
| AD'den kopyalanan sekmeli liste (başlık, girintili satır, tırnak, yorum, ayraç) | 5/5 sunucu doğru okundu |
| Sunucu adı uzunluk sınırı (63 kabul / 64 red) ve sondaki nokta | Doğru |
| `sonuc` klasörü hata yolları (yetki yok, aynı adda dosya, yol kullanılamıyor, boş klasör, eski konumdaki dosya) | 6/6 doğru; hiçbirinde script durmadı |
| `sonuc` klasörünün gerçekten oluştuğu ölçülüyor mu (`-Force` hatayı yutuyor) | Ölçülüyor; oluşmazsa köke dönülüyor |
| İz arama CSV'si: PowerShell 5.1'de `ConvertFrom-Json` iç içe dizi üretmesi | Düzeltildi; eski ve yeni yol ayrı ayrı ölçüldü |
| Bağımsız gözden geçirme turu (kodu yazmayan ayrı denetleyici) | 6 tur |

Here-string içindeki kod ayrı ayrıştırılmıştır; dosya ayrıştırması bir metin sabitinin içine bakmaz, oradaki bir yazım hatası ancak hedef sunucuda ortaya çıkardı.

| PSScriptAnalyzer (kural analizi, `Error` + `Warning`) | **0 Error**, 284 Warning — aşağıda açıklandı |

**PSScriptAnalyzer çıktısı**

Kendiniz çalıştırırsanız (`Invoke-ScriptAnalyzer -Path . -Severity Error,Warning`) `Error` seviyesinde bulgu çıkmaz. Uyarıların dağılımı ve neden böyle oldukları:

| Kural | Adet | Neden böyle |
|---|---|---|
| `PSAvoidUsingWriteHost` | 237 | Bu bir **etkileşimli konsol aracıdır**: operatör ekranda renkli durum satırları görür, çıktı bir boru hattına beslenmez. `Write-Output` kullanılsaydı rapor nesneleri ile ekran metni karışırdı. |
| `PSUseDeclaredVarsMoreThanAssignments` | 21 | Çoğu yanlış pozitif: `DotNet_4_Ortak.ps1`'deki ayarlar (`$anaKlasor`, `$esZamanliTarama`…) **başka dosyalarda** kullanılır, linter dosyalar arasını görmez. Paralel işe geçirilen ayarlar da aynı sebeple işaretlenir. Gerçekten ölü olan tek değişken kaldırıldı. |
| `PSAvoidUsingEmptyCatchBlock` | 12 | Hepsi bilinçli "en iyi gayret, güvenli varsayılana dön" kalıbı; her birinin yanında neden boş olduğu yazılıdır. Karar kritik bir hatayı yutan boş `catch` yoktur — tek tek denetlendi. |
| `PSUseApprovedVerbs` | 8 | Türkçe fiiller (`Oku-`, `Topla-`, `Yaz-`, `Kur-`). Deponun tamamı bu stilde; okunurluk tercih edilmiştir. |
| `PSUseLiteralInitializerForHashtable` | 2 | Yanlış pozitif: `New-Object System.Collections.Hashtable ([StringComparer]::OrdinalIgnoreCase)` **kasıtlıdır**. `@{}` kullanılsaydı sunucu adı eşleştirmesi büyük/küçük harfe duyarlı olurdu. |
| `PSUseShouldProcessForStateChangingFunctions` | 2 | `-WhatIf` desteği yok; onay akışı scriptin kendi menüsünde, isim ve sayıyla sorularak alınır. |
| `PSAvoidOverwritingBuiltInCmdlets` | 1 | `Write-Log`. PowerShell çekirdeğinde böyle bir cmdlet **yoktur** (kontrol edildi); uyarı linter'ın Windows uyumluluk profilinden gelir. Script kapsamındaki fonksiyon kendi çağrılarında zaten önceliklidir ve hiçbir modülün `Write-Log`'una bağımlılık yoktur. |
| `PSReviewUnusedParameter` | 1 | `Install-YamaViaSMB -Tip`. Fonksiyonun içinde kullanılmaz; zaman aşımı ve reboot kararını **çağıran** taraf `$Tip`'e göre verir. Çağrılar konumsal argüman kullandığı için imza bozulmasın diye kaldırılmamıştır. |

**Yapılmayanlar**

- **Pilot test yapılmadı.** Gerçek bir sunucuda tek uçtan uca koşu yapılmamıştır. İlk kullanımda tek sunucuda, geri alınabilir şekilde deneyin.
- Ölçüm ve kurulum yollarının zaman aşımı davranışı yalnız kod okunarak doğrulandı.
- Testler PowerShell 7 ayrıştırıcısıyla yapıldı; hedef ortam Windows PowerShell 5.1'dir. Scriptler 5.1 söz dizimiyle yazılmıştır (PS7'ye özgü `?:`, `??`, `&&` kullanılmaz), ama 5.1 üzerinde ayrıca `ParseFile` ile doğrulamanız iyi olur.

**Pilotta izlenecekler**

1. Tarama: `_kismi.csv` oluşuyor mu, tarama bitince siliniyor mu.
2. Kurulum öncesi ölçüm: `[1/1] SRV ...` satırı ne kadar sürüyor; bitince hedefte `DotNet_TempSvc` servisi ve `C:\Windows\Temp\DotNet_Kontrol_Check.ps1` kalmış mı.
3. Kapanış satırına değil **kurulum logundaki** `olcum basarisiz, atlandi` satırlarına bakın.
4. Raporu önce/sonra kopyalayıp satır sayısını karşılaştırın (düşmemeli).
5. `GUNCEL` kararını yalnız yeni bir `DotNet_1_Tarama.ps1` koşusundan alın; kurulum script'inin yazdığı `KURULDU` değeri son hüküm değildir.

---

## Bilinen sınırlar

- **Windows Server 2016 (build 14393)** Extended Security Updates (ESU) kapsamındadır; ESU aboneliği yoksa paket uygulanmaz. Raporda KB yanında `(ESU)` yazar.
- **Build 26100** hem Windows Server 2025 hem Windows 11 24H2'dir; ayrım `ProductType` ile yapılır. İstemci olanı kapsam dışı bırakılır, script yalnız Server 2025 değerlerini tutar.
- **Hotpatch** kurulu sistemlerde revizyon numarası daha düşüktür; hotpatch KB'si ayrıca kontrol edilir.
- İstemci işletim sistemleri (Windows 10 / 11) kapsam dışıdır: hiçbir ölçüm yapılmaz, script içinde istemciye özel KB numarası da bulunmaz. `KB5137282` gibi hem sunucu hem istemci için **aynı olan** paketler tabloda kalır (Server 2025 için zorunludur).
- **.NET 3.5 hedef sürümleri** Microsoft'un bu CVE için bildirdiği değerlerdir: `2.0.50727.8990` (Server 2016), `2.0.50727.9077` (Server 2019) ve `2.0.50727.9192` (Server 2022, Server 2025). Bu listede olmayan bir build'de .NET 3.5 **kuruluysa** karar verilmez, `BILINMIYOR (.NET 3.5 hedef surumu bilinmiyor)` yazılır ve o sunucu kurulum menüsünde görünmez (elle takip gerekir) — tahmin yapıp yanlışlıkla `GUNCEL` demektense ölçülemedi demek tercih edilmiştir.
- **.NET 4.8.1 hedef sürümü** `4.8.9366.0`'dır (Server 2022 ve Server 2025).
- Sürüm tabloları 11–12 Aralık 2026'da şu kaynaklardan doğrulanmıştır ve script içinde de aynı bağlantılarla kayıtlıdır: [CCB (Belçika) uyarısı](https://ccb.belgium.be/advisories/warning-critical-vulnerabilities-microsoft-iis-aspnet-and-httpsys-patch-immediately), [Kudelski Security](https://kudelskisecurity.com/research/nemesiis), [Mondoo KB5137282](https://mondoo.com/vulnerability-intelligence/vulnerability/KB5137282), [Cycode](https://cycode.com/blog/nemesiis-cve-2026-142748/). Yamalı `System.Web.dll` sürümleri 3.5 tarafında yalnız üç değerdir: `8990`, `9077`, `9192`.
- Rapor hücreleri elle düzenlenirse: `Genel Durum` boş bırakılan satır `BILINMIYOR` sayılır, KB hücresi bozulan satırda kurulum **yapılmaz** (`Gecersiz KB degeri` hatası) — yanlış paket kurulmasın diye.
- CVE-2026-105519'un sömürülmesi uygulamanın ASP.NET Forms authentication kullanmasına bağlıdır; script bu ayrımı **yapmaz**, yama tüm IIS sunucularına gerekli sayılır.
- Yama paketleri büyüktür (LCU ~900 MB). Paketlerin SYSVOL'de tutulması tüm etki alanı denetleyicilerine replike olacağı için kalıcı bir çözüm değildir; ayrı bir dosya paylaşımı tercih edilmelidir.
- Kurulum, yeniden başlatma ve iz aramanın uzak modu gerçek sunucularda **hiç çalıştırılmamıştır**; ilk kullanımda tek bir sunucuda, geri alınabilir şekilde deneyin ve çıktıyı doğrulayın.

---

## DotNet_3_Iz_Arama.ps1 — istismar denemesi izi arama

`DotNet_1_Tarama.ps1` ve `DotNet_2_Yamalama.ps1` "yamalı mıyım" sorusunu yanıtlar. Bu script farklı bir soruyu yanıtlar: **bu sunucuda denenmiş mi, bir şey bırakılmış mı?**

Diğer ikisi gibi açılışta **L / U modu** sorar ve `DotNet_4_Ortak.ps1`'i kullanır (445 kontrolü, geçici servis, liste okuma orada durur). Tek sunucuya götürecekseniz `DotNet_3_Iz_Arama.ps1` ile `DotNet_4_Ortak.ps1`'i **birlikte** kopyalayın.

```powershell
powershell -ExecutionPolicy Bypass -File C:\scripts\DotNet_Zafiyetleri_2026-main\DotNet_3_Iz_Arama.ps1
```

| Mod | Ne yapar |
|---|---|
| `L` = LOKAL | Yalnız bu sunucuda arar. Arama kodu ayrı bir süreçte çalıştırılır, ilerleme ekranda görünür. |
| `U` = UZAK | `sunucular.txt` listesindeki sunucularda arar. Arama kodu hedefe yazılıp geçici servisle çalıştırılır, bulgular JSON olarak döner ve **tek birleşik CSV**'de `Sunucu` sütunuyla birleştirilir. |

**Kod neden hedefte çalışıyor:** IIS logları çok büyük olabilir; SMB üzerinden okumak saatler sürerdi. Hedefte çalışır, yalnız **bulgular** (küçük JSON) geri döner.

**Salt okunur çalışır.** Hedefte yalnız kendi geçici dosyasını (`DotNet_Iz_Arama_<ek>.ps1`, `DotNet_Iz_Sonuc_<ek>.json`) ve geçici servisini (`DotNet_IzSvc_<ek>`) oluşturur, işi bitince ikisini de siler. Normal biten bir taramada servis silinemezse ekran özetinde `TEMIZLIK EKSIK` satırıyla ve CSV'de `Temizlik` / `BILGI` kaydıyla bildirilir; hükmü değiştirmez, servisi elle silin. **Takılıp terk edilen** sunucularda (`TAKILDI`) silme yalnız denenir, sonucu doğrulanmaz: bu sunucularda `DotNet_IzSvc*` servisinin kalıp kalmadığını elle kontrol edin (`sc.exe \\SUNUCU query type= service state= all`). Her koşunun **kendine ait bir eki** vardır: böylece önceki turdan kalmış bir sonuç dosyası bu turun sonucu sanılamaz ve iki operatör aynı anda çalıştırdığında birbirinin dosyasını ezemez. Hiçbir servis, dosya, ayar veya kayıt değiştirmez, ağa istek atmaz, istismar kodu içermez. Varsayılan olarak **son 3 güne** bakar.

Rapor adı lokal modda `DotNet_Iz_Arama_<sunucu>_<tarih>.csv`, uzak modda `DotNet_Iz_Arama_FILO_<tarih>.csv` olur; dosyalar `sonuc` klasörüne yazılır (klasör açılamazsa kök klasöre).

> Önceki sürümlerde rapor ve geçici dosyalar `NemesIIS_*` adıyla yazılıyordu. Ad, iki CVE'yi birden kapsadığı için `DotNet_*` olarak değiştirildi. Temizlik adımı, hedefteki `NemesIIS_Iz_*` geçici dosyalarını ve `NemesIIS_IzSvc*` servislerini **joker ile arayıp** siler (koşu eki her çalıştırmada değiştiği için birebir adla aramak işe yaramazdı); elinizdeki eski `NemesIIS_Iz_Arama_*.csv` raporları okunabilir durumda kalır, yalnız yeni koşular yeni adla yazar.

**Ölçüm yapılamazsa "iz yok" denmez.** Erişilemeyen sunucu, yazılamayan hedef, başlatılamayan servis, zaman aşımı, bozuk sonuç dosyası, takılıp terk edilen iş — hepsi rapora `UYARI` satırı olarak girer ve o sunucu için sonuç **güvence sayılmaz**. Lokal modda arama hiç çalıştırılamazsa (antivirüs/AppLocker engeli, erişim reddi) bu da `UYARI` olarak yazılır; ekranda yeşil "iz yok" görmezsiniz.

### Hangi CVE'nin izi aranıyor

| Kontrol | NemesIIS (142748) | CVE-2026-105519 |
|---|---|---|
| Yol gezinme (`../`, `%2e%2e`, çift kodlama) | ✅ | kısmen (kodlanmış karakter) |
| WinSxS, Temporary ASP.NET, App_Code yolu | ✅ | — |
| Cookieless yol segmenti (`(S(`, `(A(`, `(F(`, **`(X(`**) | ✅ | ✅ |
| Unicode tırnak (U+201C/D/E/F, U+FF02) ve `,1)` birleşimi | ✅ | — |
| Unicode satır ayırıcı (U+2028) | ✅ | — |
| Aşırı uzun istek yolu (250+ karakter) | ✅ | — |
| `WebResource.axd` isteği | — | ✅ |
| **Bilinen saldırgan IP'den gelen istek** (IIS logu `c-ip`) | ✅ | ✅ |
| machineKey / validationKey arama izi (`w3wp` altında) | ✅ | ✅ |
| Kalıcılık: zamanlanmış görev, Run, Startup, ProgramData | ✅ | ✅ |
| Defender dışlaması eklenmiş mi | ✅ | ✅ |
| `w3wp.exe` altındaki şüpheli süreçler | ✅ | ✅ |
| Web kökünde yeni/değişmiş betik dosyaları | ✅ | ✅ |
| HTTP.sys biçimsiz istek sebepleri | ✅ | ✅ |
| Temporary ASP.NET Files dizini (yeni derleme izi) | ✅ | ✅ |

Kapsam sınırı: tek kat kodlama (`%2f`, `%28`) ve karma biçimler kapsanır; **çift kodlama (`%252f`, `%2528`) kapsam dışıdır** — IIS yolu iki kez çözmediği için ASP.NET bunu cookieless saymaz. Yine de `%25` içerdiği için "çift kodlanmış nokta" kalıbına düşüp bir iz bırakır.

Cookieless kontrolü neden eklendi: Microsoft bu açığı, hazırlanmış cookieless yol ve sorgu dizilerinin IIS'in istek yolunu farklı yorumlamasına ve yetkilendirme kontrolünün atlanmasına yol açması olarak tarif ediyor. **Bazı uygulamalar cookieless oturumu meşru olarak kullanır**; bu kalıp tek başına istismar göstermez, incelenecek iz üretir.

Eklenmeyen kontrol: "girişsiz olarak korumalı sayfaya ulaşan istek" taraması. Betik hangi yolun korumalı olduğunu bilemediği için yanlış alarm üretirdi; bu analiz log üzerinde elle ya da SIEM tarafında yapılmalıdır.

### Neye bakar

| # | Kaynak | Neden |
|---|---|---|
| 1 | **HTTP.sys hata logları (HTTPERR)** | Biçimsiz istekler çoğu zaman yalnız burada görünür: HTTP.sys bunları IIS'e ulaştırmadan reddeder. Asıl sinyal istek yolu değil, sebep alanıdır (`URL`, `Verb`, `Header`, `BadRequest`…). Bu alanın belgelenmiş adı **`s-reason`**'dır; betik önce `reason`, sonra `s-reason` adını dener, böylece başlık hangi biçimde yazılmışsa okunur |
| 2 | **IIS W3C site logları** | Gerçek log yolu `IIS:\Sites` ayarından okunur. Sunucu düzeyinde **merkezi W3C loglama** açıksa merkezi klasör de taranır; **merkezi ikili** (`.ibl`) loglama, **kapalı site loglaması** ve **W3C olmayan biçim** (IIS/NCSA/Custom) nedeniyle birlikte `UYARI` yazılır, sunucu `TEMIZ` görünmez. Desenler `#Fields` başlığından bulunan **URI alanına** uygulanır — tüm satıra değil, yoksa `cs-username` alanındaki `ALAN\kullanici` yüzünden her satır eşleşirdi |
| 3 | **Temporary ASP.NET Files** | Yeni derleme dosyaları (uygulama güncellemesi de aynı izi bırakır — bilgi amaçlı) |
| 4 | **Çalışan `w3wp.exe` alt süreçleri** | `cmd`, `powershell`, `certutil` gibi bir süreç işçi altında çalışıyorsa bu güçlü bir izdir |
| 5 | **Web köklerindeki değişmiş `.aspx/.asmx/.ashx`** | Webshell izi; toplu yayın yapılmışsa tek satırda özetlenir. `_vti_<6hex>.aspx`, `w<8hex>.aspx` ve `sh.aspx` ad kalıpları ayrıca `YUKSEK` yazılır |
| 6 | **Kalıcılık izleri** | Zamanlanmış görevler, `Run`/`RunOnce` değerleri, Başlangıç klasörleri, `ProgramData` kökündeki çalıştırılabilir dosyalar, Defender dışlamaları. Yama bunları kaldırmaz; sunucu yamalandıktan sonra da çalışırlar |
| 7 | **Bilinen saldırgan IP listesi** | IIS logundaki istemci adresi (`c-ip`), yayımlanmış IOC listeleriyle karşılaştırılır. Eşleşme `YUKSEK` yazılır: bu bir tahmin değil, isim isim bilinen bir adrestir |

### Bilinen saldırgan IP listesi

Betiğin içinde **177 benzersiz adres** gömülü (son güncelleme: 15 Aralık 2026, haftalık IOC taraması). Hepsi yayımlanmış satıcı raporlarında doğrulandı; kaynağı doğrulanamayan adresler bilerek alınmadı. Paylaşımlı altyapı (Cloudflare, CDN, joker DNS hizmetleri, dosya paylaşım siteleri) satıcıların "tek başına engellemeyin" uyarısı gereği **dışarıda bırakıldı**.

| Grup | Adet | Kaynak | Nerede aranır |
|---|---|---|---|
| Saldırının geldiği adresler | 34 | noc.org "ilk 18 saat" raporu | IIS logu `c-ip` alanı — **betik arar** |
| Saldırının geldiği adresler | 20 | Rapid7 tehdit aktörü listesi (11 Ara. güncellemesi) | IIS logu `c-ip` alanı — **betik arar** |
| Tarayıcı / elle işlem kaynağı | 2 | Bitdefender teknik danışma | IIS logu `c-ip` alanı — **betik arar** |
| İstismar kaynağı | 2 | Unit 42 (Palo Alto, 13 Ara. güncellemesi) | IIS logu `c-ip` alanı — **betik arar** |
| İstismar kaynağı | 5 | Field Effect "how the campaign evolved" | IIS logu `c-ip` alanı — **betik arar** |
| İstismar kaynağı | 2 | Arctic Wolf (11 Ara. güncellemesi) | IIS logu `c-ip` alanı — **betik arar** |
| İstismar kaynağı | 5 | Acronis TRU "48 hours in" | IIS logu `c-ip` alanı — **betik arar** |
| Doğrulanmış kod çalıştırma kaynağı | 1 | watchTowr (12 Ara.) | IIS logu `c-ip` alanı — **betik arar** |
| **Loglarda aranan toplam** | **71** | | |
| Zararlı yazılım / C2 / indirme sunucuları | 108 | Arctic Wolf, Kaseya, Cisco Talos, Field Effect, Rapid7, Bitdefender, Sophos, Unit 42, Huntress, Elastic, Acronis, watchTowr | Güvenlik duvarı / proxy / DNS — **betik göremez** |

Raporda `bilinen saldirgan IP listesiyle karsilastirildi` satırı yazılır ve Örnek sütunu `71 adres, son 3 gun...` diye başlar — 177 değil. Aradaki 108 adres dışa giden bağlantı sunucularıdır; IIS logunda görünmezler, bu yüzden karşılaştırmaya girmezler. İki adres her iki listede de yer alır: `198.211.104.54` (Unit 42 onu hem istismar kaynağı hem yük sunucusu olarak veriyor) ve `167.114.187.145` (noc.org'da istismar kaynağı, Sophos'ta yük sunucusu). Bu yüzden 71 + 108 = 179 değil, 177 benzersiz adres.

**Eşleşme ne demektir:** "bu adres sunucuma geldi". Tek başına *ele geçirildi* demek değildir; deneme başarısız da olmuş olabilir. Bu yüzden eşleşme `YUKSEK` yazılır ama hüküm hâlâ elden incelemeye bağlıdır.

**Eşleşmemek ne demek değildir:** temiz olduğunuz anlamına gelmez. Listedeki adreslerin çoğu kiralık VPS'tir (AWS, Azure, Linode, DigitalOcean, Scaleway, Vultr, OVH, IBM Cloud); saldırgan adres değiştirir ve liste her gün eskir. Asıl kanıt kalıp eşleşmeleri ve süreç izleridir.

**Dışa giden bağlantılar betiğin göremediği yerdedir.** IIS günlüğü yalnız *gelen* isteği yazar. Aşağıdaki adreslerden birine **çıkan** bir bağlantı varsa bu artık deneme değil, başarılı istismar demektir; rapor bunları ekrana listeler ve güvenlik duvarı, proxy ve DNS kayıtlarında aranmasını ister:

```
1. asama stager / yuk sunuculari
149.104.111.71    /x (Bitdefender, Sophos)
149.104.111.81    /nw.exe (Sophos)
149.104.83.63     x.ps1 -> C:\Windows\Temp\b.dat (Bitdefender, Sophos)
130.94.109.54     x.ps1 -> C:\Windows\Temp\b.dat (Bitdefender, Sophos)
45.86.68.64       1.ps1, PowerShell indirmelerinin en buyuk grubu (Bitdefender, Sophos)
212.83.162.37     band.png -> C:\Users\Public\nvm.exe (Bitdefender)
132.243.175.158   FinalNimAgent.exe (:8008) (Sophos)
132.243.175.146   hh.exe (Sophos)
2.57.122.129      dl.ps1, /p/installed/<makine adi> (:9099) (Sophos)
154.66.106.155    msedge.exe -> Temp\svchost.exe (:8080) (Bitdefender, Sophos)
130.12.182.25     winhost.exe (:8080) (Bitdefender, Sophos)
104.223.123.137   file.exe sellcode yukleyici (:30004) (Bitdefender)
198.200.58.21     Weaxor install.ps1 (Sophos)

Cobalt Strike / beacon C2
38.33.137.165     isaretci C2 (:21053), stager (:30858) (Rapid7, Bitdefender)
38.33.137.163     ek stager (:3083, :8083) (Bitdefender)
38.33.137.145     ek stager (:30858, :30585) (Bitdefender)
38.33.129.162     stager (:14571) + beacon (:49052), IIS'siz SQL sunuculari (Bitdefender)
38.33.135.99      stager (:17296) + beacon (:31638), IIS'siz SQL sunuculari (Bitdefender)
192.163.172.224   notepad'e enjekte stager C2 (:36351) (Sophos)
198.211.104.54    .sorry yuk beacon'i; AYRICA gelen istek kaynagi (Unit 42, Sophos)

Fidye yazilimi C2
193.143.1.163     Weaxor sifreleyici C2 (Sophos)

Madenci yuku
180.71.194.241    (4999 / 5999 / 8889, /s) (Sophos)
45.39.198.18      XMRig kurulum betigi + madenci (Bitdefender, Sophos)
87.118.88.159     Chrome-1.exe madenci yukleyici (:8000) (Bitdefender)
64.178.113.197    jer1.exe (:666) (Sophos)

Guvenlik yazilimi kapatici
179.43.175.22     avkiller_2d.zip (Bitdefender, Sophos)

Toplu is / yapilandirma
134.255.225.217   (8082)

Cisco Talos IOC listesi
91.92.43.233      svchost.exe -> updater.exe / client.exe (:9091)

Ek yuk / indirme sunuculari (15 Ara. haftalik tarama)
38.242.137.130    netsrv.exe indirmesi (:7000) (Huntress, Sophos, Acronis)
59.96.60.100      /f betik indirmesi (:6767) (Huntress, Sophos)
45.248.9.172      cve.exe -> svc.exe (:8518) (Sophos, Field Effect)
182.255.88.100    install-1.bat (Sophos, Elastic)
162.35.108.23     runtime.png / agent.png (Sophos, Elastic)
144.208.127.163   sspicli.dll, softwareupdates.exe (Sophos, Elastic)
177.231.251.14    m25.exe (:8080) (Sophos, Elastic)
167.172.148.209   ikinci dalga yuk, 7d7f94ffc8.ps1 (Sophos, Arctic Wolf)
186.240.199.73    cfa64.exe, run.exe (Elastic)
69.48.229.90      main.exe (:443) (Elastic)
132.243.166.7     VMware.exe -> %TEMP%\v.exe (Bitdefender)
130.94.37.220     1. asama yuk dagitimi (Arctic Wolf)
194.60.201.40     1hu1.exe (:1795), indirici C2 (:4520) (watchTowr)
64.120.92.37      py2bd/install_user.ps1 (Sophos)
45.207.225.224    FujimiHelper.exe (:7443), sslip.io adinin ardindaki IP (Sophos)
149.56.17.168     asamali betik dagitimi + sonuc yukleme (:8384) (Huntress)
197.255.224.29    ayni cerceve, capability-stage.ps1 (:8384) (Sophos)
167.114.187.145   wd.ps1 yuk sunucusu; AYRICA gelen istek kaynagi (noc.org, Sophos)

C2 / ters kabuk / hirsiz
129.226.91.205    PowerShell ters kabuk, etki alani denetleyicisinde (:8081) (Huntress, Acronis, Field Effect)
193.239.166.54    nms_stage.exe C2 (:81) (Huntress)
194.36.178.241    nms_stage.exe C2, ftp upsupx3.txt (Huntress)
144.31.6.10       hirsiz (stealer) C2 (:7444) (Acronis)
172.245.80.44     nms C2 (:443) (Acronis)
38.76.210.37      WDSEnum yan yukleme C2 (:4434) (Acronis)
141.95.72.59      netsvc.exe baglantisi (:443) (Acronis)
15.235.234.199    netsvc.exe baglantisi (:443) (Acronis)

Fidye yukleyici
156.246.93.111    install.ps1, Weaxor yukleyicisi (Sophos, Field Effect)

Madenci
104.243.43.115    ozel madenci havuzu (:443) (Huntress, Acronis)
170.39.193.185    ssr/Chrome-1.exe, Chrome-2.exe (:8000) (Sophos)

Sophos telemetri indirme adresleri (IOC CSV'sindeki url satirlari)
2.59.219.38       :8151/404_1.txt
8.221.108.61      /vmtoolsd.exe
9.247.136.111     /t4.exe, /t6.exe, /t9.exe
23.95.190.126     :8767/h?c=
38.55.133.238     /, :32002/api/installer/download?sheetId=DB
38.60.235.144     :8000/systemb.exe
45.61.129.114     /o.dat
45.82.101.9       :8060/prvt2k7.exe
46.36.35.71       :8899/font.exe
64.83.17.253      :8000/nx.aspx, :8000/t.txt, :8000/t1/d.bin
64.89.161.7       /, /d/binance/s325cc7.ps1, /healthz
64.204.80.111     /VMware.exe
66.154.101.49     :40000/4ohh
70.34.206.199     :8000/w.aspx, :8000/w.sharpaspx
81.22.193.248     :8443/stage.ps1
84.32.70.155      :23457/rs_32efff721d97.exe, :23457/rs_pool_000.exe, :9443/t/p.aspx
89.39.66.235      :80/download/explorer.bat
92.44.163.16      :80/m51.exe
94.183.156.20     /miner/guard.ps1
95.179.136.140    :8080/sv1.dat
185.211.100.226   :1234/cheshi.exe
188.166.25.149    :9001/probe
198.104.107.142   :8000/SdMon.exe
208.123.119.125   :54346/sspicli.dll
217.138.201.140   :8988/swt
103.121.91.75     /w
103.142.212.35    /up.bin
103.163.66.187    /static/a8f3c2.txt
111.93.127.58     /k7fq2m_b64.txt
117.238.234.161   /healthcheck.exe
124.222.21.29     :443/swt
130.94.92.168     /test.txt, :18080/GodPotato-NET4.exe
136.244.112.248   :4444/a.txt, :4444/we3b.exe
140.235.39.236    /u
144.76.60.58      :8500/MyDQBfVEiw/caonimabi.txt
146.70.147.23     :443/download/hello_main.aspx
149.104.31.205    /_u/a7f3c9e2d1b6e40c/dll/<dosya>.src (DLL indirmesi)
149.104.78.225    :44482/dl/14f853f47839f2b6, :8888/console.exe, :8888/godpoto.exe
149.248.17.88     /files/m.exe
151.243.18.14     :8000/svchoost.exe
153.126.164.182   :443/update.exe
155.117.98.101    :2234/cve.exe
158.247.202.78    /administrators_authorized_keys
159.65.135.219    /cache/fonts.bin
185.23.253.98     /uploader.aspx
185.194.53.220    /s/i442tok9f3a2b/PrintSpoofer64.exe, :443/s/i442tok9f3a2b/PrintSpoofer64.exe, :8787/
200.125.32.102    :8080/m63.exe
203.91.76.102     :1058/h
206.238.180.72    :443/msvcp.dll, :443/msvcp140.dll, :443/sqlwriter.exe
210.1.226.5       :8000/main.exe, :8000/main.lua
221.121.2.177     :18080/l.exe
```

**15 Aralık haftalık taramasında bilerek ALINMAYANLAR.** Field Effect'in "exploit request source" dediği `192.42.116.100`, `.108`, `.143`, `.144` ve `23.129.64.180` bilinen Tor çıkış bloklarında duruyor: Tor'u binlerce kişi kullandığı için bu adreslerle eşleşme her Tor kullanıcısında `YUKSEK` yazardı. Field Effect'in `143.244.55.0/24` aralığı tek tek adres vermediği için alınmadı, çünkü karşılaştırma tam adresle yapılıyor. Sophos CSV'sinde yalnız `http://IP/` kökü olan, rol ve dosya vermeyen `52.247.250.166`, `198.38.83.6` ve `189.172.26.35` alınmadı. Yönü belirtilmeyen adresler (Sophos'un çıplak `ip` satırları, Darktrace'in 14 Aralık listesi, Arctic Wolf'un "rol belirlenmedi" dediği `186.190.215.154`) kural gereği alınmadı. Sophos CSV'si hâlâ Rapid7'nin düzelttiği `67.220.7.79` adresinin eski hâlini taşıyor; o da alınmadı.

**Listeye bilerek ALINMAYAN paylaşımlı altyapı.** Satıcılar bu adreslerin tek başına engellenmemesi gerektiğini belirtiyor ya da adresler paylaşımlı hizmetlere ait: Cloudflare anycast (`172.67.168.131`), `*.trycloudflare.com` tünelleri, Alibaba OSS CDN, AWS S3, `files.catbox.moe` ve `filebin.net` (Bitdefender: *"legitimate file-sharing service so block only this path"*), `nip.io` / `sslip.io` joker DNS adları (Bitdefender: *"wildcard DNS service so do not block the whole nip[.]io domain"* — bu adların arkasındaki çıplak IP'ler yukarıda listelidir), `169.254.169.254` bulut metadata adresi, `192.0.2.12` (contentkeeper.io web süzgecinin bıraktığı TEST-NET-1 yer tutucusu) ve watchTowr araştırma tarayıcısının `54.247.251.0/24` aralığı (noc.org da bilerek dışarıda bırakmış). Sophos ayrıca `C:\ProgramData\.k-<IP>_80\` klasör adındaki IP'nin **kurbanın kendi genel adresi** olduğunu, engellenmemesi gerektiğini belirtiyor.

**Ters proxy veya yük dengeleyici arkasındaysanız bu kontrol kördür.** IIS'in gördüğü `c-ip`, dengeleyicinin adresidir; gerçek istemci `X-Forwarded-For` başlığındadır ve IIS onu varsayılan olarak loglamaz. Böyle bir sunucuda IOC karşılaştırması yapısal olarak hiç eşleşmez — **eşleşme çıkmaması güvence değildir.** Betik bu uyarıyı her koşuda IOC özet satırının Örnek sütununa yazar. Gerçek istemciyi görmek için IIS günlük alanlarına `X-Forwarded-For` özel alanını ekleyin, ya da karşılaştırmayı dengeleyicinin kendi loglarında yapın.

**Karşılaştırma yalnız son `$gunSayisi` güne bakar** (varsayılan 3). Bilinen saldırgan IP listesi geriye dönük bir avlanma aracıdır; kampanya daha eskiyse 3 günlük pencere tam olarak aranan dönemi atlar. Geriye dönük av için `$gunSayisi` değerini geçici olarak 30-45'e çıkarıp tek sunucuda çalıştırın (süre ve boyut sınırlarını da yükseltmeniz gerekebilir).

`c-ip` alanı IIS günlük ayarlarında kapalıysa bu kontrol yapılamaz. Betik bunu `BILGI` satırı olarak yazar — `UYARI` değil, çünkü kaynak okunabilmiştir ve kalıp taraması etkilenmez; `UYARI` yazılsaydı sunucunun hükmü orantısız biçimde tümüyle `BILINMIYOR`'a dönerdi.

### Birleşik istek kuralı

Tek bir gösterge çoğu zaman meşru olabilir: uzun bir URL, çerezsiz bir oturum, bir Unicode karakter. Bu yüzden her kalıp bir **aileye** bağlıdır (`gezinme`, `yol`, `derleyici`, `cookieless`, `komut`, `uzunluk`, `ioc`) ve **aynı istekte iki ayrı aile buluşursa** kayıt `YUKSEK` olur:

```
BIRLESIK ISTEK: cookieless + yol
BIRLESIK ISTEK: derleyici + gezinme
```

Sayım aile üzerindendir, kalıp üzerinden değil — yoksa aynı ailenin iki kalıbı (`../` ve `%2e%2e`) sahte bir birleşim üretirdi. Ters eğik çizgi kalıbı gürültülü olduğu için **ailesizdir ve birleşime katılmaz**; uzun bir URL'de tek başına bir backslash görülmesi `YUKSEK` üretmez.

**Uzunluk yalnızca YOLA bakar, sorgu dizesine değil.** İstismar yolu dolguyla uzatır; meşru OData/rapor sorguları ise sorgu dizesini uzatır. İlk sürümde ikisi birlikte ölçülüyordu ve tek bir sunucuda 148 sahte bulgu üretti (12 Aralık 2026 saha koşusu).

**Zamanlanmış görevlerde Windows'un kendi görevleri ayrılır.** İşletim sisteminin görevleri `\Microsoft\` altında yaşar ve bir kısmı `C:\ProgramData\Microsoft\Windows Defender\...` çağırır; bunlar şüpheli sayılmaz. `schtasks` ile kurulan saldırgan görevleri kökte (`\`) durur. `\Microsoft\` altındaki bir görev yalnızca **adı** şüpheli kalıba uyuyorsa bildirilir. İlk sürüm her sunucuda 5 sahte bulgu üretiyordu.

**Zamanlanmış görevlerde `ProgramData`, programla argüman ayrı değerlendirilerek aranır.** Görev şu üç durumda şüpheli sayılır: çalıştırdığı program `C:\ProgramData\...` altındaysa; program bir betik ya da yükleyici aracıysa (`rundll32`, `regsvr32`, `mshta`, `wscript`, `cscript`, `msiexec`, `powershell`, `cmd` ve benzerleri) ve argümanında `ProgramData` geçiyorsa (uzantıya bakılmaz); ya da başka bir programın argümanındaki `ProgramData` yolu çalıştırılabilir bir uzantıyla bitiyorsa (`.exe`, `.dll`, `.ps1`, `.vbs`, `.js`, `.bat`, `.cmd`, `.hta`, `.wsf`, `.scr`, `.cpl`, `.ocx`, `.msi`, `.lnk` …). Sıradan bir programa yalnızca bir günlük ya da ayar dosyası yolu verilmesi bulgu değildir: Firefox'un arka plan güncelleme görevi `--MOZ_LOG_FILE C:\ProgramData\...` taşıdığı için 15 Aralık 2026 saha koşusunda sahte bulgu üretmişti. `Run` değerleri ve Defender dışlamaları ise eskisi gibi geniş kalıpla aranır; `C:\ProgramData\...` altındaki her klasör ya da yol (Microsoft'un kendi klasörü hariç) bildirilir.

**Boş HTTPERR klasörü kapsam boşluğu sayılmaz.** HTTP.sys bu klasöre yalnızca reddettiği bir istek olduğunda yazar. Klasör okunabildiyse ve son 3 günde dosya yoksa rapora `BILGI: son 3 gunde HTTP.sys hata kaydi yok` yazılır ve `EKSIK` işareti konmaz. Klasör okunamıyorsa, hata günlüğü kayıt defterinde kapalıysa (`EnableErrorLogging=0`) ya da kayıt defteri okunamıyorsa kaynak yine `UYARI` sayılır, sunucu `TEMIZ` görünmez. IIS kurulu bir sunucuda klasörde tarihten bağımsız **hiç** günlük dosyası yoksa `BILGI` satırına ayrıca "log silinmis olabilir, elle bakin" notu düşülür; bu not hükmü değiştirmez.

**Uzunluk kontrolü ön süzgeçten geçmez.** Kamuya açık istismarlardan biri ne çerezsiz segment ne WinSxS yolu taşır; yalnızca yolu dolguyla uzatır. Ön süzgecin içine konsaydı o varyant tamamen kaçırılırdı.

### IIS kurulu olmayan sunucuda

Script ilk iş olarak IIS'in kurulu olup olmadığına bakar (`W3SVC` servisi veya `inetsrv\w3wp.exe`). Kurulu değilse ekrana şunu yazar:

```
[i] Bu sunucuda IIS KURULU DEGIL (W3SVC servisi ve inetsrv\w3wp.exe yok).
    NemesIIS (CVE-2026-142748) IIS/ASP.NET uzerinden somurulur; IIS olmayan bir
    sunucu bu zafiyetin hedefi DEGILDIR.
```

Bu durumda IIS logları, web kökü ve `w3wp.exe` süreçleri **kapsam boşluğu sayılmaz** (`BILGI` olarak geçilir), çünkü yoklukları doğaldır. Aksi hâlde alan denetleyicisi gibi bir sunucuda ekran alt alta `UYARI` ile dolar ve operatör gerçek bir ölçüm eksikliği sanır.

**HTTPERR yine taranır.** HTTP.sys'i IIS dışında WinRM, WSUS, SQL Reporting gibi bileşenler de kullanır; o logda gerçek kayıt olabilir. IIS durumu raporun kendisine de `Kapsam / BILGI` satırı olarak yazılır, böylece CSV'yi sonradan okuyan "neden hiçbir şey bulunmamış" sorusunun cevabını görür.

### Seviye sözlüğü

Her CSV satırı bir **bulgu değildir**. Üç ayrı şey aynı dosyaya yazılır ve ekran bunları ayrı sayar:

| Seviye | Sayılır | Anlamı |
|---|---|---|
| `YUKSEK` | **iz** | Çalışan süreç kanıtı (işçi altında kabuk/script yorumlayıcısı) |
| `ORTA` | **iz** | Log kaydı veya değişmiş dosya — **deneme** gösterir, başarı değil |
| `DUSUK` | **iz** | Zayıf gösterge (örneğin cookieless yol: meşru kullanımı da vardır) |
| `UYARI` | **kapsam boşluğu** | Bir kaynak okunamadı, kapalı veya hiç veri üretmiyor |
| `BILGI` | **kayıt** | Bağlam notu — atlanan satır sayacı, "IIS kurulu", `vbc`/`csc` derleyicisi. **Bulgu değildir.** |

Bu ayrım olmadan ekranda `4 bulgu (0 ciddi, 0 kapsam uyarısı)` gibi, operatöre hiçbir şey söylemeyen satırlar çıkıyordu: o dördünün hepsi `BILGI` kaydı olabiliyordu.

### Ekranda ne görürsünüz

Script sayaç değil **hüküm** yazar. Hüküm tek bir yerde hesaplanır; tarama sırasındaki ilerleme satırı, sondaki özet ve CSV'nin `HUKUM` satırı aynı değeri gösterir. Sunucular ağırlık sırasıyla listelenir (önce YUKSEK, sonra ORTA, sonra kapsamı eksik olanlar):

```
=== SONUC ===
  ORNEK-WEB01          ORTA                      16 iz (Y0/O9/D7)
  ORNEK-WEB02          BILINMIYOR+EKSIK          3 kaynak okunamadi -- 'temiz' DENEMEZ
  ORNEK-DMZWEB01       DUSUK                     30 iz (Y0/O0/D30)
  ORNEK-APP01          KAPSAM DISI               IIS kurulu degil, bu zafiyetin hedefi degil
  ORNEK-WEB03          TEMIZ                     bakilan her yer temiz
```

**Seviye** sütunu tek başına doğru okunacak şekilde kurulur; parçalar `+` ile birleşir:

| Seviye | Anlamı |
|---|---|
| `YUKSEK` / `ORTA` / `DUSUK` | Bulunan izlerin **en ağırı**. `DUSUK` "temiz" demek **değildir**: düşük önemli iz bulundu (çoğunlukla tarayıcı gürültüsü). |
| `...+EKSIK` | En az bir kaynak okunamadı. Bulunan iz bu boşluğa rağmen bulundu. |
| `BILINMIYOR+EKSIK` | İz yok ama kaynak okunamadı. **Temiz denemez.** |
| `KAPSAM DISI` | IIS kurulu değil, bu zafiyetin hedefi değil. Bulgu ya da kapsam boşluğu varsa yanına eklenir (`KAPSAM DISI+ORTA`, `KAPSAM DISI+EKSIK`); gizlenmez. |
| `TEMIZ` | IIS kurulu, bakılması gereken her kaynak okundu, iz yok. |

Excel'de `*EKSIK*` süzgeci kapsamı eksik **bütün** sunucuları tek seferde getirir. Seviye metninin alfabetik sırası ağırlık sırası değildir; sıralama için CSV'deki `HUKUM` satırlarının sırasını kullanın (zaten ağırlığa göre dizilidir).

`HUKUM` satırının `Tur` alanı en ağır bulgunun türünü de yazar (örnek: `en agiri: BILINEN SALDIRGAN IP: <ip> (HTTPERR)`), yani neyin doğrulanacağı satırdan okunur. `Adet` = iz sayısı + okunamayan kaynak sayısı.

`BILINMIYOR` bilinçlidir: ölçülemeyene temiz denmez.

### Her raporun sonunda: detaylı inceleme araçları

Her sunucunun CSV'deki `HUKUM` satırında (`Ornek` alanı), sonuç ne olursa olsun, adlarıyla araç listesi yazılır: **EDR** (Microsoft Defender for Endpoint — Gelişmiş Avcılık), **Sysmon** (Event ID 1 ve 11), **Windows Güvenlik günlüğü** (4688, 4663), **SIEM** (Sentinel `W3CIISLog`), **Log Parser Studio** (IIS loglarının tam analizi), **WAF** kayıtları (Akamai / Cloudflare / Azure WAF), **Zeek / Suricata** (Corelight imzaları) ve **Qualys QID 92535** (yamanın gerçekten kurulu olduğunu doğrulamak için).

Ayrıca her raporda şu uyarı yazılır: istismar şüphesi varsa **yama tek başına yetmez**; çalınmış ASP.NET `machineKey` yamalı sunucuda da geçerli kalır, anahtarlar döndürülmelidir.

Ekranın sonunda, sonuç ne olursa olsun daha detaylı bir aramanın önerildiği bir not yazılır (EDR kayıtları, Sysmon ID 1, Security 4688, IIS loglarının tam analizi, web köklerinde dosya bütünlüğü). **Bu araç yüzeysel bir ön sorgulamadır; asıl inceleme onun yerine geçmez.**

### Dürüstlük notu

- Buradaki desenler **CVE'ye özgü imza değildir**; genel biçimsiz istek ve yol gezinme göstergeleridir. Tarayıcılar ve hatalı istemciler de üretir.
- **İz çıkması istismar edildiğiniz anlamına gelmez.**
- **İz çıkmaması güvende olduğunuz anlamına gelmez.** Loglar dönmüş, kapatılmış veya silinmiş olabilir — script bu durumları `UYARI` olarak ayrıca bildirir ve hükümde "iz yok sonucu güvence sayılmaz" der.
- Hüküm temiz çıksa bile **daha detaylı bir arama önerilir**; bu araç o incelemenin yerine geçmez.
- Süreç kontrolü **anlık görüntüdür**; milisaniye yaşayan bir kabuğu göremez. Kalıcı cevap için Sysmon (Event ID 1) veya Security 4688 kayıtlarında ebeveyni `w3wp.exe` olan süreçler aranmalıdır.

### İlk çalıştırmada doğrulayın

Script bu ortamda çalıştırılarak test edilemedi (geliştirme ortamında PowerShell yok), bu yüzden ilk çalıştırmada iki şeye bakın:

1. **IIS çalışırken** bugünün `httperr*.log` ve `u_ex*.log` dosyaları için `"log dosyasi acilamadi"` uyarısı **çıkmamalı**. Çıkıyorsa dosya paylaşım kipi sorunludur ve en taze veri taranmıyor demektir.
2. Raporda en az bir `HTTP.sys bicimsiz istek (reason=...)` satırı görmeyi bekleyin (internete açık bir sunucuda bu satırlar hemen her zaman vardır). Hiç yoksa HTTPERR tarafı okunamıyor olabilir.

### Sınırlar

- Uzak modda sunucu başına üst sınır 10 dakikadır (`$izBeklemeSn`); hedefteki log tarama bütçesi 5 dakikadır. Bu süreyi aşan sunucu `UYARI` ile "tamamlanmadı" yazılır, ölçümü kullanılmaz.
- Tek log dosyasında 50 MB, toplam taramada 5 dakika sınırı vardır; sınır aşılırsa bu `UYARI` olarak rapora yazılır.
- Ağ paylaşımındaki (UNC) web kökleri taranmaz, ayrıca bildirilir.
- Ctrl+C ile kesilirse CSV hiç yazılmaz; taramanın bitmesini beklemek gerekir.

---

## Web sitesi

<https://dotnet-zafiyetleri-2026.vercel.app>

Tanıtım sitesi **bu depoda yer almaz**; doğrudan Vercel'e yüklenir. Depo yalnız scriptleri ve bu dokümanı içerir.

Site yalnız **scriptlerin ne yaptığını** görsel olarak anlatır: tarama çıktısı, rapor ekranı, üç adım ve fail-closed ilkesi. Teknik ayrıntının tamamı — yamalı sürüm tabloları, KB bağlantıları, kurulum komutları, hata kodları, karar mantığı — **bu dokümandadır**. Sitede indirme bağlantısı yoktur; indirme bu depodan yapılır.

---

## Teşekkür

İşinize yaradıysa depoya ⭐ verebilirsiniz; başkalarının da bulmasına yardımcı olur.

## Lisans

MIT — ayrıntılar için [`LICENSE`](LICENSE) dosyasına bakın.
