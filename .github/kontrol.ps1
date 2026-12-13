# =====================================================================
# kontrol.ps1  --  Yayin kapisi. Bu denetim gecmeden Release cikmaz.
#
# NEDEN AYRI DOSYA: Ayni denetim hem her push'ta (kontrol.yml) hem de
# Release yayinlanirken (release.yml) calisir. Iki yere kopyalanirsa
# biri guncellenip digeri eskir; tek kaynak olmasi icin burada durur.
#
# FAIL-CLOSED: Herhangi bir adim takilirsa cikis kodu 1 olur ve yayin
# durur. "Sanirim iyidir" diye gecilmez.
# =====================================================================

$ErrorActionPreference = "Stop"
$hataSayisi = 0

function Basarisiz($mesaj) {
    Write-Host "  [HATA] $mesaj" -ForegroundColor Red
    $script:hataSayisi++
}

# --- 1) Her betik ayrismali ------------------------------------------
# Ayrismayan betik hedef sunucuda calismaz; bu en temel kapi.
Write-Host "== 1) Sozdizimi (ayrisma) =="
foreach ($f in (Get-ChildItem -Path . -Filter "DotNet_*.ps1" | Sort-Object Name)) {
    $hatalar = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$hatalar)
    $n = @($hatalar).Count
    if ($n -gt 0) {
        Basarisiz "$($f.Name): $n ayrisma hatasi"
        @($hatalar) | Select-Object -First 3 | ForEach-Object { Write-Host "         $($_.Message)" -ForegroundColor DarkGray }
    } else {
        Write-Host "  [OK] $($f.Name)" -ForegroundColor Green
    }
}

# --- 2) Gomulu hedef govdesi AYRI ayrismali --------------------------
# DotNet_3_Iz_Arama.ps1 icindeki here-string hedef sunucuda calisan
# ASIL koddur. Disi ayrissa bile ici bozuk olabilir; ayrica sinanir.
Write-Host "== 2) Gomulu hedef govdesi =="
$ham = Get-Content "DotNet_3_Iz_Arama.ps1" -Raw
$bas = $ham.IndexOf("@'")
$son = $ham.IndexOf("`n'@", $bas)
if ($bas -lt 0 -or $son -lt 0) {
    Basarisiz "gomulu govde sinirlari bulunamadi (@' ... '@)"
} else {
    $govde = $ham.Substring($bas + 2, $son - $bas - 2)
    $h2 = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($govde, [ref]$null, [ref]$h2)
    $n2 = @($h2).Count
    if ($n2 -gt 0) {
        Basarisiz "gomulu govde: $n2 ayrisma hatasi"
        @($h2) | Select-Object -First 3 | ForEach-Object { Write-Host "         $($_.Message)" -ForegroundColor DarkGray }
    } else {
        Write-Host "  [OK] $(($govde -split "`n").Count) satir, 0 hata" -ForegroundColor Green
    }
}

# --- 3) Saf ASCII ve BOM yok -----------------------------------------
# Hedef sunucularda PowerShell 5.1 var; Turkce karakter ve BOM, uzak
# modda gonderilen govdeyi bozuyor. Yorumlarda bile olmamali.
Write-Host "== 3) ASCII / BOM =="
foreach ($f in (Get-ChildItem -Path . -Filter "*.ps1" -Recurse | Sort-Object Name)) {
    $bayt = [System.IO.File]::ReadAllBytes($f.FullName)
    $disi = @($bayt | Where-Object { $_ -gt 127 }).Count
    $bom  = ($bayt.Length -ge 3 -and $bayt[0] -eq 0xEF -and $bayt[1] -eq 0xBB -and $bayt[2] -eq 0xBF)
    if ($disi -gt 0) { Basarisiz "$($f.Name): $disi ASCII disi bayt" }
    if ($bom)        { Basarisiz "$($f.Name): BOM var" }
}
if ($hataSayisi -eq 0) { Write-Host "  [OK] tum .ps1 dosyalari temiz" -ForegroundColor Green }

# --- 4) IOC listesi tutarli mi ---------------------------------------
# Adres listesi elle duzenleniyor; bicimi bozuk IP (orn. 300.1.1.1)
# sessizce girerse tarama yanlis calisir. TEKRAR denetlenmez: ayni adres
# hem IOC listesinde hem aciklama metninde bilerek gecebilir.
Write-Host "== 4) IOC adres listesi =="
$ipler = [regex]::Matches($ham, '\b(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})\b') |
         ForEach-Object { $_.Groups[1].Value }
$gecersiz = @($ipler | Where-Object { ($_ -split '\.' | Where-Object { [int]$_ -gt 255 }).Count -gt 0 })
if ($gecersiz.Count -gt 0) { Basarisiz "gecersiz IP: $($gecersiz -join ', ')" }
else { Write-Host "  [OK] $($ipler.Count) IP bicimsel olarak gecerli" -ForegroundColor Green }

# --- 5) PowerShell 5.1 uyumu ------------------------------------------
# NEDEN: bu kapi ubuntu uzerinde PowerShell 7 ile calisir. PS7'nin
# ayristiricisi 7'ye ozgu sozdizimini (??, ?., ternary, && ||,
# ForEach-Object -Parallel) HATASIZ kabul eder; boyle bir kod kapidan
# gecer ama hedef PS 5.1'de HIC calismaz (2. tur denetim, K-1).
# AST'de bu dugumler aranir. Tur adlari METIN olarak karsilastirilir:
# bu dosya Windows PowerShell 5.1'de de calisir ve orada o turler yoktur.
Write-Host "== 5) PowerShell 5.1 uyumu =="
function Bul-Ps7Sozdizimi($ast, [string]$etiket) {
    $bulunan = $ast.FindAll({
        param($d)
        $tip = $d.GetType().Name
        if ($tip -eq 'TernaryExpressionAst' -or $tip -eq 'PipelineChainAst') { return $true }
        if ($tip -eq 'BinaryExpressionAst' -and "$($d.Operator)" -eq 'QuestionQuestion') { return $true }
        if ($tip -eq 'AssignmentStatementAst' -and "$($d.Operator)" -eq 'QuestionQuestionEquals') { return $true }
        $nk = $d.PSObject.Properties['NullConditional']
        if ($nk -and $nk.Value) { return $true }
        if ($tip -eq 'CommandAst') {
            $ad = $d.GetCommandName()
            if ($ad -in @('ForEach-Object', '%', 'foreach')) {
                foreach ($e in $d.CommandElements) {
                    if ($e.GetType().Name -eq 'CommandParameterAst' -and $e.ParameterName -like 'Par*') { return $true }
                }
            }
        }
        return $false
    }, $true)
    foreach ($b in @($bulunan)) {
        Basarisiz ("{0}: satir {1}: PS 5.1'de calismaz -> {2}" -f $etiket, $b.Extent.StartLineNumber, $b.Extent.Text)
    }
    return @($bulunan).Count
}
$ps7Toplam = 0
foreach ($f in (Get-ChildItem -Path . -Filter "DotNet_*.ps1" | Sort-Object Name)) {
    $a = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
    $ps7Toplam += Bul-Ps7Sozdizimi $a $f.Name
}
if ($govde) {
    $ag = [System.Management.Automation.Language.Parser]::ParseInput($govde, [ref]$null, [ref]$null)
    $ps7Toplam += Bul-Ps7Sozdizimi $ag "gomulu govde"
}
if ($ps7Toplam -eq 0) { Write-Host "  [OK] PS 7'ye ozgu sozdizimi yok" -ForegroundColor Green }

# --- Sonuc ------------------------------------------------------------
Write-Host ""
if ($hataSayisi -gt 0) {
    Write-Host "DENETIM BASARISIZ: $hataSayisi hata. Yayin DURDURULDU." -ForegroundColor Red
    exit 1
}
Write-Host "DENETIM TEMIZ." -ForegroundColor Green
exit 0
