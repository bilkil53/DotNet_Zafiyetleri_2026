# =====================================================================
# DotNet_0_Ana_Menu.ps1  --  YALNIZ SECIM YAPAR
# Bu dosya hicbir tarama, kurulum veya arama YAPMAZ. Tek isi dogru script'i
# calistirmaktir; boylece hangi islemin ne yaptigi dosya adindan bellidir.
# Secenekler:
#   1) DotNet_1_Tarama.ps1    -> olcer ve rapor yazar, hicbir sey degistirmez
#   2) DotNet_2_Yamalama.ps1  -> raporu okur, yamayi kurar, yeniden baslatmayi yonetir
#   3) DotNet_3_Iz_Arama.ps1  -> istismar denemesi izi arar, salt okunur
# Secilen script AYNI konsolda calisir (& ile): ekran ciktisi ve loglar tek yerde kalir.
# Surum: 2026-12-12
# =====================================================================

# --- Paylasilan kutuphane: yalniz yonetici kontrolu icin dahil edilir ---
# Kontrolun tek kopyasi DotNet_4_Ortak.ps1'dedir; her script zaten kendi kontrolunu de yapar.
$ortakYolu = Join-Path $PSScriptRoot "DotNet_4_Ortak.ps1"
if (-not (Test-Path $ortakYolu -PathType Leaf)) {
    Write-Host "[!] HATA: DotNet_4_Ortak.ps1 bulunamadi: $ortakYolu" -ForegroundColor Red
    return
}
. $ortakYolu

# --- Butun dosyalar yerinde mi? ---
# NEDEN: klasor yarim kopyalanmissa secim yapildiktan sonra sessizce hicbir sey olmaz.
# Eksik dosya BASTA ve adiyla soylenir.
$beklenen = [ordered]@{
    "DotNet_1_Tarama.ps1"   = "tarama ve rapor"
    "DotNet_2_Yamalama.ps1" = "kurulum ve yeniden baslatma"
    "DotNet_3_Iz_Arama.ps1" = "istismar izi arama"
}
$eksikDosya = @()
foreach ($ad in $beklenen.Keys) {
    if (-not (Test-Path (Join-Path $PSScriptRoot $ad) -PathType Leaf)) { $eksikDosya += $ad }
}
if ($eksikDosya.Count -gt 0) {
    Write-Host "[!] HATA: Su dosyalar eksik: $($eksikDosya -join ', ')" -ForegroundColor Red
    Write-Host "    Dort script ve DotNet_4_Ortak.ps1 ayni klasorde bulunmalidir: $PSScriptRoot" -ForegroundColor DarkGray
    return
}

# --- Yonetici kontrolu: ucu de yonetici hakki ister, bastan soylenir ---
if (-not (Test-Yonetici)) { return }

# --- Menu: gecersiz giriste tekrar sorar, bos giris cikar ---
while ($true) {
    Write-Host ""
    Write-Host "  ============================================================" -ForegroundColor Cyan
    Write-Host "   Aralik 2026 IIS zafiyetleri - islem secimi" -ForegroundColor Cyan
    Write-Host "  ============================================================" -ForegroundColor Cyan
    Write-Host "   1) Tarama           : sunuculari olcer, rapor yazar" -ForegroundColor Gray
    Write-Host "                         hicbir sey kurmaz, hicbir sunucuyu baslatmaz" -ForegroundColor DarkGray
    Write-Host "   2) Kurulum/yamalama : raporu okur, eksik yamalari kurar," -ForegroundColor Gray
    Write-Host "                         gerekirse yeniden baslatir" -ForegroundColor DarkGray
    Write-Host "   3) Iz arama         : bu sunucuda istismar denemesi izi arar" -ForegroundColor Gray
    Write-Host "                         salt okunur, hicbir sey degistirmez" -ForegroundColor DarkGray
    Write-Host "   0) Cikis" -ForegroundColor Gray
    Write-Host ""
    Write-Host "   Sira: once 1, sonra 2. Kurulum scripti 24 saatten eski raporu kabul etmez." -ForegroundColor DarkGray
    Write-Host ""
    $secim = "$(Read-Host '  Secim (1 / 2 / 3 / 0)')".Trim()

    # DIKKAT: burada switch KULLANILMAZ. PowerShell'de switch icindeki "break" ve "continue"
    # ifadeleri switch'e mi dis donguye mi ait oldugu konusunda belirsizdir; if/elseif ile
    # hangi kodun calistigi ve dongunun nasil devam ettigi tek anlamlidir.
    if ($secim -eq "0" -or $secim -eq "") {
        Write-Host "[i] Cikis yapildi." -ForegroundColor Cyan
        return
    }
    $calistirilacak = $null
    if ($secim -eq "1") { $calistirilacak = "DotNet_1_Tarama.ps1" }
    elseif ($secim -eq "2") { $calistirilacak = "DotNet_2_Yamalama.ps1" }
    elseif ($secim -eq "3") { $calistirilacak = "DotNet_3_Iz_Arama.ps1" }
    if (-not $calistirilacak) {
        Write-Host "[!] Gecersiz secim: '$secim'. 1, 2, 3 veya 0 yazin." -ForegroundColor Yellow
        continue
    }

    # Secilen script ayri bir kapsamda calisir: icindeki "return" yalnizca o scripti bitirir,
    # bu menuyu kapatmaz.
    Write-Host ""
    & (Join-Path $PSScriptRoot $calistirilacak)

    # --- Islem bitti: ayni oturumda baska bir islem yapilabilir ---
    Write-Host ""
    $tekrar = "$(Read-Host '  Baska bir islem yapmak ister misiniz? (E / bos = cikis)')".Trim()
    if ($tekrar -notmatch '^[Ee]$') { Write-Host "[i] Cikis yapildi." -ForegroundColor Cyan; return }
}
