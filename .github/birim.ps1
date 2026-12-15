# =====================================================================
# .github/birim.ps1 - DAVRANIS (birim) testleri
# Gercek Windows PowerShell 5.1 / .NET Framework 4.8 uzerinde kosar
# (kontrol.yml ve release.yml icindeki denetim-ps51 isi).
# Kodun KOPYASINI degil, betiklerdeki GERCEK satirlari cikarip sinar:
# betik degisirse test de degisen kodu sinar.
# Herhangi bir test BASARISIZ ise cikis kodu 1 -> yayin durur (fail-closed).
# Ortamin saglayamadigi durum "ATLANDI" yazilir, gecti SAYILMAZ.
# =====================================================================

$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$script:basarisiz = 0
$script:atlanan = 0

# --- Yardimci: sonucu yaz ve say ---
function Sonuc([string]$Ad, [bool]$Gecti, [string]$Ayrinti = "") {
    if ($Gecti) { Write-Host ("  [GECTI]     {0} {1}" -f $Ad, $Ayrinti) -ForegroundColor Green }
    else { Write-Host ("  [BASARISIZ] {0} {1}" -f $Ad, $Ayrinti) -ForegroundColor Red; $script:basarisiz++ }
}
function Atla([string]$Ad, [string]$Neden) {
    Write-Host ("  [ATLANDI]   {0} ({1})" -f $Ad, $Neden) -ForegroundColor Yellow; $script:atlanan++
}

# --- Yardimci: metin dosyasindan iki isaret arasini cikar ---
function Al-Aralik([string]$Metin, [string]$Bas, [string]$Son) {
    $i = $Metin.IndexOf($Bas)
    if ($i -lt 0) { throw "Isaret bulunamadi: $Bas" }
    $j = $Metin.IndexOf($Son, $i)
    if ($j -lt 0) { throw "Isaret bulunamadi: $Son" }
    return $Metin.Substring($i, $j - $i)
}

Write-Host "PowerShell $($PSVersionTable.PSVersion) / CLR $($PSVersionTable.CLRVersion)"
$izMetin = [System.IO.File]::ReadAllText((Join-Path $kok "DotNet_3_Iz_Arama.ps1"))

# =====================================================================
# 1) Test-Port445 (DotNet_4_Ortak.ps1)
# Betikteki gibi metne cevrilip [scriptblock]::Create ile kurulur:
# runspace'e tasima yolu da boylece sinanmis olur.
# =====================================================================
Write-Host "`n1) Test-Port445"
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $kok "DotNet_4_Ortak.ps1"), [ref]$null, [ref]$null)
$fn = $ast.FindAll({ param($d) $d -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $d.Name -eq 'Test-Port445' }, $true) | Select-Object -First 1
if (-not $fn) { Sonuc "Test-Port445 bulundu" $false } else {
    $govde = $fn.Body.Extent.Text
    $govde = $govde.Substring(1, $govde.Length - 2)
    Set-Item -Path function:Test-Port445 -Value ([scriptblock]::Create($govde))

    # 1a) Olmayan ad -> DNS
    $s = ""; $r = Test-Port445 -Hedef "ornek-yok-boyle-bir-ad.invalid" -ZamanAsimiMs 3000 -Sebep ([ref]$s)
    Sonuc "olmayan ad -> false + DNS sebebi" ((-not $r) -and ($s -like "DNS cozulemedi*")) "sebep='$s'"

    # 1b) Acik 445: Windows calistiricisinda SMB sunucusu dinliyor olmali
    $acik = $false
    try { $acik = [bool](Get-NetTCPConnection -State Listen -LocalPort 445 -ErrorAction Stop) } catch { }
    if ($acik) {
        $s = "x"; $r = Test-Port445 -Hedef "127.0.0.1" -ZamanAsimiMs 3000 -Sebep ([ref]$s)
        Sonuc "acik 445 -> true + bos sebep" ($r -and $s -eq "") "sebep='$s'"
    } else { Atla "acik 445" "calistiricida 445 dinlemiyor" }

    # 1c) Ulasilamayan adres -> zaman asimi ya da yol yok (hangisi oldugu aga bagli)
    $s = ""; $sure = [Diagnostics.Stopwatch]::StartNew()
    $r = Test-Port445 -Hedef "10.255.255.1" -ZamanAsimiMs 1500 -Sebep ([ref]$s)
    $sure.Stop()
    Sonuc "ulasilamayan adres -> false + sebep" ((-not $r) -and ($s -like "zaman asimi*" -or $s -like "hedefe yol yok*" -or $s -like "baglanti reddedildi*")) "sebep='$s' ($($sure.ElapsedMilliseconds) ms)"

    # 1d) -Sebep verilmeden cagri cokmemeli (eski cagri bicimi)
    $hata = $null
    try { $null = Test-Port445 -Hedef "ornek-yok-boyle-bir-ad.invalid" -ZamanAsimiMs 1000 } catch { $hata = $_ }
    Sonuc "-Sebep olmadan cagri cokmuyor" ($null -eq $hata) "$hata"
}

# =====================================================================
# 2) Zamanlanmis gorev ProgramData karari (DotNet_3_Iz_Arama.ps1, 6a)
# Kaliplar ve karar dongusu betikten aynen alinir.
# =====================================================================
Write-Host "`n2) ProgramData karari (gorevler, Run, Defender)"
. ([scriptblock]::Create((Al-Aralik $izMetin "    `$supheliYol = '" "    # 6a) Zamanlanmis gorevler")))
$karar = Al-Aralik $izMetin "            `$pdSupheli = `$false" "            # Windows'un KENDI gorevleri"
$kararBlok = [scriptblock]::Create($karar)
$env:ProgramData = 'C:\ProgramData'
$ornekler = @(
    @(0, 'Firefox log yolu',        'C:\Program Files\Mozilla Firefox\firefox.exe', '--MOZ_LOG sync --MOZ_LOG_FILE C:\ProgramData\Mozilla-1de4\updates\x\backgroundupdate.moz_log --backgroundtask backgroundupdate'),
    @(1, 'wscript + .vbs',          'C:\Windows\System32\wscript.exe', '"C:\ProgramData\OrnekBilgi\run.vbs"'),
    @(1, 'rundll32 + .dat',         'rundll32.exe', 'C:\ProgramData\x\a.dat,Start'),
    @(1, 'regsvr32 + .ocx',         'regsvr32', '/s C:\ProgramData\x\a.ocx'),
    @(1, 'msiexec + .msi',          'msiexec.exe', '/i C:\ProgramData\x\a.msi'),
    @(1, 'mshta + .html',           'C:\Windows\System32\mshta.exe', 'C:\ProgramData\x\a.html'),
    @(1, 'wmic + .dat',             'wmic.exe', 'process call create C:\ProgramData\x\a.dat'),
    @(1, 'program ProgramData',     '"C:\ProgramData\Ornek Uygulama - Arac\x.exe"', ''),
    @(1, 'program uzantisiz',       'C:\ProgramData\x\yuk', ''),
    @(1, '%ProgramData% programi',  '%ProgramData%\x\a.exe', ''),
    @(1, 'arguman tirnakli .exe',   'C:\Tools\yukleyici.exe', '"C:\ProgramData\Ornek Uygulama - Arac\x.exe" -r'),
    @(1, 'powershell + .txt',       'powershell.exe', '-w hidden -File C:\ProgramData\x\y.txt'),
    @(0, 'Microsoft Defender',      '"C:\ProgramData\Microsoft\Windows Defender\x\MpCmdRun.exe"', '-x'),
    @(0, 'a.js.txt',                'C:\Tools\uygulama.exe', 'C:\ProgramData\x\a.js.txt'),
    @(0, 'a.exe.config',            'C:\Tools\uygulama.exe', 'C:\ProgramData\x\a.exe.config'),
    @(0, 'log + baska .exe',        'C:\Tools\uygulama.exe', '--log C:\ProgramData\a\log.txt C:\Windows\x.exe'),
    @(0, 'ayar .json',              'C:\Tools\uygulama.exe', 'C:\ProgramData\c\ayar.json'),
    @(1, 'Temp programi',           'C:\Windows\Temp\x.exe', ''),
    @(1, 'AppData argumani',        'powershell.exe', '-File C:\Users\ornek\AppData\Roaming\y.ps1'),
    @(0, 'Temp2 (yanlis eslesme)',  'C:\Temp2\x.exe', '')
)
foreach ($o in $ornekler) {
    $g = [pscustomobject]@{ Actions = @([pscustomobject]@{ Execute = $o[2]; Arguments = $o[3] }) }
    $eylem = "$($o[2]) $($o[3])"
    . $kararBlok
    Sonuc ("gorev: {0} -> {1}" -f $o[1], $o[0]) ([bool]$yolSupheli -eq [bool]$o[0])
}
# Run degerleri ve Defender dislamalari GENIS kalipla kalmali (klasor dislamasi)
foreach ($d in 'C:\ProgramData\ornek-kotu', 'C:\ProgramData\ornek-kotu\') {
    Sonuc "Defender dislamasi: $d -> 1" ($d -match $supheliProgramData)
}

# =====================================================================
# 3) HTTPERR bos / eski / okunamayan klasor (DotNet_3_Iz_Arama.ps1)
# =====================================================================
Write-Host "`n3) HTTPERR klasoru"
$hBlok = [scriptblock]::Create((Al-Aralik $izMetin "    if (Test-Path `$httperrKlasor) {" "        `$tarananH = 0") + "`n    }")
$script:bulgular = @()
function Ekle-Bulgu($Kaynak, $Seviye, $Tur, $Dosya, $Adet, $Ornek) { $script:bulgular += [pscustomobject]@{ Seviye = $Seviye; Tur = $Tur; Ornek = $Ornek } }
$gunSayisi = 3; $esik = (Get-Date).AddDays(-3); $iisKurulu = $true
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("birim_" + [guid]::NewGuid().ToString("N"))
$bos = Join-Path $tmp "bos"; $eski = Join-Path $tmp "eski"; $kilitli = Join-Path $tmp "kilitli"
New-Item -ItemType Directory -Path $bos, $eski, $kilitli -Force | Out-Null
$eskiDosya = Join-Path $eski "httperr1.log"; Set-Content -Path $eskiDosya -Value "x"
(Get-Item $eskiDosya).LastWriteTime = (Get-Date).AddDays(-10)
Set-Content -Path (Join-Path $kilitli "httperr1.log") -Value "x"

function Calistir($Klasor) {
    $script:bulgular = @(); $httperrKlasor = $Klasor
    . $hBlok 6>$null
    return $script:bulgular
}
# 3a) Bos klasor + IIS kurulu -> BILGI ve "log silinmis olabilir" notu
$b = @(Calistir $bos)
Sonuc "bos klasor -> BILGI + silinme notu" ($b.Count -eq 1 -and $b[0].Seviye -eq "BILGI" -and $b[0].Ornek -like "*silinmis olabilir*") "$($b | ForEach-Object { $_.Seviye + ': ' + $_.Tur })"
# 3b) Yalniz eski log -> BILGI, silinme notu YOK
$b = @(Calistir $eski)
Sonuc "eski log -> BILGI, not yok" ($b.Count -eq 1 -and $b[0].Seviye -eq "BILGI" -and $b[0].Ornek -notlike "*silinmis*") "$($b | ForEach-Object { $_.Seviye + ': ' + $_.Tur })"
# 3c) Okunamayan klasor -> UYARI (fail-closed). Gercek erisim reddi icacls ile.
$kim = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
& icacls $kilitli /deny "${kim}:(OI)(CI)(RD)" | Out-Null
$gercektenKilitli = $false
try { [void][IO.Directory]::EnumerateFileSystemEntries($kilitli).GetEnumerator().MoveNext() } catch { $gercektenKilitli = $true }
if ($gercektenKilitli) {
    $b = @(Calistir $kilitli)
    Sonuc "okunamayan klasor -> UYARI" ($b.Count -ge 1 -and $b[0].Seviye -eq "UYARI") "$($b | ForEach-Object { $_.Seviye + ': ' + $_.Tur })"
} else { Atla "okunamayan klasor" "icacls reddi bu hesapta etkisiz" }
# Temizlik: reddi kaldir, gecici klasoru sil
& icacls $kilitli /remove:d $kim | Out-Null
Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue

# =====================================================================
# 4) IIS site log yeri (DotNet_3_Iz_Arama.ps1, 2. bolum)
# IIS'in cevaplari taklit edilir (Import-Module, Get-WebConfigurationProperty,
# IIS:\Sites). Taklitler fonksiyon icinde tanimlanir: disariya sizmaz.
# =====================================================================
Write-Host "`n4) IIS site log yeri"
$iisBlok = [scriptblock]::Create((Al-Aralik $izMetin "    # --- 2) IIS W3C site loglari ---" "    `$iisDosyaSayisi = 0"))
function Calistir-Iis($Mod, $MerkeziKlasor, $Siteler, [switch]$ModHatasi) {
    $script:bulgular = @()
    function Import-Module { }
    function Get-WebConfigurationProperty {
        param($PSPath, $Filter, $Name, $ErrorAction)
        if ($Filter -eq 'system.applicationHost/log') { if ($ModHatasi) { throw "okunamadi (test)" }; return $Mod }
        return [pscustomobject]@{ Value = $MerkeziKlasor }
    }
    function Get-ChildItem { param($Path, $ErrorAction) return $Siteler }
    $iisKurulu = $true
    . $iisBlok 6>$null
    return [pscustomobject]@{ Bulgular = $script:bulgular; Kokler = @($logKokler) }
}
function Site($Ad, $Acik, $Bicim, $Dizin) {
    [pscustomobject]@{ Name = $Ad; logFile = [pscustomobject]@{ enabled = $Acik; logFormat = $Bicim; directory = $Dizin } }
}
# 4a) Merkezi W3C: merkezi klasor log koklerine eklenir
$r = Calistir-Iis "CentralW3C" 'D:\OrnekMerkeziLog' @(Site "OrnekSite" $true "W3C" 'C:\inetpub\logs\LogFiles')
Sonuc "merkezi W3C -> merkezi klasor taraniyor" (($r.Kokler -contains 'D:\OrnekMerkeziLog') -and ($r.Bulgular | Where-Object { $_.Seviye -eq "BILGI" -and $_.Tur -like "merkezi W3C*" })) "kokler: $($r.Kokler -join '; ')"
# 4b) Site loglamasi kapali: UYARI ve klasoru eklenmez
$r = Calistir-Iis "Site" $null @(Site "OrnekKapali" $false "W3C" 'E:\OrnekKapaliLog')
Sonuc "kapali site -> UYARI, klasor eklenmez" ((@($r.Bulgular | Where-Object { $_.Seviye -eq "UYARI" -and $_.Tur -like "site loglamasi KAPALI*" }).Count -eq 1) -and -not ($r.Kokler -contains 'E:\OrnekKapaliLog'))
# 4c) W3C olmayan bicim: UYARI
$r = Calistir-Iis "Site" $null @(Site "OrnekNcsa" $true "NCSA" 'C:\inetpub\logs\LogFiles')
Sonuc "W3C olmayan bicim -> UYARI" (@($r.Bulgular | Where-Object { $_.Seviye -eq "UYARI" -and $_.Tur -like "site log bicimi W3C degil*" }).Count -eq 1)
# 4d) Merkezi ikili: UYARI
$r = Calistir-Iis "CentralBinary" $null @(Site "OrnekSite" $true "W3C" 'C:\inetpub\logs\LogFiles')
Sonuc "merkezi ikili -> UYARI" (@($r.Bulgular | Where-Object { $_.Seviye -eq "UYARI" -and $_.Tur -like "merkezi IKILI*" }).Count -eq 1)
# 4e) Log modu okunamazsa: UYARI, site klasoru yine eklenir (fail-closed + kapsam korunur)
$r = Calistir-Iis "Site" $null @(Site "OrnekSite" $true "W3C" 'F:\OrnekSiteLog') -ModHatasi
Sonuc "log modu okunamadi -> UYARI + site klasoru" ((@($r.Bulgular | Where-Object { $_.Seviye -eq "UYARI" -and $_.Tur -like "sunucu duzeyi log modu okunamadi*" }).Count -eq 1) -and ($r.Kokler -contains 'F:\OrnekSiteLog'))
# 4g) Mod .Value tasiyan nesne olarak donerse de taninir
$r = Calistir-Iis ([pscustomobject]@{ Value = "CentralW3C" }) 'D:\OrnekMerkeziLog2' @(Site "OrnekSite" $true "W3C" 'C:\inetpub\logs\LogFiles')
Sonuc "mod nesne (.Value) -> merkezi klasor" ($r.Kokler -contains 'D:\OrnekMerkeziLog2')
# 4h) Bilinmeyen mod -> UYARI
$r = Calistir-Iis "2" $null @(Site "OrnekSite" $true "W3C" 'C:\inetpub\logs\LogFiles')
Sonuc "bilinmeyen mod -> UYARI" (@($r.Bulgular | Where-Object { $_.Seviye -eq "UYARI" -and $_.Tur -like "sunucu duzeyi log modu taninmadi*" }).Count -eq 1)
# 4i) Yalniz ETW hedefi -> UYARI
$r = Calistir-Iis "Site" $null @([pscustomobject]@{ Name = "OrnekEtw"; logFile = [pscustomobject]@{ enabled = $true; logFormat = "W3C"; directory = 'C:\inetpub\logs\LogFiles'; logTargetW3C = "ETW" } })
Sonuc "yalniz ETW -> UYARI" (@($r.Bulgular | Where-Object { $_.Seviye -eq "UYARI" -and $_.Tur -like "site loglari yalniz ETW*" }).Count -eq 1)
# 4f) Normal site: hicbir UYARI yok, klasor eklenir
$r = Calistir-Iis "Site" $null @(Site "OrnekSite" $true "W3C" 'G:\OrnekNormal')
Sonuc "normal site -> uyari yok" ((@($r.Bulgular | Where-Object { $_.Seviye -eq "UYARI" }).Count -eq 0) -and ($r.Kokler -contains 'G:\OrnekNormal'))

# =====================================================================
# Sonuc: basarisiz varsa cikis 1 (yayin durur)
# =====================================================================
Write-Host ""
if ($script:basarisiz -gt 0) {
    Write-Host "BIRIM TESTLERI BASARISIZ: $($script:basarisiz) test (atlanan: $($script:atlanan))" -ForegroundColor Red
    exit 1
}
# CI'da (GitHub Actions) atlanan test de KIRMIZI: ortam bir testi saglayamiyorsa
# "gecti" sayilmaz, yayin durur. Yerel kosuda yalniz uyari verilir.
if ($script:atlanan -gt 0 -and $env:GITHUB_ACTIONS -eq 'true') {
    Write-Host "BIRIM TESTLERI EKSIK: $($script:atlanan) test atlandi; CI'da atlanan test yayini durdurur" -ForegroundColor Red
    exit 1
}
Write-Host "BIRIM TESTLERI GECTI (atlanan: $($script:atlanan))" -ForegroundColor Green
exit 0
