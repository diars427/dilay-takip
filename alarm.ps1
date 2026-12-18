param([string]$Test = "", [switch]$Sessiz)
# ============ POLIFAZIK ALARM (uygulama penceresi) ============
# Muzikler alarm.ps1 ile ayni yerdeki "muzik" klasorunde:
#   muzik\mj\*.mp3  -> Michael Jackson. Dosya adina gore SIRAYLA calar (Bad -> Beat It -> ...), kaldigi yerden devam eder
#   muzik\delta.mp3 -> NP Hazirlik sirasinda Delta dalgalari (varsayilan KAPALI; pencereden ac)
#   diger .wav'lar  -> kisa bildirim sesleri
# MJ CALAR: (1) Core/Recovery uykusundan uyaninca  (2) her pomodoro'dan 1 dk once
# Hangi bildirimde SES calacagi pencerede secilir (ayarlar.json'a kaydedilir).
# POMODORO PLANI: "Pomodoro plani" dugmesi -> pomodoronun alt gorevleri (10-10-10-10-5 gibi) + tik (plan.json).
# HAFTALIK TAKIP (pomodoroya tikla -> plan acilir, orada Tamamlandi tusu; kutuda Planlandi/Planlanmadi yazar): "Haftalik takip" dugmesi -> pomodoro tikleri, verim %, notlar (takip.json'a kaydedilir).

# ---------------- AYARLAR ----------------
$MjSes       = 1.0    # 0.0 - 1.0  (Windows ana sesi de etkiler)
$DeltaSes    = 0.8
$DigerSes    = 0.5    # core/nap/pomodoro vb. kisa sesler
$UyanisIptal = @()    # ornek: @("Saturday 06:00")  -> o saatteki uyanista MJ calmaz
$TakipBaslangic = "2026-11-30"   # haftalik takip bu haftadan baslar (30 Kasim oncesi veriler silindi)
$ProgramBaslangic = "2026-11-30" # PROGRAM bu gun baslar (30 Kasim Pazartesi): hedef, verim ve hafta numarasi buradan itibaren sayilir
$SinavTYT = "2027-06-19"          # TYT (Cumartesi). Takip bu tarihe kadar olan haftalari kapsar
$SinavAYT = "2027-06-20"          # AYT (Pazar)
$IsinmaHedef = @{ }   # alisma haftasi: o gun kac pomodoro yapilacak, SONDAN sayilir (3 = 10-11-12, 6 = 7..12, 9 = 4..12). Onceki pomodorolar ve o ana kadarki alarmlar calmaz, verime sayilmaz
$PlanOtomatikAc = $false         # true: Program Oryantasyon basladiginda "Pomodoro plani" penceresi kendiliginden acilir
$AlarmBaslangicTarihi = ""       # ornek "2026-10-19": bu tarihe kadar ALARM CALMAZ (bos = alarmlar hemen/her zaman calisir)
$VarsayilanSessiz = @("N", "H", "E", "EG", "ED")   # pencerede secilmemis turlerde SES CALMAZ, sadece bildirim gelir (E = TYT Deneme, EG = Evden Gidis, ED = Eve Donus)
# ---- ILAC TAKIBI: her gun ayni saatte Michael Jackson ile calar. Saati/adi buradan degistirebilirsin ----
$Ilaclar = @(
  [pscustomobject]@{ Id = "attex";    Saat = "03:05"; Ad = "Attex 40 mg" },
  [pscustomobject]@{ Id = "ritalin";  Saat = "14:10"; Ad = "Ritalin" },
  [pscustomobject]@{ Id = "selectra"; Saat = "20:45"; Ad = "Selectra + Abilify" }   # ikisi birlikte aksam (Abilify 12:00'dan buraya alindi)
)
# 30 Kasim 2026 Pazartesiden itibaren her gun (Pazar dahil) 03:00 kalkis, 21:00 yatis (03:15 ilk pomodoro)
$IlacYeniSaat = @{ attex = "03:05"; ritalin = "14:10"; selectra = "20:45" }
$IlacYeniBas = ([datetime]"2026-11-30").Date
function IlacSaatMetin($il) { if ($IlacYeniSaat.ContainsKey($il.Id)) { return $IlacYeniSaat[$il.Id] }; return $il.Saat }
function IlacSaat($il, $tarih) { if ($tarih.Date -ge $IlacYeniBas -and $IlacYeniSaat.ContainsKey($il.Id)) { return $IlacYeniSaat[$il.Id] }; return $il.Saat }
$SuSaatleri = @("04:00", "08:30", "13:00", "17:30")   # SU: gunde 1 L = 4 bardak (250 ml). Bu saatlerde o ana kadarki bardak icilmediyse alarm calar
$SuHedefBardak = 4
$IlacTekrarDk = 15       # "Ictim" demezsen kac dakikada bir tekrar hatirlatsin
$IlacTekrarSayisi = 2    # en fazla kac kez tekrar hatirlatsin (0 = hic tekrar etme)
# ---- Kutu / gun kapatirken listede onerilen adlar (istedigin adi de yazabilirsin) ----
$KutuAdlari = @("Koçluk", "Psikiyatri", "Randevu", "Ders")
$GunAdlari = @("Tatil", "Hasta", "İzin", "Dinlenme")
# ---- Serbest mola (1 saat) icin sag tikta cikan secenekler ----
$SerbestAdlari = @("Duş", "Kıyafet", "Makyaj", "Cilt bakımı", "Yürüyüş", "Veteriner", "Psikiyatri", "YouTube", "Yemek", "Spor", "Kitap okuma", "Hobi")
# -----------------------------------------

$MuzikKlasor  = Join-Path $PSScriptRoot "muzik"
$MjKlasor     = Join-Path $MuzikKlasor "mj"
$LogDosya     = Join-Path $PSScriptRoot "alarm.log"
$DurumDosya   = Join-Path $PSScriptRoot "mj_sira.txt"     # siradaki sarki numarasi
$AyarDosya    = Join-Path $PSScriptRoot "ayarlar.json"    # hangi bildirimde ses calsin
$DurdurBayrak = Join-Path $PSScriptRoot "durdur.flag"     # DURDUR.vbs birakir, alarm kendini kapatir
$GosterBayrak = Join-Path $PSScriptRoot "goster.flag"     # ALARM.vbs birakir, pencere one gelir
$AtlananDosya = Join-Path $PSScriptRoot "atlanan.txt"     # tek seferlik atlanan olaylar
if ((Test-Path $LogDosya) -and ((Get-Item $LogDosya).Length -gt 200KB)) { Remove-Item $LogDosya -Force -ErrorAction SilentlyContinue }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, PresentationCore, WindowsBase
$IkonDosya = Join-Path $PSScriptRoot "polifazik.ico"
$script:ikonBuyuk = $null
$script:ikonKucuk = $null
if (Test-Path -LiteralPath $IkonDosya) {
  try {
    $script:ikonBuyuk = New-Object System.Drawing.Icon($IkonDosya, 32, 32)
    $script:ikonKucuk = New-Object System.Drawing.Icon($IkonDosya, 16, 16)
  } catch { }
}

function Log($m) {
  try { Add-Content -Path $LogDosya -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $m) -Encoding UTF8 } catch {}
}

# Tur: Baslik, Mesaj, MuzikDosyasi, Dongu(1=sonraki olaya kadar dongu, 0=20 sn)
$Turler = @{
  "C"   = @("Core Uyku",            "Core uyku vakti. Telefonu bırak, uyu.",                 "core",        0)
  "N"   = @("Nap",                  "Nap başlıyor. Alarm kuruldu, rahatça uyu.",             "nap",         0)
  "R"   = @("Recovery Nap",         "Recovery Nap vakti. 3 saat dinlen.",                    "recovery",    0)
  "H"   = @("Uykuya hazırlık + diş", "Uykuya hazırlık + diş (15 dk): ışıkları kıs, hazırlan.", "delta", 1)
  "O"   = @("Program Oryantasyon",  "Uyandın. Su iç, yüzünü yıka, programa dön.",            "oryantasyon", 0)
  "P1"  = @("Pomodoro",             "Pomodoro başladı: 45 dk ders, odaklan.",                "pomodoro1",   0)
  "P2"  = @("Pomodoro",             "Pomodoro başladı: 45 dk ders.",                         "pomodoro2",   0)
  "P3"  = @("Pomodoro",             "Pomodoro başladı: 45 dk ders.",                         "pomodoro3",   0)
  "PRE" = @("Pomodoro yaklaşıyor",  "1 dk sonra pomodoro başlıyor. Hazırlan.",               "",            0)
  "M"   = @("Mola",                 "15 dk mola. Kalk, esne, su iç.",                        "mola",        0)
  "S"   = @("Serbest Mola",         "@ dk serbest zaman. Programlama vakti!",                "programlama", 0)
  "D"   = @("Meditasyon",           "Meditasyon vakti: @ dk.",                               "meditasyon",  1)
  "U"   = @("Uyanık / Serbest",     "Serbest zaman.",                                        "serbest",     0)
  "E"   = @("TYT Deneme",           "TYT Deneme başlıyor. Hazırsan başla.",                  "disari",      0)
  "HZ"  = @("Hazırlık",             "Hazırlık (1 saat): eşyalarını topla, hazırlan.",       "hazirlik",      0)
  "EG"  = @("Evden Gidiş",          "Evden çıkma vakti.",                                    "disari",      0)
  "ED"  = @("Eve Dönüş",            "Eve dönüş vakti.",                                      "disari",      0)
  "Y"   = @("Yemek",                "Yemek vakti: @ dk. Hazırla, ye.",                       "mola",        0)
  "K"   = @("Koçluk",               "Koçluk vakti.",                                         "disari",      0)
  "YT"  = @("Yatağını topla",       "Yatağını topla (5 dk).",                                "oryantasyon", 0)
  "YY"  = @("Yüzünü yıka",          "Yüzünü yıka (10 dk).",                                  "mola",        0)
  "VP"  = @("Video promptu",        "Video promptunu gir (MicroDrama, 5 dk).",               "programlama", 0)
  "CB"  = @("Cilt bakımı + diş",    "Cilt bakımı + diş (15 dk).",                            "mola",        0)
  "KH"  = @("Kahvaltı",             "Kahvaltı vakti (15 dk).",                               "mola",        0)
  "KO"  = @("MicroDrama",           "MicroDrama (06:00-07:15, 75 dk).",                      "serbest",     0)
  "AM"  = @("Ayran: mama ve su",    "Ayran'a mama ve su ver (15 dk).",                       "mola",        0)
  "AT"  = @("Ayran'ı tara",         "Ayran'ı tara (15 dk).",                                 "mola",        0)
  "KT"  = @("Kitap okuma",          "Kitap okuma (30 dk).",                                  "serbest",     0)
  "VK"  = @("Vokal dersi",          "Cheryl Porter vokal dersi (45 dk).",                    "programlama", 0)
  "AG"  = @("Ayran: göz/kulak",     "Ayran'ın gözü / kulağı, malt + vitamin (15 dk).",       "mola",        0)
  "AK"  = @("Ayran: kum",           "Ayran'ın kumunu değiştir (15 dk).",                     "mola",        0)
  "TM"  = @("Temizlik",             "Temizlik (45 dk).",                                     "mola",        0)
  "YV"  = @("YouTube öğretici",     "YouTube öğretici video (30 dk).",                       "programlama", 0)
  "KM"  = @("Kahve molası",         "Kahve molası (15 dk).",                                 "mola",        0)
  "YG"  = @("Yoga",                 "Yoga (30 dk).",                                         "serbest",     0)
  "DS"  = @("Duş",                  "Duş (30 dk).",                                          "mola",        0)
  "CA"  = @("Cilt bakımı",          "Cilt bakımı (15 dk).",                                  "mola",        0)
  "MK"  = @("Makyaj",               "Makyaj (15 dk).",                                       "mola",        0)
  "GD"  = @("Giyinme",              "Giyinme (15 dk).",                                      "mola",        0)
  "SR"  = @("Sabah rutini",         "Sabah rutini (1 saat).",                                "hazirlik",    0)
  "YL"  = @("Yol",                  "Yol vakti.",                                            "disari",      0)
}

# Pencerede "ses calsin / sadece bildirim" secilebilen turler
$AyarListesi = @(
  [pscustomobject]@{ K = "IL";     Ad = "İlaç hatırlatma (MJ)" },
  [pscustomobject]@{ K = "SU";     Ad = "Su hatırlatma (04:00 · 08:30 · 13:00 · 17:30)" },
  [pscustomobject]@{ K = "GR";     Ad = "Rutin / yapacaklarım (MJ)" },
  [pscustomobject]@{ K = "UYANIS"; Ad = "Uyanış: Core uykudan sonra (MJ)" },
  [pscustomobject]@{ K = "PRE";    Ad = "Pomodoro'dan 1 dk önce (MJ)" },
  [pscustomobject]@{ K = "P";      Ad = "Pomodoro başlangıcı" },
  [pscustomobject]@{ K = "M";      Ad = "Mola" },
  [pscustomobject]@{ K = "S";      Ad = "Serbest mola / programlama" },
  [pscustomobject]@{ K = "D";      Ad = "Meditasyon" },
  [pscustomobject]@{ K = "O";      Ad = "Program Oryantasyon" },
  [pscustomobject]@{ K = "C";      Ad = "Core uyku başlangıcı" },
  [pscustomobject]@{ K = "U";      Ad = "Uyanık / Serbest" }
)

$GunTR = @{ Monday = "Pazartesi"; Tuesday = "Salı"; Wednesday = "Çarşamba"; Thursday = "Perşembe"; Friday = "Cuma"; Saturday = "Cumartesi"; Sunday = "Pazar" }

# Her blok icin "su an ne yapmalisin" metni
$YapilacakMetin = @{
  "C" = "Core uyku: uyu"; "N" = "Nap: uyu"; "R" = "Recovery nap: uyu"
  "H" = "Uykuya hazırlık + diş (15 dk)"; "O" = "Uyandın: su iç, yüzünü yıka, programa dön"
  "P" = "Ders çalış (45 dk), odaklan"; "M" = "Mola: kalk, esne, su iç"
  "S" = "Serbest zaman: programlama"; "D" = "Meditasyon yap"; "U" = "Serbest zaman"
  "E" = "TYT Deneme çöz"; "K" = "Koçluk görüşmesi"; "YL" = "Yoldasın"; "SR" = "Sabah rutini"; "KO" = "MicroDrama (75 dk)"; "KT" = "Kitap okuma (30 dk)"; "VK" = "Cheryl Porter vokal dersi (45 dk)"; "TM" = "Temizlik (45 dk)"; "YV" = "YouTube öğretici video (30 dk)"; "YG" = "Yoga (30 dk)"; "DS" = "Duş (30 dk)"; "KM" = "Kahve molası (15 dk)"; "KH" = "Kahvaltı (15 dk)"
  "YT" = "Yatağını topla (5 dk)"; "YY" = "Yüzünü yıka (10 dk)"; "CB" = "Cilt bakımı + diş (15 dk)"; "AM" = "Ayran: mama ve su (15 dk)"; "AT" = "Ayran'ı tara (15 dk)"; "CA" = "Cilt bakımı (15 dk)"; "MK" = "Makyaj (15 dk)"; "GD" = "Giyinme (15 dk)"; "AG" = "Ayran: göz/kulak + vitamin (15 dk)"; "AK" = "Ayran: kum (15 dk)"
  "HZ" = "Sınava hazırlan"; "EG" = "Evden yola çık"; "ED" = "Eve dön"; "Y" = "Yemek ye"
}

# Gun -> "SS:DD=Tur[:etiket]" listesi (23 Kasim 2026 kagit program: her gun 12 pomodoro)
# PRE = pomodoro'dan 1 dk once (MJ baslar). Etiket = pomodoro numarasi / serbest mola suresi
$Program = @{
 "Friday"     = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D:30 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=YG 11:00=DS 11:30=CA 11:45=GD 12:00=MK 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=VK 15:45=KT 16:15=D:30 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=TM 20:15=YV 20:45=H 21:00=C"
 "Saturday"   = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D:30 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=YG 11:00=DS 11:30=CA 11:45=GD 12:00=MK 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=VK 15:45=KT 16:15=D:30 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=TM 20:15=YV 20:45=H 21:00=C"
 "Sunday"     = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D:30 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=YG 11:00=DS 11:30=CA 11:45=GD 12:00=MK 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=VK 15:45=KT 16:15=D:30 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=TM 20:15=YV 20:45=H 21:00=C"
 "Monday"     = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D:30 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=YG 11:00=DS 11:30=CA 11:45=GD 12:00=MK 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=VK 15:45=KT 16:15=D:30 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=TM 20:15=YV 20:45=H 21:00=C"
 "Tuesday"    = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D:30 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=YG 11:00=DS 11:30=CA 11:45=GD 12:00=MK 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=VK 15:45=KT 16:15=D:30 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=TM 20:15=YV 20:45=H 21:00=C"
 "Wednesday"  = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D:30 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=YG 11:00=DS 11:30=CA 11:45=GD 12:00=MK 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=VK 15:45=KT 16:15=D:30 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=TM 20:15=YV 20:45=H 21:00=C"
 "Thursday"   = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D:30 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=YG 11:00=DS 11:30=CA 11:45=GD 12:00=MK 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=VK 15:45=KT 16:15=D:30 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=TM 20:15=YV 20:45=H 21:00=C"
}

# ---- Programi ayristir + "Core/Recovery'den sonraki olay = UYANIS" noktalarini bul ----
$SiraGun = @("Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday")
# 30 Kasim 2026 Pazartesiden itibaren her gun (Pazar dahil) 00:00 kalkis / 18:00 yatis (yukaridaki $Program). 18-29 Kasim arasi bu eski hal gecerli:
$ProgramOnceki = "03:00=YT 03:05=YY 03:14=PRE:1 03:15=P1:1 04:00=CB 04:14=PRE:2 04:15=P2:2 05:00=KH 05:14=PRE:3 05:15=P3:3 06:00=KO 07:15=D 07:44=PRE:4 07:45=P1:4 08:30=AM 08:44=PRE:5 08:45=P2:5 09:30=AT 09:44=PRE:6 09:45=P3:6 10:30=KT 11:00=VK 11:45=D 12:14=PRE:7 12:15=P1:7 13:00=AG 13:14=PRE:8 13:15=P2:8 14:00=AK 14:14=PRE:9 14:15=P3:9 15:00=TM 15:45=YV 16:15=D 16:44=PRE:10 16:45=P1:10 17:30=KM 17:44=PRE:11 17:45=P2:11 18:30=Y:15 18:44=PRE:12 18:45=P3:12 19:30=YG 20:00=DS 20:30=CA 20:45=GD 21:00=C"
$Prog3Bas = ([datetime]"2026-11-30").Date
$Giris = @{}
foreach ($g in $SiraGun) {
  $l = New-Object System.Collections.ArrayList
  foreach ($s in $Program[$g].Split(" ")) {
    if ($s -eq "") { continue }
    $p  = $s.Split("=")
    $ke = $p[1].Split(":")
    $et = ""
    if ($ke.Count -gt 1) { $et = $ke[1] }
    [void]$l.Add([pscustomobject]@{ Saat = $p[0]; Kod = $ke[0]; Etiket = $et; PomNo = 0 })
  }
  $Giris[$g] = $l
}
# her olaya "son baslayan pomodoro no" bilgisi (mola hangi pomodoronun arkasindan geliyor)
$carry = 0
foreach ($pass in 1, 2) {
  foreach ($g in $SiraGun) {
    foreach ($e in $Giris[$g]) {
      if ($e.Kod -like "P?") { $carry = [int]$e.Etiket }
      if ($pass -eq 2) { $e.PomNo = $carry }
    }
  }
}
# ---- PROGRAM DEGISIKLIGI: $YeniProgramBas tarihinden ONCEKI gunlerde eski program gecerli ----
$YeniProgramBas = "2026-11-18"
$ProgramEskiGun = "03:00=O 03:14=PRE:1 03:15=P1:1 04:00=M 04:14=PRE:2 04:15=P2:2 05:00=M 05:14=PRE:3 05:15=P3:3 06:00=S:60 07:00=D 07:30=O 07:44=PRE:4 07:45=P1:4 08:30=M 08:44=PRE:5 08:45=P2:5 09:30=M 09:44=PRE:6 09:45=P3:6 10:30=S:60 11:30=D 12:00=O 12:14=PRE:7 12:15=P1:7 13:00=M 13:14=PRE:8 13:15=P2:8 14:00=M 14:14=PRE:9 14:15=P3:9 15:00=S:60 16:00=D 16:30=O 16:44=PRE:10 16:45=P1:10 17:30=M 17:44=PRE:11 17:45=P2:11 18:30=M 18:44=PRE:12 18:45=P3:12 19:30=S:60 20:30=D 21:00=C"
$GirisEski = @{}
foreach ($g in $SiraGun) {
  $l = New-Object System.Collections.ArrayList
  foreach ($s in $ProgramEskiGun.Split(" ")) {
    if ($s -eq "") { continue }
    $p = $s.Split("="); $ke = $p[1].Split(":"); $et = ""
    if ($ke.Count -gt 1) { $et = $ke[1] }
    [void]$l.Add([pscustomobject]@{ Saat = $p[0]; Kod = $ke[0]; Etiket = $et; PomNo = 0 })
  }
  $GirisEski[$g] = $l
}
$carry = 0
foreach ($pass in 1, 2) { foreach ($g in $SiraGun) { foreach ($e in $GirisEski[$g]) { if ($e.Kod -like "P?") { $carry = [int]$e.Etiket }; if ($pass -eq 2) { $e.PomNo = $carry } } } }
$script:yeniProgBas = ([datetime]$YeniProgramBas).Date
function YeniProgramMi($tarih) { return ($tarih.Date -ge $script:yeniProgBas) }
$GirisOnceki = @{}
foreach ($g in $SiraGun) {
  $l = New-Object System.Collections.ArrayList
  foreach ($s in $ProgramOnceki.Split(" ")) { if ($s -eq "") { continue }; $p = $s.Split("="); $ke = $p[1].Split(":"); $et = ""; if ($ke.Count -gt 1) { $et = $ke[1] }; [void]$l.Add([pscustomobject]@{ Saat = $p[0]; Kod = $ke[0]; Etiket = $et; PomNo = 0 }) }
  $GirisOnceki[$g] = $l
}
$carry = 0
foreach ($pass in 1, 2) { foreach ($g in $SiraGun) { foreach ($e in $GirisOnceki[$g]) { if ($e.Kod -like "P?") { $carry = [int]$e.Etiket }; if ($pass -eq 2) { $e.PomNo = $carry } } } }
function GirisGun($tarih) { $gk = $tarih.DayOfWeek.ToString(); if ($tarih.Date -ge $Prog3Bas) { return $Giris[$gk] }; if (YeniProgramMi $tarih) { return $GirisOnceki[$gk] }; return $GirisEski[$gk] }
# o gunun pomodoro baslangici (dakika), yoksa -1
function PomBasDk($tarih, $no) {
  foreach ($e in (GirisGun $tarih)) { if ($e.Kod -like "P?" -and [int]$e.Etiket -eq [int]$no) { $sp = $e.Saat.Split(":"); return ([int]$sp[0] * 60 + [int]$sp[1]) } }
  return -1
}
function SbSaatGun($tarih) { $l = @(); foreach ($e in (GirisGun $tarih)) { if ($e.Kod -eq "S") { $l += $e.Saat } }; return ,$l }
$Uyanis = @{}
for ($i = 0; $i -lt 7; $i++) {
  $g = $SiraGun[$i]
  $oncekiGunListe = $Giris[$SiraGun[($i + 6) % 7]]
  $oncekiKod = ""
  for ($j = $oncekiGunListe.Count - 1; $j -ge 0; $j--) {
    if ($oncekiGunListe[$j].Kod -ne "PRE") { $oncekiKod = $oncekiGunListe[$j].Kod; break }
  }
  foreach ($e in $Giris[$g]) {
    if ($e.Kod -eq "PRE") { continue }
    if (($oncekiKod -eq "C" -or $oncekiKod -eq "R") -and $e.Kod -ne "C" -and $e.Kod -ne "R") { $Uyanis["$g $($e.Saat)"] = $true }
    $oncekiKod = $e.Kod
  }
}
foreach ($k in $UyanisIptal) { $Uyanis.Remove($k) }
$script:alarmBaslangicGun = $null
if ($AlarmBaslangicTarihi -ne "") { try { $script:alarmBaslangicGun = ([datetime]$AlarmBaslangicTarihi).Date } catch { } }

# ---- Gunluk pomodoro hedefi / alisma haftasi ----
function GunMax($tarih) {
  $m = 12
  return $m
}
function GunHedef($tarih) {
  $n = 0
  $m = GunMax $tarih
  for ($no = 1; $no -le $m; $no++) { if (PomAktif $tarih $no) { $n++ } }
  return $n
}
# alisma gunlerinde ilk yapilacak pomodoro no (normal gun = 1; hedef 3 ise 10, 6 ise 7 ...)
function IsinmaIlk($tarih) {
  $k = $tarih.ToString("yyyy-MM-dd")
  if (-not $IsinmaHedef.ContainsKey($k)) { return 1 }
  $m = GunMax $tarih
  $h = [math]::Min($m, [int]$IsinmaHedef[$k])
  return ($m - $h + 1)
}
# bu pomodoro o gun yapilacaklar arasinda mi?
$script:programBas = ([datetime]$ProgramBaslangic).Date
function PomAktif($tarih, $no) {
  if ($tarih.Date -lt $script:programBas) { return $false }   # program baslangicindan onceki gunler hedefe / verime sayilmaz
  $dk = $tarih.ToString("yyyy-MM-dd")
  if ($script:KutuOzel.ContainsKey($dk + "|G")) { return $false }
  if (GunSilindiMi $tarih) { return $false }
  if ($script:KutuOzel.ContainsKey($dk + "|" + [int]$no)) { return $false }
  return (([int]$no -ge (IsinmaIlk $tarih)) -and ([int]$no -le (GunMax $tarih)))
}
# alisma gunu: alarmlarin basladigi saat (ilk yapilacak pomodoronun 1 dk oncesi). Normal gun = ""
function IsinmaSaat($tarih) {
  $ilk = IsinmaIlk $tarih
  if ($ilk -le 1) { return "" }
  foreach ($e in (GirisGun $tarih)) {
    if ($e.Kod -eq "PRE" -and [int]$e.Etiket -eq $ilk) { return $e.Saat }
  }
  return ""
}
# o olay alisma gunundeki "yapilmayacak" kismina mi dusuyor? (pomodoro / mola / ilk pomodoro oncesi her alarm)
function IsinmaDisi($tarih, $kod, $etiket, $pomNo, $saat = "") {
  # SILINEN gun: o gunun tum alarmlari (uyku dahil) yok sayilir, listede gorunmez
  if (GunSilindiMi $tarih) { return $true }
  # kullanicinin kapattigi gun / kutu: o pomodoronun alarmlari (hazirlik, baslangic, mola) calmaz
  if ($kod -like "P?" -or $kod -eq "PRE") { if (KutuEtkisizMi $tarih ([int]$etiket)) { return $true } }
  if ($kod -eq "M" -and [int]$pomNo -ge 1) { if (KutuEtkisizMi $tarih ([int]$pomNo)) { return $true } }
  $ilk = IsinmaIlk $tarih
  if ($ilk -le 1) { return $false }
  if ($kod -like "P?" -or $kod -eq "PRE") { return ([int]$etiket -lt $ilk) }
  if ($kod -eq "M" -and [int]$pomNo -ge 1 -and [int]$pomNo -lt $ilk) { return $true }
  if ($saat -ne "") {
    $s0 = IsinmaSaat $tarih
    if ($s0 -ne "" -and [string]::CompareOrdinal([string]$saat, [string]$s0) -lt 0) { return $true }
  }
  return $false
}

# ---- Kullanicinin kapattigi gun / kutular (kapali.json) ----
# "yyyy-MM-dd|G" = o gun tamamen kapali, "yyyy-MM-dd|<no>" = o pomodoro kutusu kapali (adi yazili). Deger = ad
$KutuDosya = Join-Path $PSScriptRoot "kapali.json"
$script:KutuOzel = @{}
if (Test-Path -LiteralPath $KutuDosya) {
  try {
    $oku = Get-Content -LiteralPath $KutuDosya -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($pr in $oku.PSObject.Properties) { $script:KutuOzel[$pr.Name] = [string]$pr.Value }
  } catch {
    Log ("kapali.json okunamadi, yedeklendi: " + $_)
    try { Copy-Item -LiteralPath $KutuDosya -Destination ($KutuDosya + ".bozuk") -Force } catch { }
  }
}
function KutuKaydet {
  try { ($script:KutuOzel | ConvertTo-Json) | Set-Content -LiteralPath $KutuDosya -Encoding UTF8 } catch { Log ("kapali.json kaydedilemedi: " + $_) }
}
function GunKapaliMi($tarih) { return $script:KutuOzel.ContainsKey($tarih.ToString("yyyy-MM-dd") + "|G") }
function GunKapaliAdi($tarih) { return [string]$script:KutuOzel[$tarih.ToString("yyyy-MM-dd") + "|G"] }
function KutuKapaliMi($tarih, $no) { return $script:KutuOzel.ContainsKey($tarih.ToString("yyyy-MM-dd") + "|" + [int]$no) }
function KutuAdi($tarih, $no) { return [string]$script:KutuOzel[$tarih.ToString("yyyy-MM-dd") + "|" + [int]$no] }
# "yyyy-MM-dd|S" = sadece o tarih silindi, "W|<gun no 0-6>" = her haftanin o gunu silindi. Silinen gun tablodan kalkar (veriler dosyada durur)
function GunSilindiMi($tarih) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  return ($script:KutuOzel.ContainsKey($tarih.ToString("yyyy-MM-dd") + "|S") -or $script:KutuOzel.ContainsKey("W|" + $gi))
}
# degeri "kalici" olan gun: verileri de silinmistir, "Gun ekle" listesinde gorunmez
function GunKaliciMi($tarih) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  $k1 = $tarih.ToString("yyyy-MM-dd") + "|S"
  $k2 = "W|" + $gi
  return (($script:KutuOzel.ContainsKey($k1) -and $script:KutuOzel[$k1] -eq "kalici") -or ($script:KutuOzel.ContainsKey($k2) -and $script:KutuOzel[$k2] -eq "kalici"))
}
function KutuEtkisizMi($tarih, $no) { return ((GunKapaliMi $tarih) -or (GunSilindiMi $tarih) -or (KutuKapaliMi $tarih $no)) }

# ---- Serbest mola plani (serbest.json): "yyyy-MM-dd|HH:mm" = etkinlik adi, "yyyy-MM-dd|HH:mm|T" = yapildi ----
$SerbestDosya = Join-Path $PSScriptRoot "serbest.json"
$script:SerbestVeri = @{}
if (Test-Path -LiteralPath $SerbestDosya) {
  try {
    $oku = Get-Content -LiteralPath $SerbestDosya -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($pr in $oku.PSObject.Properties) { $script:SerbestVeri[$pr.Name] = [string]$pr.Value }
  } catch {
    Log ("serbest.json okunamadi, yedeklendi: " + $_)
    try { Copy-Item -LiteralPath $SerbestDosya -Destination ($SerbestDosya + ".bozuk") -Force } catch { }
  }
}
function SerbestKaydet {
  try { ($script:SerbestVeri | ConvertTo-Json) | Set-Content -LiteralPath $SerbestDosya -Encoding UTF8 } catch { Log ("serbest.json kaydedilemedi: " + $_) }
}
# her gunun serbest mola saatleri (programdaki S olaylari, 1 saat): $script:sbSaat[gun][0..3]
$script:sbSaat = @()
for ($g = 0; $g -lt 7; $g++) {
  $liste = @()
  foreach ($e in $Giris[$SiraGun[$g]]) { if ($e.Kod -eq "S") { $liste += $e.Saat } }
  $script:sbSaat += ,$liste
}
function SerbestKey($z) { return ($z.ToString("yyyy-MM-dd") + "|" + $z.ToString("HH:mm")) }
function SerbestPlanAdi($z) {
  $k = SerbestKey $z
  if ($script:SerbestVeri.ContainsKey($k)) { return [string]$script:SerbestVeri[$k] }
  return ""
}
function SerbestYapildiMi($z) { return $script:SerbestVeri.ContainsKey((SerbestKey $z) + "|T") }

# ---- Gunluk rutin ve yapacaklarim (Dilay Takip'ten gelir, serbest.json icinde saklanir; koc goremez) ----
# "R|<id>" = {"ad","saat","gun":[0-6]} her gun tekrar eden rutin (gun bos = her gun, 0 = Pazartesi)
# "G|yyyy-MM-dd|<id>" = {"ad","saat"} o gune ozel yapilacak is
# "T|yyyy-MM-dd|<id>" = yapildi (saat). Saati olan isler o saatte MJ ile calar, "YAPTIM" tusu cikar.
function GorevJson($v) { try { return ([string]$v | ConvertFrom-Json) } catch { return $null } }
function GorevlerGun($tarih) {
  $ds = $tarih.ToString("yyyy-MM-dd")
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  $l = @()
  foreach ($k in @($script:SerbestVeri.Keys)) {
    $id = $null; $tur = ""
    if ($k -like "R|*") {
      $o = GorevJson $script:SerbestVeri[$k]
      if (-not $o -or -not $o.ad) { continue }
      $gl = @($o.gun | Where-Object { $null -ne $_ } | ForEach-Object { [int]$_ })
      if ($gl.Count -gt 0 -and ($gl -notcontains $gi)) { continue }
      if ($o.bas -and $ds -lt [string]$o.bas) { continue }   # rutin bu tarihte baslar
      if ($o.son -and $ds -gt [string]$o.son) { continue }   # rutin bu tarihte biter
      $id = $k.Substring(2); $tur = "R"
    } elseif ($k -like ("G|" + $ds + "|*")) {
      $o = GorevJson $script:SerbestVeri[$k]
      if (-not $o -or -not $o.ad) { continue }
      $id = $k.Substring($ds.Length + 3); $tur = "G"
    } else { continue }
    $saat = [string]$o.saat
    if ($saat -notmatch '^\d\d:\d\d$') { $saat = "" }
    $liste = @()
    if ($tur -eq "R" -and $o.liste) { $liste = @($o.liste | Where-Object { $_ -and ([string]$_).Trim() -ne "" } | ForEach-Object { [string]$_ }) }
    $bitis = [string]$o.bitis
    if ($bitis -notmatch '^\d\d:\d\d$') { $bitis = "" }
    $l += [pscustomobject]@{ Id = $id; Ad = [string]$o.ad; Saat = $saat; Tur = $tur; Liste = $liste; Bitis = $bitis }
  }
  return $l
}
function GorevYapildiMi($tarih, $id) { return $script:SerbestVeri.ContainsKey("T|" + $tarih.ToString("yyyy-MM-dd") + "|" + $id) }

# ---- Ses ayarlari (ayarlar.json) ----
$SesAyar = @{}
if (Test-Path -LiteralPath $AyarDosya) {
  try {
    $j = Get-Content -LiteralPath $AyarDosya -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($pr in $j.PSObject.Properties) { $SesAyar[$pr.Name] = [bool]$pr.Value }
  } catch { }
}
function AyarKaydet {
  try { ($SesAyar | ConvertTo-Json) | Set-Content -LiteralPath $AyarDosya -Encoding UTF8 } catch { Log ("Ayar kaydedilemedi: " + $_) }
}
function SesVarMi($kod) {
  $k = $kod
  if ($kod -like "P?") { $k = "P" }
  if ($SesAyar.ContainsKey($k)) { return [bool]$SesAyar[$k] }
  if ($VarsayilanSessiz -contains $k) { return $false }
  return $true
}

# Ayni anda iki tane calismasin
if ($Test -eq "") {
  $yeni = $false
  $mutex = New-Object System.Threading.Mutex($true, "PolifazikAlarmMutex", [ref]$yeni)
  if (-not $yeni) { exit }
  Remove-Item -LiteralPath $DurdurBayrak -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $GosterBayrak -Force -ErrorAction SilentlyContinue
}

[System.Windows.Forms.Application]::EnableVisualStyles()

# ---- Arayuz yardimcilari ----
$cBeyaz = [System.Drawing.Color]::White
$cGri   = [System.Drawing.Color]::FromArgb(150, 150, 162)
$cAltin = [System.Drawing.Color]::FromArgb(255, 205, 90)
$cMavi  = [System.Drawing.Color]::FromArgb(120, 200, 255)
$cIlac  = [System.Drawing.Color]::FromArgb(235, 130, 255)   # ilac alarmlari bu renkte gorunur
$cPanel = [System.Drawing.Color]::FromArgb(32, 32, 40)
$cZemin = [System.Drawing.Color]::FromArgb(20, 20, 24)

function YeniEtiket($metin, $x, $y, $w, $h, $boyut, $kalin, $renk) {
  $l = New-Object System.Windows.Forms.Label
  $l.AutoSize = $false
  $l.Text = $metin
  $l.Location = New-Object System.Drawing.Point($x, $y)
  $l.Size = New-Object System.Drawing.Size($w, $h)
  $stil = [System.Drawing.FontStyle]::Regular
  if ($kalin) { $stil = [System.Drawing.FontStyle]::Bold }
  $l.Font = New-Object System.Drawing.Font("Segoe UI", $boyut, $stil)
  $l.ForeColor = $renk
  return $l
}
function YeniDugme($metin, $x, $y, $w, $h, $arka, $boyut) {
  $b = New-Object System.Windows.Forms.Button
  $b.Text = $metin
  $b.Location = New-Object System.Drawing.Point($x, $y)
  $b.Size = New-Object System.Drawing.Size($w, $h)
  $b.FlatStyle = "Flat"
  $b.FlatAppearance.BorderSize = 0
  $b.BackColor = $arka
  $b.ForeColor = $cBeyaz
  $b.Font = New-Object System.Drawing.Font("Segoe UI", $boyut, [System.Drawing.FontStyle]::Bold)
  return $b
}

# ---- Alarm aninda cikan DURDUR penceresi (hep ustte) ----
$form = New-Object System.Windows.Forms.Form
$form.Text = "Polifazik Alarm"
$form.ClientSize = New-Object System.Drawing.Size(440, 300)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.MinimizeBox = $false
$form.TopMost = $true
$form.BackColor = $cZemin
$lblBaslik = YeniEtiket "" 20 12 400 32 14.5 $true $cBeyaz
$lblParca  = YeniEtiket "" 20 46 400 40 9.5 $false ([System.Drawing.Color]::Silver)
$btnDurdur = YeniDugme "DURDUR" 20 92 400 116 ([System.Drawing.Color]::FromArgb(200, 40, 40)) 28
$btnSonraki = YeniDugme "Sonraki şarkı  >>" 20 226 400 52 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 12
$btnIctim = YeniDugme "İÇTİM" 20 296 400 64 ([System.Drawing.Color]::FromArgb(40, 140, 80)) 22
$btnIctim.Visible = $false
$form.Controls.AddRange(@($lblBaslik, $lblParca, $btnDurdur, $btnSonraki, $btnIctim))
$form.AcceptButton = $btnDurdur

# ---- ANA PENCERE ----
$ana = New-Object System.Windows.Forms.Form
$ana.Text = "Polifazik Alarm"
$ana.ClientSize = New-Object System.Drawing.Size(1040, 780)
$ana.StartPosition = "CenterScreen"
$ana.FormBorderStyle = "FixedSingle"
$ana.MaximizeBox = $false
$ana.BackColor = $cZemin
$ana.ForeColor = $cBeyaz
$ana.Font = New-Object System.Drawing.Font("Segoe UI", 10)

$lblSuAnBaslik    = YeniEtiket "ŞU AN YAPMAN GEREKEN" 24 14 300 22 10 $true $cGri
$lblGenelVerim    = YeniEtiket "" 330 12 470 24 10.5 $true $cGri
$lblGenelVerim.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
$lblSuAnAd        = YeniEtiket "" 24 38 780 50 24 $true $cBeyaz
$lblSuAnDetay     = YeniEtiket "" 24 94 780 44 11.5 $false $cGri
$lblSonrakiBaslik = YeniEtiket "SONRAKİ ALARM" 24 146 300 22 10 $true $cGri
$lblGeriSayim     = YeniEtiket "--:--:--" 24 166 240 50 28 $true $cMavi
$lblSonrakiOlay   = YeniEtiket "" 274 178 530 30 13 $false $cBeyaz
$lblBildirim      = YeniEtiket "" 24 222 780 24 10.5 $false $cGri
$btnKapat   = YeniDugme "TÜMÜNÜ KAPAT" 824 12 192 50 ([System.Drawing.Color]::FromArgb(200, 40, 40)) 12.5
$btnTakip   = YeniDugme "Haftalık takip" 824 68 192 36 ([System.Drawing.Color]::FromArgb(40, 100, 170)) 11
$btnPlan    = YeniDugme "Pomodoro planı" 824 110 192 36 ([System.Drawing.Color]::FromArgb(30, 120, 120)) 11
$btnIlac    = YeniDugme "İlaç takibi" 824 152 192 36 ([System.Drawing.Color]::FromArgb(110, 70, 160)) 11
$btnTamamla = YeniDugme "Pomodoro tamam" 824 194 192 50 ([System.Drawing.Color]::FromArgb(40, 140, 80)) 10.5
$btnTamamla.Enabled = $false

$lblListeBaslik = YeniEtiket "Yaklaşan olaylar  (altın = Michael Jackson, gri = bildirim, serbest mola: sağ tık = planla)" 24 262 590 22 10 $true $cGri
$lv = New-Object System.Windows.Forms.ListView
$lv.View = "Details"
$lv.FullRowSelect = $true
$lv.HideSelection = $false
$lv.MultiSelect = $false
$lv.HeaderStyle = "Nonclickable"
$lv.BorderStyle = "None"
$lv.BackColor = $cPanel
$lv.ForeColor = $cBeyaz
$lv.Font = New-Object System.Drawing.Font("Segoe UI", 11)
$lv.Location = New-Object System.Drawing.Point(24, 288)
$lv.Size = New-Object System.Drawing.Size(590, 210)
[void]$lv.Columns.Add("Zaman", 140)
[void]$lv.Columns.Add("Olay", 330)
[void]$lv.Columns.Add("Ses", 100)
$btnAtla = YeniDugme "Atlamak için listeden bir olay seç" 24 506 360 38 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 10.5
$btnAtla.Enabled = $false
$lblAtlaIpucu = YeniEtiket "Sadece o olay atlanır, sonraki alarmlar normal çalar." 394 504 220 40 9 $false $cGri

$lblAyarBaslik = YeniEtiket "Ses ayarları  (işaretli = ses çalar)" 640 262 376 22 10 $true $cGri
function AyarDegisti($cb) {
  if ($script:yukleniyor) { return }
  $kk = $AyarListesi[[int]$cb.Tag].K
  $SesAyar[$kk] = [bool]$cb.Checked
  AyarKaydet
  $script:yaklasanDk = ""
}
$pnlAyar = New-Object System.Windows.Forms.Panel
$pnlAyar.BackColor = $cPanel
$pnlAyar.AutoScroll = $true
$pnlAyar.Location = New-Object System.Drawing.Point(640, 288)
$pnlAyar.Size = New-Object System.Drawing.Size(376, 256)
$script:ayarCb = @()
$script:yukleniyor = $true
for ($i = 0; $i -lt $AyarListesi.Count; $i++) {
  $kk = $AyarListesi[$i].K
  $cbA = New-Object System.Windows.Forms.CheckBox
  $cbA.Text = $AyarListesi[$i].Ad
  $cbA.Tag = $i
  $cbA.Font = New-Object System.Drawing.Font("Segoe UI", 10.5)
  $cbA.ForeColor = $cBeyaz
  $cbA.BackColor = $cPanel
  $cbA.Location = New-Object System.Drawing.Point(8, (6 + $i * 32))
  $cbA.Size = New-Object System.Drawing.Size(340, 28)
  $cbA.Checked = (SesVarMi $kk)
  $cbA.Add_CheckedChanged({ param($s, $e) AyarDegisti $s })
  $pnlAyar.Controls.Add($cbA)
  $script:ayarCb += $cbA
}
$script:yukleniyor = $false
# fare panelin ustundeyken tekerlek paneli kaydirir (odak baska yerdeyse de); sayfa basa ziplamaz
$ana.Add_MouseWheel({
  param($s, $e)
  $pt = $pnlAyar.PointToClient([System.Windows.Forms.Cursor]::Position)
  if ($pnlAyar.ClientRectangle.Contains($pt)) {
    $y = (-1 * $pnlAyar.AutoScrollPosition.Y) - [int]($e.Delta / 2)
    if ($y -lt 0) { $y = 0 }
    $pnlAyar.AutoScrollPosition = New-Object System.Drawing.Point(0, $y)
  }
})

$lblMjDurum = YeniEtiket "" 24 558 600 34 13 $true $cAltin
$btnMjDurdur  = YeniDugme "Müziği durdur" 640 556 180 42 ([System.Drawing.Color]::FromArgb(200, 40, 40)) 11
$btnMjSonraki = YeniDugme "Sonraki şarkı  >>" 830 556 186 42 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 11
$lblMjIpucu = YeniEtiket "Michael Jackson şarkıları (çift tıkla = şimdi dinle, sırası buradan devam eder)" 24 606 700 22 9.5 $false $cGri
$lstMj = New-Object System.Windows.Forms.ListBox
$lstMj.MultiColumn = $true
$lstMj.ColumnWidth = 330
$lstMj.IntegralHeight = $false
$lstMj.BorderStyle = "None"
$lstMj.BackColor = $cPanel
$lstMj.ForeColor = $cBeyaz
$lstMj.Font = New-Object System.Drawing.Font("Segoe UI", 11)
$lstMj.Location = New-Object System.Drawing.Point(24, 632)
$lstMj.Size = New-Object System.Drawing.Size(992, 130)

$ana.Controls.AddRange(@($lblSonrakiBaslik, $lblGeriSayim, $lblSuAnBaslik, $lblGenelVerim, $lblSuAnAd, $lblSuAnDetay, $lblSonrakiOlay, $lblBildirim, $btnKapat, $btnTakip, $btnPlan, $btnIlac, $btnTamamla,
  $lblListeBaslik, $lv, $btnAtla, $lblAtlaIpucu, $lblAyarBaslik, $pnlAyar, $lblMjDurum, $btnMjDurdur, $btnMjSonraki, $lblMjIpucu, $lstMj))

# ================= HAFTALIK POMODORO TAKIP =================
$TakipDosya = Join-Path $PSScriptRoot "takip.json"
$TakipGunler = @("PAZARTESİ","SALI","ÇARŞAMBA","PERŞEMBE","CUMA","CUMARTESİ","PAZAR")
$TakipAylar = @("Oca","Şub","Mar","Nis","May","Haz","Tem","Ağu","Eyl","Eki","Kas","Ara")
$cBorder = [System.Drawing.Color]::FromArgb(70, 70, 84)
$cYesil  = [System.Drawing.Color]::FromArgb(46, 160, 90)
$cYesilAcik = [System.Drawing.Color]::FromArgb(110, 220, 150)
$cKirmizi = [System.Drawing.Color]::FromArgb(255, 130, 130)

# anahtar: "2026-10-12|gun|hucre" = $true (tik), "2026-10-12|V2" = verim, "2026-10-12|NOT", "2026-10-12|KOC"
$TakipVeri = @{}
if (Test-Path -LiteralPath $TakipDosya) {
  try {
    $j = Get-Content -LiteralPath $TakipDosya -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($pr in $j.PSObject.Properties) { $TakipVeri[$pr.Name] = $pr.Value }
  } catch {
    try { Copy-Item -LiteralPath $TakipDosya -Destination ($TakipDosya + ".bak") -Force } catch { }
    Log ("takip.json okunamadi, yedeklendi: " + $_)
  }
}
function HaftaHedef($hafta) {
  $t = 0
  for ($g = 0; $g -lt 7; $g++) {
    $d = $hafta.AddDays($g)
    if ($d -ge $script:sinavTYT) { continue }
    $t += GunHedef $d
  }
  return $t
}
function TakipKaydet {
  try { ($TakipVeri | ConvertTo-Json) | Set-Content -LiteralPath $TakipDosya -Encoding UTF8 } catch { Log ("Takip kaydedilemedi: " + $_) }
}
function HaftaBaslangic($tarih) {
  $d = $tarih.Date
  $g = ([int]$d.DayOfWeek + 6) % 7
  return $d.AddDays(-$g)
}
function HaftaAnahtar { return $script:tkHafta.ToString("yyyy-MM-dd") }

$script:tkIlkHafta = HaftaBaslangic ([datetime]$TakipBaslangic)
$script:sinavTYT = ([datetime]$SinavTYT).Date
$script:sinavAYT = ([datetime]$SinavAYT).Date
$script:tkSonHafta = HaftaBaslangic $script:sinavTYT

# her pomodoronun haftadaki baslangic saati: "gun|no" -> dakika (haftalik program her hafta ayni)
$TakipGunIdx = @{ Monday = 0; Tuesday = 1; Wednesday = 2; Thursday = 3; Friday = 4; Saturday = 5; Sunday = 6 }
$PomBas = @{}
foreach ($gun in $SiraGun) {
  foreach ($e in @($GirisEski[$gun]) + @($GirisOnceki[$gun]) + @($Giris[$gun])) {
    if ($e.Kod -like "P?") {
      $sp = $e.Saat.Split(":")
      $PomBas[([string]$TakipGunIdx[$gun] + "|" + $e.Etiket)] = [int]$sp[0] * 60 + [int]$sp[1]
    }
  }
}
function TakipBuHafta {
  $b = HaftaBaslangic (Get-Date)
  if ($b -lt $script:tkIlkHafta) { return $script:tkIlkHafta }
  if ($b -gt $script:tkSonHafta) { return $script:tkSonHafta }
  return $b
}
$script:tkHafta = TakipBuHafta
$script:tkAltMetin = "Hedef: toplam 80 pomodoro   |   45 dk çalışma / 15 dk mola   |   tıkla = plan ve Tamamlandı  |  sürükle = yer değiştir  |  sağ tık = menü"
$script:tkYukleniyor = $true
$script:tkHucre = @{}
$script:tkPanel = @()
$script:tkTasinan = ""
$script:tkMenuHedef = $null
$tkMenu = New-Object System.Windows.Forms.ContextMenuStrip
$miIttir = $tkMenu.Items.Add("Bu kutunun önüne boşluk aç (ittir)")
$miTasiSec = $tkMenu.Items.Add("Yer değiştirmek için bu pomodoroyu seç")
$miTasiBurasi = $tkMenu.Items.Add("Seçili pomodoroyla yer değiştir")
$miAyrac = New-Object System.Windows.Forms.ToolStripSeparator
[void]$tkMenu.Items.Add($miAyrac)
$miKutuKapat = $tkMenu.Items.Add("Kutuyu kapat (pomodoro sayılmasın, adı yazılsın)")
$miKutuAd = $tkMenu.Items.Add("Kutunun adını değiştir")
$miKutuAc = $tkMenu.Items.Add("Kapatmayı kaldır (tekrar pomodoro olsun)")
$tkMenu.Add_Opening({
  $script:tkMenuHedef = $tkMenu.SourceControl
  $kapali = $false
  if ($script:tkMenuHedef) { $kapali = TagKutuKapaliMi ([string]$script:tkMenuHedef.Tag) }
  $miIttir.Visible = $false   # ittirme kaldirildi: pomodorolar sadece yer degistirir
  $miTasiSec.Visible = (-not $kapali)
  $miTasiBurasi.Visible = (-not $kapali)
  $miTasiBurasi.Enabled = ($script:tkTasinan -ne "")
  $miAyrac.Visible = (-not $kapali)
  $miKutuKapat.Visible = (-not $kapali)
  $miKutuAd.Visible = $kapali
  $miKutuAc.Visible = $kapali
})
$miKutuKapat.Add_Click({ if ($script:tkMenuHedef) { TakipKutuKapat ([string]$script:tkMenuHedef.Tag) } })
$miKutuAd.Add_Click({ if ($script:tkMenuHedef) { TakipKutuAdla ([string]$script:tkMenuHedef.Tag) } })
$miKutuAc.Add_Click({ if ($script:tkMenuHedef) { TakipKutuAc ([string]$script:tkMenuHedef.Tag) } })
$script:tkGunBtn = @()
$script:tkGunSil = @()
$script:tkGunBaz = @(0, 12, 24, 36, 48, 60, 72)   # her gunun pomodoro numarasi baslangici (silinen gunler dusulerek hesaplanir)
$script:tkAralikLbl = @()
$script:tkSbBox = @{}
$script:tkSilinenGunler = @()
$script:tkTip = New-Object System.Windows.Forms.ToolTip
$miIttir.Add_Click({ if ($script:tkMenuHedef) { TakipPlanIttir ([string]$script:tkMenuHedef.Tag) } })
$miTasiSec.Add_Click({
  if ($script:tkMenuHedef) {
    $script:tkTasinan = [string]$script:tkMenuHedef.Tag
    TakipDurum "Taşınacak seçildi. Hedef kutuya sağ tıkla: 'Seçili pomodoroyu buraya taşı'"
  }
})
$miTasiBurasi.Add_Click({
  if ($script:tkMenuHedef -and $script:tkTasinan -ne "") {
    $kay = $script:tkTasinan
    $script:tkTasinan = ""
    TakipPlanTasi $kay ([string]$script:tkMenuHedef.Tag)
  }
})
$script:tkSurukle = $null
$script:tkSurukleX = 0
$script:tkSurukleY = 0
$script:tkSay = @()
$script:tkVerim = @()
$script:tkGunLbl = @()
$script:tkGunAd = @()
$script:genelDk = ""
$script:genel = $null
$script:tkVurguHedef = ""

$takip = New-Object System.Windows.Forms.Form
$takip.Text = "Haftalık Pomodoro Takip"
$takip.ClientSize = New-Object System.Drawing.Size(1222, 858)
$takip.StartPosition = "CenterScreen"
$takip.FormBorderStyle = "FixedSingle"
$takip.MaximizeBox = $false
$takip.BackColor = $cZemin
$takip.ForeColor = $cBeyaz
$takip.Font = New-Object System.Drawing.Font("Segoe UI", 9)

$tkBaslik = YeniEtiket "HAFTALIK POMODORO TAKİP ÇİZELGESİ" 16 10 430 30 15 $true $cBeyaz
$tkAlt = YeniEtiket $script:tkAltMetin 16 44 780 20 9 $false $cGri
$btnTkOnceki = YeniDugme "<" 812 12 40 32 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 12
$lblTkHafta = YeniEtiket "" 856 14 240 28 10.5 $true $cMavi
$lblTkHafta.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$btnTkSonraki = YeniDugme ">" 1100 12 40 32 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 12
$btnTkBugun = YeniDugme "Bu hafta" 1144 12 66 32 ([System.Drawing.Color]::FromArgb(40, 100, 170)) 8.5
$lblTkDurum = YeniEtiket "" 596 4 208 40 8.5 $true $cAltin
$btnTkGunEkle = YeniDugme "Gün ekle" 456 10 130 28 ([System.Drawing.Color]::FromArgb(40, 100, 170)) 10
$btnTkGunEkle.Add_Click({ TakipGunEkle })
$takip.Controls.AddRange(@($tkBaslik, $tkAlt, $btnTkOnceki, $lblTkHafta, $btnTkSonraki, $btnTkBugun, $lblTkDurum, $btnTkGunEkle))

for ($g = 0; $g -lt 7; $g++) {
  $pnl = New-Object System.Windows.Forms.Panel
  $pnl.Location = New-Object System.Drawing.Point(16, (70 + $g * 88))
  $pnl.Size = New-Object System.Drawing.Size(1190, 84)
  $pnl.BackColor = $cPanel
  $gunAd = $TakipGunler[$g]
  $aralik = ("{0} - {1}. Pomodoro" -f ($g * 12 + 1), ($g * 12 + 12))
  $hucreler = @("1","2","3","4","5","6","7","8","9","10","11","12")
  $lblGun = YeniEtiket $gunAd 10 4 146 22 10.5 $true $cBeyaz
  $pnl.Controls.Add($lblGun)
  $script:tkGunLbl += $lblGun
  $script:tkGunAd += $gunAd
  $lblAr = YeniEtiket $aralik 10 26 146 26 8 $false $cGri
  $pnl.Controls.Add($lblAr)
  $script:tkAralikLbl += $lblAr
  $lblSay = YeniEtiket "" 10 52 146 16 8.5 $true $cMavi
  $pnl.Controls.Add($lblSay)
  $script:tkSay += $lblSay

  for ($i = 0; $i -lt 12; $i++) {
    $h = $hucreler[$i]
    $cb = New-Object System.Windows.Forms.CheckBox
    $cb.Appearance = [System.Windows.Forms.Appearance]::Button
    $cb.FlatStyle = "Flat"
    $cb.FlatAppearance.BorderSize = 1
    $cb.FlatAppearance.BorderColor = $cBorder
    $cb.FlatAppearance.CheckedBackColor = $cYesil
    $cb.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(62, 62, 78)
    $cb.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $cb.Location = New-Object System.Drawing.Point((160 + $i * 76), 5)
    $cb.Size = New-Object System.Drawing.Size(72, 44)
    $cb.Tag = "$g|$h"
    if ($h -like "D?") {
      $cb.Text = "DENEME"
      $cb.BackColor = [System.Drawing.Color]::FromArgb(84, 42, 48)
      $cb.ForeColor = [System.Drawing.Color]::FromArgb(255, 150, 150)
      $cb.Font = New-Object System.Drawing.Font("Segoe UI", 7, [System.Drawing.FontStyle]::Bold)
    } elseif ($h -eq "K") {
      $cb.Text = "KOÇLUK"
      $cb.BackColor = [System.Drawing.Color]::FromArgb(34, 72, 58)
      $cb.ForeColor = [System.Drawing.Color]::FromArgb(150, 235, 190)
      $cb.Font = New-Object System.Drawing.Font("Segoe UI", 7, [System.Drawing.FontStyle]::Bold)
    } else {
      $glob = $g * 12 + [int]$h
      $cb.Text = $h + "`n#" + $glob
      $cb.BackColor = [System.Drawing.Color]::FromArgb(46, 46, 58)
      $cb.ForeColor = $cBeyaz
      $cb.Font = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Bold)
      $cb.AutoCheck = $false
      $cb.Add_Click({ param($s, $e) TakipPlanAc $s })
      $cb.ContextMenuStrip = $tkMenu
      $cb.AllowDrop = $true
      $cb.Add_MouseDown({ param($s, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $script:tkSurukle = $s; $script:tkSurukleX = $e.X; $script:tkSurukleY = $e.Y }
      })
      $cb.Add_MouseMove({ param($s, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left -and $script:tkSurukle -eq $s) {
          if ([math]::Abs($e.X - $script:tkSurukleX) -gt 6 -or [math]::Abs($e.Y - $script:tkSurukleY) -gt 6) {
            $script:tkSurukle = $null
            try { [void]$s.DoDragDrop([string]$s.Tag, [System.Windows.Forms.DragDropEffects]::Move) } catch { Log ("Surukleme hatasi: " + $_) }
          }
        }
      })
      $cb.Add_DragEnter({ param($s, $e)
        if ($e.Data.GetDataPresent([System.Windows.Forms.DataFormats]::Text)) { $e.Effect = [System.Windows.Forms.DragDropEffects]::Move }
        else { $e.Effect = [System.Windows.Forms.DragDropEffects]::None }
      })
      $cb.Add_DragDrop({ param($s, $e)
        $kaynak = [string]$e.Data.GetData([System.Windows.Forms.DataFormats]::Text)
        TakipPlanTasi $kaynak ([string]$s.Tag)
      })
    }
    $cb.Add_CheckedChanged({ param($s, $e) TakipIsaretle $s; TakipHucreTek $s })
    $pnl.Controls.Add($cb)
    $script:tkHucre["$g|$h"] = $cb
  }

  $pnl.Controls.Add((YeniEtiket "Günlük verim" 1078 6 104 16 8.5 $false $cGri))
  $lblV = YeniEtiket "%0" 1078 20 104 30 17 $true $cGri
  $pnl.Controls.Add($lblV)
  $script:tkVerim += $lblV
  $gb = YeniDugme "Günü kapat" 1078 51 66 17 ([System.Drawing.Color]::FromArgb(60, 60, 74)) 7.5
  $gb.Tag = $g
  $gb.Add_Click({ param($s, $e) TakipGunDegistir ([int]$s.Tag) })
  $pnl.Controls.Add($gb)
  $script:tkGunBtn += $gb
  $gs = YeniDugme "Sil" 1148 51 34 17 ([System.Drawing.Color]::FromArgb(120, 46, 46)) 7.5
  $gs.Tag = $g
  $gs.Add_Click({ param($s, $e) TakipGunSil ([int]$s.Tag) })
  $script:tkTip.SetToolTip($gb, "Günü geçici kapat (tablo yerinde kalır, KAPALI yazar)")
  $script:tkTip.SetToolTip($gs, "Günü kalıcı sil (tablodan kalkar; 'Gün ekle' ile geri gelir)")
  $pnl.Controls.Add($gs)
  $script:tkGunSil += $gs
  # her 3 pomodoronun altinda 1 serbest mola kutusu (4 tane)
  for ($k = 0; $k -lt 4; $k++) {
    $sb = YeniDugme "" (160 + $k * 228) 53 224 26 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 8.5
    $sb.Tag = "$g|$k"
    $sb.Add_MouseUp({ param($s, $e) TakipSerbestTikla $s $e })
    $pnl.Controls.Add($sb)
    $script:tkSbBox["$g|$k"] = $sb
  }
  $script:tkPanel += $pnl
  $takip.Controls.Add($pnl)
}

$tkNotBaslik = YeniEtiket "Haftalık Değerlendirme & Notlar" 16 692 500 18 9 $true $cGri
$tbNot = New-Object System.Windows.Forms.TextBox
$tbNot.Multiline = $true
$tbNot.ScrollBars = "Vertical"
$tbNot.Location = New-Object System.Drawing.Point(16, 714)
$tbNot.Size = New-Object System.Drawing.Size(600, 104)
$tbNot.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$tbNot.BackColor = $cPanel
$tbNot.ForeColor = $cBeyaz
$tbNot.BorderStyle = "FixedSingle"
$tkStatBaslik = YeniEtiket "İstatistik" 650 692 380 18 9 $true $cGri
$lblTkTam = YeniEtiket "Tamamlanan: 0 / 80" 650 714 520 26 13 $true $cAltin
$lblTkOrt = YeniEtiket "GENEL VERİM: -" 650 742 520 24 11.5 $true $cBeyaz
$lblTkPlan = YeniEtiket "" 650 770 520 18 9 $false $cGri
$lblTkSinav = YeniEtiket "" 650 790 520 18 9 $false $cGri
$tkKocEt = YeniEtiket "Koçluk notu:" 650 820 90 22 10 $false $cGri
$tbKoc = New-Object System.Windows.Forms.TextBox
$tbKoc.Location = New-Object System.Drawing.Point(744, 818)
$tbKoc.Size = New-Object System.Drawing.Size(426, 26)
$tbKoc.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$tbKoc.BackColor = $cPanel
$tbKoc.ForeColor = $cBeyaz
$tbKoc.BorderStyle = "FixedSingle"
$takip.Controls.AddRange(@($tkNotBaslik, $tbNot, $tkStatBaslik, $lblTkTam, $lblTkOrt, $lblTkPlan, $lblTkSinav, $tkKocEt, $tbKoc))

function TakipMetinYaz($ek, $metin) {
  $k = (HaftaAnahtar) + "|" + $ek
  if ([string]$metin -eq "") { $TakipVeri.Remove($k) } else { $TakipVeri[$k] = [string]$metin }
  TakipKaydet
}

function VerimRenk($y) {
  if ($y -ge 80) { return $cYesilAcik }
  if ($y -ge 50) { return $cAltin }
  return $cKirmizi
}

# Genel verim: SURESI GECMIS (bitmis) pomodorolardan kacini yaptin?  yapilan / olmasi gereken
function GenelVerimHesapla {
  $simdi = Get-Date
  $due = 0; $done = 0; $plan = 0; $planDone = 0
  $hafta = $script:tkIlkHafta
  while ($hafta -le $script:tkSonHafta) {
    $hk = $hafta.ToString("yyyy-MM-dd")
    foreach ($kv in $PomBas.GetEnumerator()) {
      $p = $kv.Key.Split("|")
      $gun = $hafta.AddDays([int]$p[0])
      if ($gun -ge $script:sinavTYT) { continue }
      if (-not (PomAktif $gun ([int]$p[1]))) { continue }
      $plan++
      $yapildi = $TakipVeri.ContainsKey($hk + "|" + $kv.Key)
      if ($yapildi) { $planDone++ }
      if ($gun.AddMinutes([int](PomBasDk $gun ([int]$p[1])) + 45) -le $simdi) {
        $due++
        if ($yapildi) { $done++ }
      }
    }
    $hafta = $hafta.AddDays(7)
  }
  return [pscustomobject]@{ Due = $due; Done = $done; Plan = $plan; PlanDone = $planDone }
}

function GenelVerimGuncelle {
  $dk = (Get-Date).ToString("yyyyMMddHHmm")
  if ($script:genelDk -eq $dk -and $script:genel) { return }
  $script:genelDk = $dk
  $script:genel = GenelVerimHesapla
}

function GenelEtiketGuncelle {
  GenelVerimGuncelle
  $g = $script:genel
  $kalan = ($script:sinavTYT - (Get-Date).Date).Days
  if ($kalan -gt 0) { $sn = "TYT'ye $kalan gün" } elseif ($kalan -eq 0) { $sn = "TYT günü" } else { $sn = "sınav geçti" }
  if ($g.Due -gt 0) {
    $y = [math]::Round(100 * $g.Done / $g.Due, 1)
    $lblGenelVerim.Text = ("GENEL VERİM: %{0}  ({1} / {2})   |   {3}" -f $y, $g.Done, $g.Due, $sn)
    $lblGenelVerim.ForeColor = VerimRenk $y
  } else {
    $lblGenelVerim.Text = ("GENEL VERİM: henüz başlamadı   |   {0}" -f $sn)
    $lblGenelVerim.ForeColor = $cGri
  }
}

# Gunluk verim: gun %100 baslar. Suresi (baslangic + 45 dk) gecmis ve isaretlenmemis her pomodoro yuzdeyi dusurur.
# Hic isaret yoksa ve hepsinin saati gectiyse %0.
function GunVerim($g, $gunTarih) {
  $simdi = Get-Date
  $top = 0; $iyi = 0
  for ($no = 1; $no -le (GunMax $gunTarih); $no++) {
    if (-not (PomAktif $gunTarih $no)) { continue }
    $pk = "$g|$no"
    if (-not $PomBas.ContainsKey($pk)) { continue }
    $top++
    $yapildi = ($script:tkHucre.ContainsKey($pk) -and $script:tkHucre[$pk].Checked)
    $bitti = ($gunTarih.AddMinutes([int](PomBasDk $gunTarih $no) + 45) -le $simdi)
    if ($yapildi -or -not $bitti) { $iyi++ }
  }
  $y = 100
  if ($top -gt 0) { $y = [int][math]::Round(100 * $iyi / $top) }
  return [pscustomobject]@{ Yuzde = $y; Top = $top; Iyi = $iyi }
}

function TakipIstatistik {
  GenelVerimGuncelle
  $sayilar = @(0, 0, 0, 0, 0, 0, 0)
  foreach ($k in $script:tkHucre.Keys) {
    $p = $k.Split("|")
    if ($p[1] -match '^\d+$' -and $script:tkHucre[$k].Checked -and (PomAktif ($script:tkHafta.AddDays([int]$p[0])) ([int]$p[1]))) { $sayilar[[int]$p[0]]++ }
  }
  $bugun = (Get-Date).Date
  $toplam = 0
  $hedefHafta = 0
  $vTop = 0; $vIyi = 0
  for ($g = 0; $g -lt 7; $g++) {
    $gunTarih = $script:tkHafta.AddDays($g)
    $hedef = GunHedef $gunTarih
    $toplam += $sayilar[$g]
    if (GunSilindiMi $gunTarih) { continue }
    if ($gunTarih -ge $script:sinavTYT) {
      $script:tkSay[$g].Text = "sınav günü"
      $script:tkVerim[$g].Text = "-"
      $script:tkVerim[$g].ForeColor = $cGri
      continue
    }
    if (GunKapaliMi $gunTarih) {
      $script:tkSay[$g].Text = "KAPALI: " + (GunKapaliAdi $gunTarih)
      $script:tkVerim[$g].Text = "-"
      $script:tkVerim[$g].ForeColor = $cGri
      continue
    }
    $hedefHafta += $hedef
    $script:tkSay[$g].Text = ("{0} / {1} tamamlandı" -f $sayilar[$g], $hedef)
    # gunluk verim = tamamlanan / gunun hedefi (12, Pazar 8). Gelecek gunler gri gorunur.
    $gv = GunVerim $g $gunTarih
    $vTop += $gv.Top; $vIyi += $gv.Iyi
    $yz = $gv.Yuzde
    $script:tkVerim[$g].Text = "%" + $yz
    if ($gunTarih -gt $bugun) { $script:tkVerim[$g].ForeColor = $cGri }
    else { $script:tkVerim[$g].ForeColor = VerimRenk $yz }
  }
  if ($script:tkHafta -le $bugun -and $vTop -gt 0) {
    $hy = [math]::Round(100 * $vIyi / $vTop, 1)
    $lblTkTam.Text = "Hafta: $toplam / $hedefHafta   (verim %$hy)"
  } else {
    $lblTkTam.Text = "Hafta: $toplam / $hedefHafta"
  }
  $g2 = $script:genel
  if ($g2.Due -gt 0) {
    $y = [math]::Round(100 * $g2.Done / $g2.Due, 1)
    $lblTkOrt.Text = ("GENEL VERİM: %{0}   ({1} / {2} yapıldı)" -f $y, $g2.Done, $g2.Due)
    $lblTkOrt.ForeColor = VerimRenk $y
  } else {
    $lblTkOrt.Text = "GENEL VERİM: henüz başlamadı"
    $lblTkOrt.ForeColor = $cGri
  }
  $hs = [int][math]::Round(($script:tkSonHafta - $script:tkIlkHafta).TotalDays / 7) + 1
  $py = 0
  if ($g2.Plan -gt 0) { $py = [math]::Round(100 * $g2.PlanDone / $g2.Plan, 1) }
  $lblTkPlan.Text = ("Toplam plan: {0} / {1} pomodoro (%{2})   |   {3} hafta" -f $g2.PlanDone, $g2.Plan, $py, $hs)
  $ay = $TakipAylar
  $kalan = ($script:sinavTYT - $bugun).Days
  $lblTkSinav.Text = ("TYT: {0} {1} {2} ({3} gün)   |   AYT: {4} {5} {2}" -f $script:sinavTYT.Day, $ay[$script:sinavTYT.Month - 1], $script:sinavTYT.Year, $kalan, $script:sinavAYT.Day, $ay[$script:sinavAYT.Month - 1])
}

function TakipHaftaYukle {
  $script:tkYukleniyor = $true
  $hf = HaftaAnahtar
  foreach ($k in $script:tkHucre.Keys) { $script:tkHucre[$k].Checked = $TakipVeri.ContainsKey("$hf|$k") }
  $n = ""
  if ($TakipVeri.ContainsKey("$hf|NOT")) { $n = [string]$TakipVeri["$hf|NOT"] }
  $tbNot.Text = $n
  $kn = ""
  if ($TakipVeri.ContainsKey("$hf|KOC")) { $kn = [string]$TakipVeri["$hf|KOC"] }
  $tbKoc.Text = $kn
  $bas = $script:tkHafta
  $son = $bas.AddDays(6)
  $hn = [int][math]::Round(($script:tkHafta - (HaftaBaslangic $script:programBas)).TotalDays / 7) + 1
  $hnM = "$hn. hafta"
  if ($hn -lt 1) { $hnM = "Program öncesi" }
  $lblTkHafta.Text = ("{0} | {1} {2} - {3} {4}" -f $hnM, $bas.Day, $TakipAylar[$bas.Month - 1], $son.Day, $TakipAylar[$son.Month - 1])
  $btnTkOnceki.Enabled = ($script:tkHafta -gt $script:tkIlkHafta)
  $btnTkSonraki.Enabled = ($script:tkHafta -lt $script:tkSonHafta)
  if ((Get-Date).Date -lt $script:tkIlkHafta) {
    $ig = $script:tkIlkHafta
    $tkAlt.Text = ("Takip {0} {1} {2} tarihinde başlıyor   |   Hedef: toplam {3} pomodoro" -f $ig.Day, $TakipAylar[$ig.Month - 1], $ig.Year, (HaftaHedef $script:tkHafta))
  } else { $tkAlt.Text = ("Hedef: bu hafta {0} pomodoro   |   45 dk çalışma / 15 dk mola   |   tıkla = plan ve Tamamlandı  |  sürükle = yer değiştir  |  sağ tık = menü" -f (HaftaHedef $script:tkHafta)) }
  $buHafta = HaftaBaslangic (Get-Date)
  $bugunG = ([int](Get-Date).DayOfWeek + 6) % 7
  $gorunen = 0
  $say = 0
  $silinenler = @()
  for ($g = 0; $g -lt 7; $g++) {
    $gunTarih = $script:tkHafta.AddDays($g)
    $sinav = ($gunTarih -ge $script:sinavTYT)
    $ad = $script:tkGunAd[$g]
    if ($gunTarih -eq $script:sinavTYT) { $ad = $TakipGunler[$g] + " - TYT" }
    elseif ($gunTarih -eq $script:sinavAYT) { $ad = $TakipGunler[$g] + " - AYT" }
    $script:tkGunLbl[$g].Text = $ad
    $gh = GunHedef $gunTarih
    foreach ($key in $script:tkHucre.Keys) {
      if ($key.StartsWith("$g|")) {
        $pp = $key.Split("|")
        $kapali = $sinav
        if ((GunKapaliMi $gunTarih) -or (GunSilindiMi $gunTarih)) { $kapali = $true }
        if ($pp[1] -match '^\d+$' -and -not (PomAktif $gunTarih ([int]$pp[1])) -and -not (KutuKapaliMi $gunTarih ([int]$pp[1]))) { $kapali = $true }
        $script:tkHucre[$key].Enabled = (-not $kapali)
        $script:tkHucre[$key].Visible = -not ($pp[1] -match '^\d+$' -and [int]$pp[1] -gt (GunMax $gunTarih))   # Pazar 8 pomodoro: 9-12 gizli
      }
    }
    # numaralari yeniden hesapla: silinen gunler sayilmaz, sonraki gunler yukari kayar (1..N)
    $script:tkGunBaz[$g] = $say
    $gmax = GunMax $gunTarih
    if (-not (GunSilindiMi $gunTarih)) { $say += $gmax }
    $script:tkAralikLbl[$g].Text = ("{0} - {1}. Pomodoro" -f ($script:tkGunBaz[$g] + 1), ($script:tkGunBaz[$g] + $gmax))
    $script:tkGunBtn[$g].Enabled = (-not $sinav)
    if (GunKapaliMi $gunTarih) { $script:tkGunBtn[$g].Text = "Günü aç" } else { $script:tkGunBtn[$g].Text = "Günü kapat" }
    $script:tkGunSil[$g].Enabled = (-not $sinav)
    if (GunSilindiMi $gunTarih) {
      $script:tkPanel[$g].Visible = $false
      if (-not (GunKaliciMi $gunTarih)) { $silinenler += $g }
    } else {
      $script:tkPanel[$g].Visible = $true
      $script:tkPanel[$g].Location = New-Object System.Drawing.Point(16, (70 + $gorunen * 88))
      $gorunen++
    }
    if ($script:tkHafta -eq $buHafta -and $g -eq $bugunG) { $script:tkPanel[$g].BackColor = [System.Drawing.Color]::FromArgb(26, 44, 72) }
    else { $script:tkPanel[$g].BackColor = $cPanel }
  }
  $script:tkYukleniyor = $false
  $script:tkSilinenGunler = $silinenler
  $btnTkGunEkle.Text = ("Gün ekle ({0})" -f $silinenler.Count)
  $btnTkGunEkle.Enabled = ($silinenler.Count -gt 0)
  $script:tkVurguHedef = "?"
  TakipHucreMetinleri
  TakipSerbestGuncelle
  TakipIstatistik
}

function TakipIsaretle($cb) {
  if ($script:tkYukleniyor) { return }
  $k = (HaftaAnahtar) + "|" + [string]$cb.Tag
  if ($cb.Checked) { $TakipVeri[$k] = $true } else { $TakipVeri.Remove($k) }
  TakipKaydet
  $script:genelDk = ""
  TakipIstatistik
}


# SU AN OLMAN GEREKEN pomodoro: icinde oldugun pomodoro; molada / aradaysa siradaki pomodoro.
# (suresi bitmemis ilk yapilacak pomodoro; alisma gunlerinde yapilmayacak olanlar atlanir)
function SuAnPomHedef {
  $simdi = Get-Date
  for ($d = -1; $d -le 2; $d++) {
    $tarih = $simdi.Date.AddDays($d)
    foreach ($e in (GirisGun $tarih)) {
      if ($e.Kod -notlike "P?") { continue }
      if (-not (PomAktif $tarih ([int]$e.Etiket))) { continue }
      $sp = $e.Saat.Split(":")
      $bas = $tarih.AddMinutes([int]$sp[0] * 60 + [int]$sp[1])
      if ($bas.AddMinutes(45) -gt $simdi) { return [pscustomobject]@{ Tarih = $tarih; No = [int]$e.Etiket } }
    }
  }
  return $null
}

$tkCerceve = New-Object System.Windows.Forms.Panel
$tkCerceve.BackColor = [System.Drawing.Color]::FromArgb(255, 215, 0)
$tkCerceve.Size = New-Object System.Drawing.Size(78, 60)
$tkCerceve.Visible = $false

function TakipVurgula {
  $hedef = ""
  $h = SuAnPomHedef
  if ($h -and ($script:tkHafta -eq (HaftaBaslangic $h.Tarih))) {
    $gi = ([int]$h.Tarih.DayOfWeek + 6) % 7
    $hedef = "$gi|" + $h.No
  }
  if ($hedef -eq $script:tkVurguHedef) { return }
  $script:tkVurguHedef = $hedef
  if ($hedef -eq "" -or -not $script:tkHucre.ContainsKey($hedef)) { $tkCerceve.Visible = $false; return }
  $cb = $script:tkHucre[$hedef]
  $gi2 = [int]($hedef.Split("|")[0])
  $tkCerceve.Parent = $script:tkPanel[$gi2]
  $tkCerceve.Location = New-Object System.Drawing.Point(($cb.Left - 3), ($cb.Top - 3))
  $tkCerceve.Size = New-Object System.Drawing.Size(($cb.Width + 6), ($cb.Height + 6))
  $tkCerceve.SendToBack()
  $tkCerceve.Visible = $true
}

function TakipGuncelle {
  if (-not $takip.Visible) { return }
  TakipVurgula
  # gunluk verim saate gore her dakika yenilenir
  $dk = (Get-Date).ToString("yyyyMMddHHmm")
  if ($script:tkVerimDk -ne $dk) { $script:tkVerimDk = $dk; TakipIstatistik }
  if ($lblTkDurum.Text -ne "" -and $script:tkDurumZ -and ((Get-Date) - $script:tkDurumZ).TotalSeconds -gt 10) { $lblTkDurum.Text = "" }
}

# ---- plan yer degistirme / ittirme (sadece gorunen hafta icinde) ----
function TakipDurum($m) { $lblTkDurum.Text = $m; $script:tkDurumZ = Get-Date }

# bu haftanin yapilabilir pomodorolari, sirayla (PlanVeri anahtari: yyyy-MM-dd|no)
function HaftaPlanAnahtarlari {
  $liste = @()
  for ($g = 0; $g -lt 7; $g++) {
    $gt = $script:tkHafta.AddDays($g)
    if ($gt -ge $script:sinavTYT) { continue }
    $max = GunMax $gt
    for ($no = 1; $no -le $max; $no++) {
      if (-not (PomAktif $gt $no)) { continue }
      $liste += ($gt.ToString("yyyy-MM-dd") + "|" + $no)
    }
  }
  return ,$liste
}
function TagPlanAnahtar($tag) {
  $pp = ([string]$tag).Split("|")
  if ($pp[1] -notmatch '^\d+$') { return "" }
  $d = $script:tkHafta.AddDays([int]$pp[0])
  return ($d.ToString("yyyy-MM-dd") + "|" + [int]$pp[1])
}
function GlobPomNo($anahtar) {
  $pp = $anahtar.Split("|")
  $d = [datetime]::ParseExact($pp[0], "yyyy-MM-dd", [System.Globalization.CultureInfo]::InvariantCulture)
  $g = ([int]$d.DayOfWeek + 6) % 7
  return ($script:tkGunBaz[$g] + [int]$pp[1])
}
function PlanDegerleriOku($L) {
  $v = @()
  foreach ($k in $L) {
    if ($PlanVeri.ContainsKey($k)) { $v += [string]$PlanVeri[$k] } else { $v += $null }
  }
  return ,$v
}
function PlanDegerleriYaz($L, $v) {
  for ($i = 0; $i -lt $L.Count; $i++) {
    if ($null -eq $v[$i]) { if ($PlanVeri.ContainsKey($L[$i])) { $PlanVeri.Remove($L[$i]) } }
    else { $PlanVeri[$L[$i]] = [string]$v[$i] }
  }
  PlanKaydet
  TakipHucreMetinleri
  if ($plan.Visible) { PlanYukle }
}
# iki pomodoronun plani YER DEGISTIRIR (34'u 65'e birakinca 34 <-> 65). Aradakiler kaymaz.
function TakipPlanTasi($kTag, $hTag) {
  $ka = TagPlanAnahtar $kTag
  $ha = TagPlanAnahtar $hTag
  if ($ka -eq "" -or $ha -eq "" -or $ka -eq $ha) { return }
  if ((TagKutuKapaliMi $kTag) -or (TagKutuKapaliMi $hTag)) { TakipDurum "Kapalı kutuyla yer değiştirilemez."; return }
  PlanHemenKaydet
  $va = $null; $vh = $null
  if ($PlanVeri.ContainsKey($ka)) { $va = [string]$PlanVeri[$ka] }
  if ($PlanVeri.ContainsKey($ha)) { $vh = [string]$PlanVeri[$ha] }
  if ($null -eq $va -and $null -eq $vh) { TakipDurum "İki pomodoronun da planı boş."; return }
  PlanDegerleriYaz @($ka, $ha) @($vh, $va)
  Log ("Plan yer degistirdi: " + $ka + " <-> " + $ha)
  TakipDurum ("#{0} ile #{1} yer değiştirdi." -f (GlobPomNo $ka), (GlobPomNo $ha))
}
# bu kutunun onune bos yer ac: bu kutu ve sonrakiler, ilk bos kutuya kadar 1 ileri kayar
function TakipPlanIttir($tag) {
  $ha = TagPlanAnahtar $tag
  if ($ha -eq "") { return }
  PlanHemenKaydet
  $L = HaftaPlanAnahtarlari
  $p = [array]::IndexOf($L, $ha)
  if ($p -lt 0) { return }
  $v = PlanDegerleriOku $L
  if ($null -eq $v[$p]) { TakipDurum "Bu kutu zaten boş."; return }
  $son = -1
  for ($i = $p; $i -lt $L.Count; $i++) { if ($null -eq $v[$i]) { $son = $i; break } }
  if ($son -lt 0) { TakipDurum "Haftanın sonuna kadar boş pomodoro yok, ittirilemez."; return }
  for ($i = $son; $i -gt $p; $i--) { $v[$i] = $v[$i - 1] }
  $v[$p] = $null
  PlanDegerleriYaz $L $v
  Log ("Plan ittirildi: " + $ha)
  TakipDurum ("#{0} boşaldı, sonrakiler 1 kaydı." -f (GlobPomNo $ha))
}

# ---- serbest mola kutulari (haftalik takip) ----
function TakipSerbestZ($b) {
  $pp = ([string]$b.Tag).Split("|")
  $g = [int]$pp[0]
  $k = [int]$pp[1]
  $sp = (SbSaatGun ($script:tkHafta.AddDays($g)))[$k].Split(":")
  return $script:tkHafta.AddDays($g).AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
}
function TakipSerbestTikla($b, $e) {
  if (-not $b.Enabled) { return }
  $z = TakipSerbestZ $b
  if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Right) {
    $script:sbMenuZ = $z
    $sbMenu.Show($b, $e.Location)
    return
  }
  if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
  if ((SerbestPlanAdi $z) -eq "") {
    $script:sbMenuZ = $z
    $sbMenu.Show($b, $e.Location)
  } else {
    SerbestYapildiDegistir $z
  }
}
function TakipSerbestGuncelle {
  for ($g = 0; $g -lt 7; $g++) {
    $tarih = $script:tkHafta.AddDays($g)
    for ($k = 0; $k -lt 4; $k++) {
      $b = $script:tkSbBox["$g|$k"]
      if ($k -ge (SbSaatGun $tarih).Count) { $b.Visible = $false; continue }
      $b.Visible = $true
      $saat = (SbSaatGun $tarih)[$k]
      $sp = $saat.Split(":")
      $z = $tarih.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
      if ((GunSilindiMi $tarih) -or $tarih -ge $script:sinavTYT) {
        $b.Enabled = $false
        $b.Text = $saat + "  -"
        $b.BackColor = [System.Drawing.Color]::FromArgb(24, 24, 30)
        continue
      }
      $b.Enabled = $true
      $ad = SerbestPlanAdi $z
      if ($ad -ne "") {
        if (SerbestYapildiMi $z) {
          $b.Text = $saat + "  " + $ad + "  (yapıldı)"
          $b.BackColor = [System.Drawing.Color]::FromArgb(40, 140, 80)
        } else {
          $b.Text = $saat + "  " + $ad + "  (1 saat)"
          $b.BackColor = [System.Drawing.Color]::FromArgb(40, 100, 170)
        }
      } else {
        $b.Text = $saat + "  + serbest mola (sağ tık)"
        $b.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 66)
      }
    }
  }
}

# ---- kutu / gun kapatma ----
function TagKutuKapaliMi($tag) {
  $pp = ([string]$tag).Split("|")
  if ($pp[1] -notmatch '^\d+$') { return $false }
  return (KutuKapaliMi ($script:tkHafta.AddDays([int]$pp[0])) ([int]$pp[1]))
}
# ad sorma penceresi: onerilerden sec ya da kendin yaz. Vazgecersen $null doner
function KutuAdSor($baslik, $soru, $varsayilan, $oneriler, $liste = $false) {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = $baslik
  $f.ClientSize = New-Object System.Drawing.Size(400, 160)
  $f.StartPosition = "CenterParent"
  $f.FormBorderStyle = "FixedDialog"
  $f.MaximizeBox = $false
  $f.MinimizeBox = $false
  $f.BackColor = $cZemin
  $f.ForeColor = $cBeyaz
  $f.Font = New-Object System.Drawing.Font("Segoe UI", 10)
  $ls = YeniEtiket $soru 16 14 368 36 9.5 $false $cGri
  $cmb = New-Object System.Windows.Forms.ComboBox
  $cmb.DropDownStyle = "DropDown"
  $cmb.MaxLength = 20
  foreach ($o in $oneriler) { [void]$cmb.Items.Add($o) }
  $cmb.Text = $varsayilan
  if ($liste -and $cmb.Items.Count -gt 0) { $cmb.DropDownStyle = "DropDownList"; $cmb.SelectedIndex = 0 }
  $cmb.Location = New-Object System.Drawing.Point(16, 56)
  $cmb.Size = New-Object System.Drawing.Size(368, 28)
  $btnTm = YeniDugme "Tamam" 16 102 176 40 ([System.Drawing.Color]::FromArgb(40, 140, 80)) 11
  $btnVz = YeniDugme "Vazgeç" 208 102 176 40 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 11
  $btnTm.DialogResult = [System.Windows.Forms.DialogResult]::OK
  $btnVz.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
  $f.AcceptButton = $btnTm
  $f.CancelButton = $btnVz
  $f.Controls.AddRange(@($ls, $cmb, $btnTm, $btnVz))
  if ($takip.Visible) { $sonuc = $f.ShowDialog($takip) } else { $sonuc = $f.ShowDialog() }
  $ad = $cmb.Text.Trim()
  $f.Dispose()
  if ($sonuc -ne [System.Windows.Forms.DialogResult]::OK -or $ad -eq "") { return $null }
  return $ad
}
# kapatilan / acilan kutuda eski "tamamlandi" isareti pomodoro sayilmasin diye silinir
function KutuPomTemizle($tarih, $no) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  $k = (HaftaBaslangic $tarih).ToString("yyyy-MM-dd") + "|" + $gi + "|" + $no
  if ($TakipVeri.ContainsKey($k)) { $TakipVeri.Remove($k); TakipKaydet }
}
function KutuYenile {
  KutuKaydet
  $script:genelDk = ""
  $script:yaklasanDk = ""
  TakipHaftaYukle
  TamamlaDugmeGuncelle
  if ($plan.Visible) { PlanTamamDugmeGuncelle }
}
function TakipKutuKapat($tag) {
  $pp = ([string]$tag).Split("|")
  if ($pp[1] -notmatch '^\d+$') { return }
  $tarih = $script:tkHafta.AddDays([int]$pp[0])
  $no = [int]$pp[1]
  $ad = KutuAdSor "Kutuyu kapat" "Kutunun adı (pomodoro sayılmaz, kapalı kalır; tıklayınca tamamlandı olur):" "Koçluk" $KutuAdlari
  if ($null -eq $ad) { return }
  KutuPomTemizle $tarih $no
  $script:KutuOzel[$tarih.ToString("yyyy-MM-dd") + "|" + $no] = $ad
  KutuYenile
  Log ("Kutu kapatildi: " + $tarih.ToString("yyyy-MM-dd") + " #" + $no + " = " + $ad)
  TakipDurum ("{0}. pomodoro kapatıldı: {1}. Pomodoro sayılmaz, tıklayınca tamamlandı olur." -f $no, $ad)
}
function TakipKutuAdla($tag) {
  $pp = ([string]$tag).Split("|")
  if ($pp[1] -notmatch '^\d+$') { return }
  $tarih = $script:tkHafta.AddDays([int]$pp[0])
  $no = [int]$pp[1]
  $ad = KutuAdSor "Kutunun adı" "Kutunun yeni adı:" (KutuAdi $tarih $no) $KutuAdlari
  if ($null -eq $ad) { return }
  $script:KutuOzel[$tarih.ToString("yyyy-MM-dd") + "|" + $no] = $ad
  KutuYenile
}
function TakipKutuAc($tag) {
  $pp = ([string]$tag).Split("|")
  if ($pp[1] -notmatch '^\d+$') { return }
  $tarih = $script:tkHafta.AddDays([int]$pp[0])
  $no = [int]$pp[1]
  $key = $tarih.ToString("yyyy-MM-dd") + "|" + $no
  if ($script:KutuOzel.ContainsKey($key)) { $script:KutuOzel.Remove($key) }
  KutuPomTemizle $tarih $no
  KutuYenile
  Log ("Kutu acildi: " + $key)
  TakipDurum ("{0}. pomodoro tekrar açıldı." -f $no)
}
# gunu KALICI sil: tablodan kalkar, hedefe / verime sayilmaz, pomodoro alarmlari calmaz. Planlar ve isaretler dosyada silinmeden durur
function GunSilSor($tarih, $g) {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = "Günü kalıcı sil"
  $f.ClientSize = New-Object System.Drawing.Size(460, 278)
  $f.StartPosition = "CenterParent"
  $f.FormBorderStyle = "FixedDialog"
  $f.MaximizeBox = $false
  $f.MinimizeBox = $false
  $f.BackColor = $cZemin
  $f.ForeColor = $cBeyaz
  $f.Font = New-Object System.Drawing.Font("Segoe UI", 10)
  $ls = YeniEtiket ("{0} günü silinecek. Gün tablodan tamamen kalkar; o günün TÜM alarmları (uyku dahil) çalmaz, listede görünmez, hedefe ve verime sayılmaz." -f $TakipGunler[$g]) 16 12 428 70 9.5 $false $cGri
  $ck = New-Object System.Windows.Forms.CheckBox
  $ck.Text = "Planlarını ve işaretlerini de sil (geri alınamaz, 'Gün ekle'den de kalkar)"
  $ck.ForeColor = $cAltin
  $ck.Location = New-Object System.Drawing.Point(16, 90)
  $ck.Size = New-Object System.Drawing.Size(428, 28)
  $b1 = YeniDugme ("Sadece bu tarih (" + $tarih.ToString("dd.MM") + ")") 16 130 428 40 ([System.Drawing.Color]::FromArgb(70, 70, 86)) 10.5
  $b2 = YeniDugme ("Her haftanın " + $TakipGunler[$g] + " günü (kalıcı)") 16 178 428 40 ([System.Drawing.Color]::FromArgb(150, 50, 50)) 10.5
  $b3 = YeniDugme "Vazgeç" 16 228 428 36 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 10
  $b1.DialogResult = [System.Windows.Forms.DialogResult]::Yes
  $b2.DialogResult = [System.Windows.Forms.DialogResult]::No
  $b3.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
  $f.CancelButton = $b3
  $f.Controls.AddRange(@($ls, $ck, $b1, $b2, $b3))
  $r = $f.ShowDialog($takip)
  $veri = $ck.Checked
  $f.Dispose()
  if ($r -eq [System.Windows.Forms.DialogResult]::Yes) { return [pscustomobject]@{ Hepsi = $false; Veri = $veri } }
  if ($r -eq [System.Windows.Forms.DialogResult]::No) { return [pscustomobject]@{ Hepsi = $true; Veri = $veri } }
  return $null
}
# silinen gunun plan / isaret / kutu adi verilerini dosyalardan siler (sadece onay kutusu isaretliyse)
function GunVerisiSil($tarih, $hepsi, $g) {
  $inv = [System.Globalization.CultureInfo]::InvariantCulture
  $ds0 = $tarih.ToString("yyyy-MM-dd")
  foreach ($k in @($PlanVeri.Keys)) {
    try {
      $ds = $k.Split("|")[0]
      $d = [datetime]::ParseExact($ds, "yyyy-MM-dd", $inv)
      $gi = ([int]$d.DayOfWeek + 6) % 7
      if (($hepsi -and $gi -eq $g) -or ((-not $hepsi) -and $ds -eq $ds0)) { $PlanVeri.Remove($k) }
    } catch { }
  }
  PlanKaydet
  $hs0 = (HaftaBaslangic $tarih).ToString("yyyy-MM-dd")
  foreach ($k in @($TakipVeri.Keys)) {
    $pp = $k.Split("|")
    if ($pp.Count -ne 3) { continue }
    if ($pp[1] -ne [string]$g) { continue }
    if ($hepsi -or $pp[0] -eq $hs0) { $TakipVeri.Remove($k) }
  }
  TakipKaydet
  foreach ($k in @($script:KutuOzel.Keys)) {
    if ($k -notmatch '^\d{4}-\d\d-\d\d\|') { continue }
    if ($k -match '\|S$') { continue }
    try {
      $ds = $k.Split("|")[0]
      $d = [datetime]::ParseExact($ds, "yyyy-MM-dd", $inv)
      $gi = ([int]$d.DayOfWeek + 6) % 7
      if (($hepsi -and $gi -eq $g) -or ((-not $hepsi) -and $ds -eq $ds0)) { $script:KutuOzel.Remove($k) }
    } catch { }
  }
}
function TakipGunSil($g) {
  $tarih = $script:tkHafta.AddDays($g)
  if ($tarih -ge $script:sinavTYT) { return }
  $c = GunSilSor $tarih $g
  if ($null -eq $c) { return }
  PlanHemenKaydet
  $dg = "silindi"
  if ($c.Veri) { $dg = "kalici" }
  if ($c.Hepsi) {
    $script:KutuOzel["W|" + $g] = $dg
    $son = ("Her haftanın {0} günü silindi." -f $TakipGunler[$g])
  } else {
    $script:KutuOzel[$tarih.ToString("yyyy-MM-dd") + "|S"] = $dg
    $son = ("{0} günü silindi (sadece {1})." -f $TakipGunler[$g], $tarih.ToString("dd.MM"))
  }
  if ($c.Veri) {
    GunVerisiSil $tarih $c.Hepsi $g
    $son = $son + " Planları ve işaretleri de silindi."
  }
  KutuYenile
  if ($plan.Visible) { PlanYukle }
  Log ("Gun silindi: " + $tarih.ToString("yyyy-MM-dd") + " (" + $son + ")")
  TakipDurum ($son + " Geri getirmek için 'Gün ekle'.")
}
# "Gun ekle" penceresi: silinen gunu sec -> Geri ekle ya da Kalici sil (verileriyle birlikte)
function GunEkleSor($liste) {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = "Gün ekle"
  $f.ClientSize = New-Object System.Drawing.Size(420, 236)
  $f.StartPosition = "CenterParent"
  $f.FormBorderStyle = "FixedDialog"
  $f.MaximizeBox = $false
  $f.MinimizeBox = $false
  $f.BackColor = $cZemin
  $f.ForeColor = $cBeyaz
  $f.Font = New-Object System.Drawing.Font("Segoe UI", 10)
  $ls = YeniEtiket "Silinen günü seç:" 16 14 388 22 9.5 $false $cGri
  $cmb = New-Object System.Windows.Forms.ComboBox
  $cmb.DropDownStyle = "DropDownList"
  foreach ($o in $liste) { [void]$cmb.Items.Add($o) }
  $cmb.SelectedIndex = 0
  $cmb.Location = New-Object System.Drawing.Point(16, 42)
  $cmb.Size = New-Object System.Drawing.Size(388, 28)
  $b1 = YeniDugme "Geri ekle (planlarıyla birlikte tabloya döner)" 16 86 388 40 ([System.Drawing.Color]::FromArgb(40, 140, 80)) 10.5
  $b2 = YeniDugme "Kalıcı sil (verileri de silinir, geri alınamaz)" 16 134 388 40 ([System.Drawing.Color]::FromArgb(150, 50, 50)) 10.5
  $b3 = YeniDugme "Vazgeç" 16 184 388 36 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 10
  $b1.DialogResult = [System.Windows.Forms.DialogResult]::Yes
  $b2.DialogResult = [System.Windows.Forms.DialogResult]::No
  $b3.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
  $f.CancelButton = $b3
  $f.Controls.AddRange(@($ls, $cmb, $b1, $b2, $b3))
  $r = $f.ShowDialog($takip)
  $idx = $cmb.SelectedIndex
  $f.Dispose()
  if ($r -eq [System.Windows.Forms.DialogResult]::Yes) { return [pscustomobject]@{ Idx = $idx; Sil = $false } }
  if ($r -eq [System.Windows.Forms.DialogResult]::No) { return [pscustomobject]@{ Idx = $idx; Sil = $true } }
  return $null
}
function TakipGunEkle {
  $liste = @()
  foreach ($g in $script:tkSilinenGunler) {
    $tarih = $script:tkHafta.AddDays($g)
    $s = $TakipGunler[$g] + "  " + $tarih.ToString("dd.MM")
    if ($script:KutuOzel.ContainsKey("W|" + $g)) { $s = $s + "  (her hafta)" }
    $liste += $s
  }
  if ($liste.Count -eq 0) { TakipDurum "Bu haftada silinmiş gün yok."; return }
  $c = GunEkleSor $liste
  if ($null -eq $c) { return }
  $g = $script:tkSilinenGunler[$c.Idx]
  $tarih = $script:tkHafta.AddDays($g)
  $k1 = $tarih.ToString("yyyy-MM-dd") + "|S"
  $k2 = "W|" + $g
  if ($c.Sil) {
    $hepsi = $script:KutuOzel.ContainsKey($k2)
    if ($hepsi) { $kapsam = ("her haftanın {0} günü" -f $TakipGunler[$g]) } else { $kapsam = ("{0} günü ({1})" -f $TakipGunler[$g], $tarih.ToString("dd.MM")) }
    $onay = [System.Windows.Forms.MessageBox]::Show($takip, ("{0} KALICI olarak silinsin mi?`n`nPlanları ve işaretleri dosyalardan silinir, gün bir daha 'Gün ekle' listesinde görünmez. Geri alınamaz." -f $kapsam), "Kalıcı sil", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($onay -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    PlanHemenKaydet
    if ($hepsi) { $script:KutuOzel[$k2] = "kalici" } else { $script:KutuOzel[$k1] = "kalici" }
    GunVerisiSil $tarih $hepsi $g
    KutuYenile
    if ($plan.Visible) { PlanYukle }
    Log ("Gun KALICI silindi: " + $kapsam)
    TakipDurum ("{0} kalıcı olarak silindi." -f $kapsam)
    return
  }
  if ($script:KutuOzel.ContainsKey($k1)) { $script:KutuOzel.Remove($k1) }
  if ($script:KutuOzel.ContainsKey($k2)) { $script:KutuOzel.Remove($k2) }
  KutuYenile
  Log ("Gun eklendi: " + $k1)
  TakipDurum ("{0} günü geri eklendi." -f $TakipGunler[$g])
}
# gun kapat / ac (gecici): kapatilan gunun pomodorolari hedefe ve verime sayilmaz, pomodoro alarmlari calmaz
function TakipGunDegistir($g) {
  $tarih = $script:tkHafta.AddDays($g)
  if ($tarih -ge $script:sinavTYT) { return }
  $key = $tarih.ToString("yyyy-MM-dd") + "|G"
  if ($script:KutuOzel.ContainsKey($key)) {
    $script:KutuOzel.Remove($key)
    KutuYenile
    Log ("Gun acildi: " + $key)
    TakipDurum ("{0} günü tekrar açıldı." -f $TakipGunler[$g])
    return
  }
  $ad = KutuAdSor "Günü kapat" "Bu günün pomodoroları hedefe sayılmasın. Neden / adı:" "Tatil" $GunAdlari
  if ($null -eq $ad) { return }
  $script:KutuOzel[$key] = $ad
  KutuYenile
  Log ("Gun kapatildi: " + $key + " = " + $ad)
  TakipDurum ("{0} günü kapatıldı: {1}. Pomodoro sayılmaz, pomodoro alarmları çalmaz." -f $TakipGunler[$g], $ad)
}

# pomodoro kutusunda "Planlandı / Planlanmadı" yazisi
function TakipHucreTek($cb) {
  $pp = ([string]$cb.Tag).Split("|")
  if ($pp[1] -notmatch '^\d+$') { return }
  $g = [int]$pp[0]
  $no = [int]$pp[1]
  $tarih = $script:tkHafta.AddDays($g)
  $glob = $script:tkGunBaz[$g] + $no
  if (KutuKapaliMi $tarih $no) {
    # kullanicinin kapatip adlandirdigi kutu: pomodoro sayilmaz, tiklayinca "tamamlandi"
    $cb.BackColor = [System.Drawing.Color]::FromArgb(14, 14, 18)
    $cb.FlatAppearance.CheckedBackColor = [System.Drawing.Color]::FromArgb(30, 84, 62)
    if ($cb.Checked) { $cb.ForeColor = $cBeyaz; $d2 = "tamamlandı" } else { $cb.ForeColor = $cGri; $d2 = "kapalı" }
    $cb.Text = (KutuAdi $tarih $no) + "`n" + $d2
    return
  }
  $cb.BackColor = [System.Drawing.Color]::FromArgb(46, 46, 58)
  $cb.FlatAppearance.CheckedBackColor = $cYesil
  $planli = PlanVarMi $tarih $no
  if ($planli) { $d = "Planlandı" } else { $d = "Planlanmadı" }
  if (GunKapaliMi $tarih) { $d = "kapalı gün"; $planli = $false }
  if ($planli -or $cb.Checked) { $cb.ForeColor = $cBeyaz } else { $cb.ForeColor = $cGri }
  $cb.Text = ("{0} · #{1}`n{2}" -f $no, $glob, $d)
}
function TakipHucreMetinleri {
  foreach ($k in @($script:tkHucre.Keys)) { TakipHucreTek $script:tkHucre[$k] }
}
# pomodoro kutusuna tiklayinca o pomodoronun plani acilir (Tamamlandi tusu orada)
function TakipPlanAc($cb) {
  $pp = ([string]$cb.Tag).Split("|")
  if ($pp[1] -notmatch '^\d+$') { return }
  $tarih = $script:tkHafta.AddDays([int]$pp[0])
  if (KutuKapaliMi $tarih ([int]$pp[1])) { $cb.Checked = (-not $cb.Checked); return }
  PlanAcBelirli $tarih ([int]$pp[1])
}

function TakipGoster {
  if (-not $takip.Visible) {
    $script:tkHafta = TakipBuHafta
    TakipHaftaYukle
    $takip.Show()
  }
  if ($takip.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { $takip.WindowState = [System.Windows.Forms.FormWindowState]::Normal }
  $takip.Activate()
  $takip.BringToFront()
}

# ana penceredeki "Pomodoro tamam" dugmesi icin: en son baslayan pomodoro
function SonPomGuncelle {
  $dk = (Get-Date).ToString("yyyyMMddHHmm")
  if ($script:sonPomDk -eq $dk) { return }
  $script:sonPomDk = $dk
  $b = SuAnBlok
  if ($b.Simdi -and ($b.Simdi.Kod -like "P?") -and ((HaftaBaslangic $b.Simdi.Zaman) -ge $script:tkIlkHafta) -and -not (IsinmaDisi $b.Simdi.Zaman.Date $b.Simdi.Kod $b.Simdi.Etiket 0)) {
    $gi = ([int]$b.Simdi.Zaman.DayOfWeek + 6) % 7
    $script:sonPom = [pscustomobject]@{
      Hafta = (HaftaBaslangic $b.Simdi.Zaman).ToString("yyyy-MM-dd")
      Tag   = "$gi|" + $b.Simdi.Etiket
      No    = $b.Simdi.Etiket
      Zaman = $b.Simdi.Zaman
    }
  }
}

function TamamlaDugmeGuncelle {
  $sp = $script:sonPom
  if (-not $sp -or ((Get-Date) - $sp.Zaman).TotalHours -gt 4) {
    $btnTamamla.Enabled = $false
    $btnTamamla.Text = "Pomodoro tamam"
    return
  }
  $k = $sp.Hafta + "|" + $sp.Tag
  $btnTamamla.Enabled = $true
  if ($TakipVeri.ContainsKey($k)) { $btnTamamla.Text = $sp.No + ". pomodoro: geri al" }
  else { $btnTamamla.Text = $sp.No + ". pomodoro tamam" }
}

# pomodoro "Tamamlandi": planin icindeki butun gorevler isaretlenir (kaynaklara Dilay Takip isler)
function PlanHepsiIsaretle($tarih, $no) {
  PlanHemenKaydet
  $key = $tarih.ToString("yyyy-MM-dd") + "|" + $no
  if (-not $PlanVeri.ContainsKey($key)) { return }
  $sat = @(([string]$PlanVeri[$key]) -split "`n")
  $deg = $false
  for ($i = 0; $i -lt $sat.Count; $i++) {
    $p = @($sat[$i] -split '\|', 3)
    if ($p.Count -ge 3 -and $p[2].Trim() -ne "" -and $p[0] -ne "1") { $sat[$i] = "1|" + $p[1] + "|" + $p[2]; $deg = $true }
  }
  if (-not $deg) { return }
  $PlanVeri[$key] = ($sat -join "`n")
  PlanKaydet
  if ($plan.Visible -and (PlanAnahtar) -eq $key) { PlanYukle }
  TakipPlanDurumYenile
}
function TamamlaTikla {
  $sp = $script:sonPom
  if (-not $sp) { return }
  $k = $sp.Hafta + "|" + $sp.Tag
  if ($TakipVeri.ContainsKey($k)) { $TakipVeri.Remove($k) } else { $TakipVeri[$k] = $true; PlanHepsiIsaretle $sp.Zaman.Date ([int]$sp.No) }
  $script:veriRev++
  TakipKaydet
  Log ("Pomodoro isareti: " + $k)
  $script:genelDk = ""
  if ((HaftaAnahtar) -eq $sp.Hafta -and $script:tkHucre.ContainsKey($sp.Tag)) {
    $script:tkYukleniyor = $true
    $script:tkHucre[$sp.Tag].Checked = $TakipVeri.ContainsKey($k)
    $script:tkYukleniyor = $false
    TakipIstatistik
  }
  TamamlaDugmeGuncelle
}

$tbNot.Add_TextChanged({ if (-not $script:tkYukleniyor) { TakipMetinYaz "NOT" $tbNot.Text } })
$tbKoc.Add_TextChanged({ if (-not $script:tkYukleniyor) { TakipMetinYaz "KOC" $tbKoc.Text } })
$btnTkOnceki.Add_Click({ if ($script:tkHafta.AddDays(-7) -ge $script:tkIlkHafta) { $script:tkHafta = $script:tkHafta.AddDays(-7); TakipHaftaYukle } })
$btnTkSonraki.Add_Click({ if ($script:tkHafta.AddDays(7) -le $script:tkSonHafta) { $script:tkHafta = $script:tkHafta.AddDays(7); TakipHaftaYukle } })
$btnTkBugun.Add_Click({ $script:tkHafta = TakipBuHafta; TakipHaftaYukle })
$takip.Add_FormClosing({ param($s, $e) if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true; $takip.Hide() } })
$script:tkYukleniyor = $false

# ================= POMODORO PLANI (alt gorevler + tik) =================
$PlanDosya = Join-Path $PSScriptRoot "plan.json"
# anahtar "2026-10-19|3" = 9 satir "yapildi|dk|gorev" (satirlar `n ile ayrilir); "AYAR|OTO" = "1"/"0"
$PlanVeri = @{}
if (Test-Path -LiteralPath $PlanDosya) {
  try {
    $j = Get-Content -LiteralPath $PlanDosya -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($pr in $j.PSObject.Properties) { $PlanVeri[$pr.Name] = [string]$pr.Value }
  } catch {
    try { Copy-Item -LiteralPath $PlanDosya -Destination ($PlanDosya + ".bak") -Force } catch { }
    Log ("plan.json okunamadi, yedeklendi: " + $_)
  }
}
$script:plTarih = (Get-Date).Date
$script:plNo = 1
$script:plYukleniyor = $true
$script:planKirli = $false
$script:planSon = Get-Date
$script:plCb = @()
$script:plDk = @()
$script:plAd = @()
$plFontN = New-Object System.Drawing.Font("Segoe UI", 11)
$plFontS = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Strikeout)

$plan = New-Object System.Windows.Forms.Form
$plan.Text = "Pomodoro Planı"
$plan.ClientSize = New-Object System.Drawing.Size(760, 660)
$plan.StartPosition = "CenterScreen"
$plan.FormBorderStyle = "FixedSingle"
$plan.MaximizeBox = $false
$plan.BackColor = $cZemin
$plan.ForeColor = $cBeyaz
$plan.Font = New-Object System.Drawing.Font("Segoe UI", 9)

$plBaslik = YeniEtiket "POMODORO PLANI" 16 8 400 30 15 $true $cBeyaz
$btnPlOnceki = YeniDugme "<" 16 46 40 32 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 12
$lblPlTarih = YeniEtiket "" 60 48 520 28 11 $true $cMavi
$lblPlTarih.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$btnPlSonraki = YeniDugme ">" 584 46 40 32 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 12
$btnPlSimdi = YeniDugme "Şimdiki / sıradaki" 630 46 114 32 ([System.Drawing.Color]::FromArgb(40, 100, 170)) 8.5
$lblPlHedef = YeniEtiket "" 16 84 728 20 9 $false $cGri
$plan.Controls.AddRange(@($plBaslik, $btnPlOnceki, $lblPlTarih, $btnPlSonraki, $btnPlSimdi, $lblPlHedef))
$plan.Controls.Add((YeniEtiket "Yapıldı" 12 110 50 18 8.5 $true $cGri))
$plan.Controls.Add((YeniEtiket "Süre" 62 110 50 18 8.5 $true $cGri))
$plan.Controls.Add((YeniEtiket "Bu pomodoroda ne yapacağım?" 142 110 400 18 8.5 $true $cGri))

for ($i = 0; $i -lt 9; $i++) {
  $y = 132 + $i * 42
  $cb = New-Object System.Windows.Forms.CheckBox
  $cb.Location = New-Object System.Drawing.Point(26, ($y + 8))
  $cb.Size = New-Object System.Drawing.Size(20, 20)
  $cb.Tag = $i
  $cb.Add_CheckedChanged({ param($s, $e) PlanTikDegisti $s })
  $tbD = New-Object System.Windows.Forms.TextBox
  $tbD.Location = New-Object System.Drawing.Point(62, ($y + 3))
  $tbD.Size = New-Object System.Drawing.Size(48, 30)
  $tbD.Font = New-Object System.Drawing.Font("Segoe UI", 11)
  $tbD.TextAlign = [System.Windows.Forms.HorizontalAlignment]::Center
  $tbD.MaxLength = 2
  $tbD.BackColor = $cPanel
  $tbD.ForeColor = $cBeyaz
  $tbD.BorderStyle = "FixedSingle"
  $tbD.Tag = $i
  $tbD.Add_TextChanged({ param($s, $e) PlanDkDegisti $s })
  $lblDk = YeniEtiket "dk" 114 ($y + 9) 24 20 9 $false $cGri
  $tbA = New-Object System.Windows.Forms.TextBox
  $tbA.Location = New-Object System.Drawing.Point(142, ($y + 3))
  $tbA.Size = New-Object System.Drawing.Size(594, 30)
  $tbA.Font = $plFontN
  $tbA.BackColor = $cPanel
  $tbA.ForeColor = $cBeyaz
  $tbA.BorderStyle = "FixedSingle"
  $tbA.Tag = $i
  $tbA.Add_TextChanged({ param($s, $e) PlanAdDegisti $s })
  $plan.Controls.AddRange(@($cb, $tbD, $lblDk, $tbA))
  $script:plCb += $cb
  $script:plDk += $tbD
  $script:plAd += $tbA
}

$lblPlToplam = YeniEtiket "Toplam: 0 / 45 dk" 16 520 400 24 12 $true $cAltin
$lblPlIlerleme = YeniEtiket "0 / 0 madde tamam" 16 548 400 22 10.5 $false $cBeyaz
$btnPlS1 = YeniDugme "20 · 20 · 5" 440 516 150 32 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 9
$btnPlS2 = YeniDugme "15 · 15 · 15" 596 516 148 32 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 9
$btnPlTemizle = YeniDugme "Bu planı temizle" 596 554 148 30 ([System.Drawing.Color]::FromArgb(120, 50, 50)) 9
$cbOtoTamam = New-Object System.Windows.Forms.CheckBox
$cbOtoTamam.Text = "Hepsi bitince pomodoroyu haftalık takipte de tamamla"
$cbOtoTamam.Location = New-Object System.Drawing.Point(16, 592)
$cbOtoTamam.Size = New-Object System.Drawing.Size(410, 24)
$cbOtoTamam.ForeColor = $cBeyaz
$cbOtoTamam.Checked = $true
if ($PlanVeri.ContainsKey("AYAR|OTO") -and $PlanVeri["AYAR|OTO"] -eq "0") { $cbOtoTamam.Checked = $false }
$btnPlTamam = YeniDugme "Tamamlandı" 440 596 304 44 ([System.Drawing.Color]::FromArgb(40, 140, 80)) 12
$plan.Controls.AddRange(@($lblPlToplam, $lblPlIlerleme, $btnPlS1, $btnPlS2, $btnPlTemizle, $cbOtoTamam, $btnPlTamam))

function PlanAnahtar { return $script:plTarih.ToString("yyyy-MM-dd") + "|" + $script:plNo }

function PlanKaydet {
  try { ($PlanVeri | ConvertTo-Json) | Set-Content -LiteralPath $PlanDosya -Encoding UTF8 } catch { Log ("Plan kaydedilemedi: " + $_) }
  $script:planKirli = $false
}

# ekrandaki 9 satiri PlanVeri'ye yaz
function PlanDegerYaz {
  $key = PlanAnahtar
  $satir = @()
  $bos = $true
  for ($i = 0; $i -lt 9; $i++) {
    $d = 0
    if ($script:plCb[$i].Checked) { $d = 1 }
    $dk = $script:plDk[$i].Text.Trim()
    $ad = ($script:plAd[$i].Text -replace '[\r\n]', ' ').Trim()
    if ($d -eq 1 -or $dk -ne "" -or $ad -ne "") { $bos = $false }
    $satir += ("{0}|{1}|{2}" -f $d, $dk, $ad)
  }
  if ($bos) { $PlanVeri.Remove($key) } else { $PlanVeri[$key] = ($satir -join "`n") }
  TakipPlanDurumYenile
}

function PlanKaydetKontrol {
  if (-not $script:planKirli) { return }
  if (((Get-Date) - $script:planSon).TotalSeconds -lt 1.5) { return }
  PlanDegerYaz
  PlanKaydet
}
function PlanHemenKaydet {
  if ($script:planKirli) { PlanDegerYaz; PlanKaydet }
}

function DkSaat($m) {
  $m = $m % 1440
  return ("{0:00}:{1:00}" -f [math]::Floor($m / 60), ($m % 60))
}

function PlanSatirGorunum($i) {
  if ($script:plCb[$i].Checked) {
    $script:plAd[$i].Font = $plFontS
    $script:plAd[$i].ForeColor = $cGri
  } else {
    $script:plAd[$i].Font = $plFontN
    $script:plAd[$i].ForeColor = $cBeyaz
  }
}

function PlanOzetGuncelle {
  $top = 0; $n = 0; $d = 0
  for ($i = 0; $i -lt 9; $i++) {
    $dk = $script:plDk[$i].Text.Trim()
    if ($dk -match '^\d+$') { $top += [int]$dk }
    if ($script:plAd[$i].Text.Trim() -ne "") {
      $n++
      if ($script:plCb[$i].Checked) { $d++ }
    }
  }
  $lblPlToplam.Text = "Toplam: $top / 45 dk"
  if ($top -eq 45) { $lblPlToplam.ForeColor = $cYesilAcik }
  elseif ($top -gt 45) { $lblPlToplam.ForeColor = $cKirmizi }
  else { $lblPlToplam.ForeColor = $cAltin }
  $lblPlIlerleme.Text = "$d / $n madde tamam"
}

function PlanBaslikGuncelle {
  $t = $script:plTarih
  $n = $script:plNo
  $gi = ([int]$t.DayOfWeek + 6) % 7
  $saat = ""
  if ($PomBas.ContainsKey("$gi|$n")) {
    $b = PomBasDk $t $n
    $saat = "  |  " + (DkSaat $b) + " - " + (DkSaat ($b + 45))
  }
  $lblPlTarih.Text = ("{0} {1} {2}  |  {3}. pomodoro{4}" -f $GunTR[$t.DayOfWeek.ToString()], $t.Day, $TakipAylar[$t.Month - 1], $n, $saat)
  $h = GunHedef $t
  $ek = ""
  if (-not (PomAktif $t $n)) { $ek = "   —   bu pomodoro bugünün hedefi dışında" }
  $lblPlHedef.Text = "Bu günün hedefi: $h pomodoro$ek"
}

function PlanYukle {
  $script:plYukleniyor = $true
  $key = PlanAnahtar
  $satirlar = @()
  if ($PlanVeri.ContainsKey($key)) { $satirlar = @(([string]$PlanVeri[$key]) -split "`n") }
  for ($i = 0; $i -lt 9; $i++) {
    $d = $false; $dk = ""; $ad = ""
    if ($i -lt $satirlar.Count -and $satirlar[$i] -ne "") {
      $p = @($satirlar[$i] -split '\|', 3)
      if ($p.Count -ge 3) { $d = ($p[0] -eq "1"); $dk = $p[1]; $ad = $p[2] }
    }
    $script:plCb[$i].Checked = $d
    $script:plDk[$i].Text = $dk
    $script:plAd[$i].Text = $ad
    PlanSatirGorunum $i
  }
  PlanBaslikGuncelle
  PlanTamamDugmeGuncelle
  $script:plYukleniyor = $false
  PlanOzetGuncelle
}

function PlanGit($tarih, $no) {
  PlanHemenKaydet
  $script:plTarih = $tarih.Date
  $script:plNo = [int]$no
  PlanYukle
}
function PlanOnceki {
  $t = $script:plTarih
  $n = $script:plNo - 1
  if ($n -lt 1) { $t = $t.AddDays(-1); $n = GunMax $t }
  $guard = 0
  while ((GunSilindiMi $t) -and $guard -lt 400) { $t = $t.AddDays(-1); $n = GunMax $t; $guard++ }
  PlanGit $t $n
}
function PlanSonraki {
  $t = $script:plTarih
  $n = $script:plNo + 1
  if ($n -gt (GunMax $t)) { $t = $t.AddDays(1); $n = 1 }
  $guard = 0
  while ((GunSilindiMi $t) -and $guard -lt 400) { $t = $t.AddDays(1); $n = 1; $guard++ }
  PlanGit $t $n
}

# su an bir pomodorodaysan o; degilse sirada olan (hedef disindakiler atlanir)
function PlanHedefBul {
  $simdi = Get-Date
  $b = SuAnBlok
  if ($b.Simdi -and ($b.Simdi.Kod -like "P?")) {
    return [pscustomobject]@{ Tarih = $b.Simdi.Zaman.Date; No = [int]$b.Simdi.Etiket }
  }
  for ($d = 0; $d -le 2; $d++) {
    $tarih = $simdi.Date.AddDays($d)
    foreach ($e in (GirisGun $tarih)) {
      if ($e.Kod -like "P?") {
        $sp = $e.Saat.Split(":")
        $z = $tarih.AddMinutes([int]$sp[0] * 60 + [int]$sp[1])
        if ($z -gt $simdi -and -not (IsinmaDisi $tarih $e.Kod $e.Etiket 0)) {
          return [pscustomobject]@{ Tarih = $tarih; No = [int]$e.Etiket }
        }
      }
    }
  }
  return [pscustomobject]@{ Tarih = $simdi.Date; No = 1 }
}

# plandaki her sey bitince haftalik takipte pomodoroyu isaretle
function PomodoroIsaretle($tarih, $no) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  if (-not $PomBas.ContainsKey("$gi|$no")) { return }
  if (IsinmaDisi $tarih "P1" $no 0) { return }
  $hf = HaftaBaslangic $tarih
  if ($hf -lt $script:tkIlkHafta -or $tarih -ge $script:sinavTYT) { return }
  $hk = $hf.ToString("yyyy-MM-dd")
  $k = $hk + "|" + $gi + "|" + $no
  if ($TakipVeri.ContainsKey($k)) { return }
  $TakipVeri[$k] = $true
  TakipKaydet
  $script:genelDk = ""
  Log ("Plandan pomodoro isareti: " + $k)
  $tag = [string]$gi + "|" + [string]$no
  if ((HaftaAnahtar) -eq $hk -and $script:tkHucre.ContainsKey($tag)) {
    $script:tkYukleniyor = $true
    $script:tkHucre[$tag].Checked = $true
    $script:tkYukleniyor = $false
    TakipIstatistik
  }
  TamamlaDugmeGuncelle
}

# bu pomodoroya plan yazilmis mi? (en az bir madde adi dolu)
function PlanVarMi($tarih, $no) {
  $k = $tarih.ToString("yyyy-MM-dd") + "|" + $no
  if (-not $PlanVeri.ContainsKey($k)) { return $false }
  foreach ($satir in (([string]$PlanVeri[$k]) -split "`n")) {
    $p = @($satir -split '\|', 3)
    if ($p.Count -ge 3 -and $p[2].Trim() -ne "") { return $true }
  }
  return $false
}
function TakipPlanDurumYenile {
  if ($takip.Visible) { TakipHucreMetinleri }
}
function PomTamamMi($tarih, $no) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  $hk = (HaftaBaslangic $tarih).ToString("yyyy-MM-dd")
  return $TakipVeri.ContainsKey($hk + "|" + $gi + "|" + $no)
}
# plan penceresindeki "Tamamlandi" tusu: haftalik takipte isaretle / geri al
function PomodoroTamamDegistir($tarih, $no) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  if (-not $PomBas.ContainsKey("$gi|$no")) { return }
  $hk = (HaftaBaslangic $tarih).ToString("yyyy-MM-dd")
  $k = $hk + "|" + $gi + "|" + $no
  if ($TakipVeri.ContainsKey($k)) { $TakipVeri.Remove($k) } else { $TakipVeri[$k] = $true; PlanHepsiIsaretle $tarih ([int]$no) }
  $script:veriRev++
  TakipKaydet
  Log ("Plandan tamamlandi tusu: " + $k)
  $script:genelDk = ""
  $tag = [string]$gi + "|" + [string]$no
  if ((HaftaAnahtar) -eq $hk -and $script:tkHucre.ContainsKey($tag)) {
    $script:tkYukleniyor = $true
    $script:tkHucre[$tag].Checked = $TakipVeri.ContainsKey($k)
    $script:tkYukleniyor = $false
    TakipIstatistik
  }
  TamamlaDugmeGuncelle
}
function PlanTamamDugmeGuncelle {
  $t = $script:plTarih
  $n = $script:plNo
  $gi = ([int]$t.DayOfWeek + 6) % 7
  $gecerli = $true
  if (-not $PomBas.ContainsKey("$gi|$n")) { $gecerli = $false }
  elseif (-not (PomAktif $t $n)) { $gecerli = $false }
  elseif ($t -ge $script:sinavTYT) { $gecerli = $false }
  elseif ((HaftaBaslangic $t) -lt $script:tkIlkHafta) { $gecerli = $false }
  if (-not $gecerli) {
    $btnPlTamam.Enabled = $false
    $btnPlTamam.Text = "Haftalık takipte sayılmaz"
    $btnPlTamam.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 66)
    return
  }
  $btnPlTamam.Enabled = $true
  if (PomTamamMi $t $n) {
    $btnPlTamam.Text = "TAMAMLANDI  (geri almak için tıkla)"
    $btnPlTamam.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 66)
  } else {
    $btnPlTamam.Text = "Tamamlandı"
    $btnPlTamam.BackColor = [System.Drawing.Color]::FromArgb(40, 140, 80)
  }
}
function PlanTamamTik {
  if ($plan.Visible) { PlanTamamDugmeGuncelle }
}
# belirli bir pomodoronun planini ac (haftalik takipten tiklayinca)
function PlanAcBelirli($tarih, $no) {
  PlanGit $tarih $no
  if (-not $plan.Visible) { $plan.Show() }
  if ($plan.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { $plan.WindowState = [System.Windows.Forms.FormWindowState]::Normal }
  $plan.Activate()
  $plan.BringToFront()
}

function PlanDegisti {
  $script:planKirli = $true
  $script:planSon = Get-Date
  PlanOzetGuncelle
}
function PlanAdDegisti($tb) {
  if ($script:plYukleniyor) { return }
  PlanDegisti
}
function PlanDkDegisti($tb) {
  if ($script:plYukleniyor) { return }
  $t = ([string]$tb.Text -replace '[^0-9]', '')
  if ($t -ne $tb.Text) { $tb.Text = $t; $tb.SelectionStart = $t.Length; return }
  PlanDegisti
}
function PlanTikDegisti($cb) {
  if ($script:plYukleniyor) { return }
  PlanSatirGorunum ([int]$cb.Tag)
  PlanDegisti
  if (-not $cb.Checked -or -not $cbOtoTamam.Checked) { return }
  $n = 0; $d = 0
  for ($i = 0; $i -lt 9; $i++) {
    if ($script:plAd[$i].Text.Trim() -ne "") { $n++; if ($script:plCb[$i].Checked) { $d++ } }
  }
  if ($n -gt 0 -and $n -eq $d) {
    PlanHemenKaydet
    PomodoroIsaretle $script:plTarih $script:plNo
  }
}

function PlanSablon($dkler) {
  for ($i = 0; $i -lt 9; $i++) {
    if ($i -lt $dkler.Count) { $script:plDk[$i].Text = [string]$dkler[$i] } else { $script:plDk[$i].Text = "" }
  }
}
function PlanTemizle {
  $c = [System.Windows.Forms.MessageBox]::Show("Bu pomodoronun planı silinsin mi?", "Pomodoro Planı", [System.Windows.Forms.MessageBoxButtons]::YesNo)
  if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
  $script:plYukleniyor = $true
  for ($i = 0; $i -lt 9; $i++) { $script:plCb[$i].Checked = $false; $script:plDk[$i].Text = ""; $script:plAd[$i].Text = ""; PlanSatirGorunum $i }
  $script:plYukleniyor = $false
  PlanDegisti
}

function PlanGoster {
  if (-not $plan.Visible) {
    $h = PlanHedefBul
    $script:plTarih = $h.Tarih
    $script:plNo = $h.No
    PlanYukle
    $plan.Show()
  }
  if ($plan.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { $plan.WindowState = [System.Windows.Forms.FormWindowState]::Normal }
  $plan.Activate()
  $plan.BringToFront()
}

$btnPlOnceki.Add_Click({ PlanOnceki })
$btnPlSonraki.Add_Click({ PlanSonraki })
$btnPlSimdi.Add_Click({ $h = PlanHedefBul; PlanGit $h.Tarih $h.No })
$btnPlS1.Add_Click({ PlanSablon @(20, 20, 5) })
$btnPlS2.Add_Click({ PlanSablon @(15, 15, 15) })
$btnPlTemizle.Add_Click({ PlanTemizle })
$btnPlTamam.Add_Click({ PlanHemenKaydet; PomodoroTamamDegistir $script:plTarih $script:plNo; PlanTamamDugmeGuncelle })
$cbOtoTamam.Add_CheckedChanged({
  if ($cbOtoTamam.Checked) { $PlanVeri["AYAR|OTO"] = "1" } else { $PlanVeri["AYAR|OTO"] = "0" }
  PlanKaydet
})
$plan.Add_FormClosing({ param($s, $e) if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true; PlanHemenKaydet; $plan.Hide() } })
$script:plYukleniyor = $false

# ================= VERI YEDEGI =================
# Her gun ilk acilista plan/takip/ayar/ilac dosyalarinin kopyasi yedek\<tarih> klasorune alinir (son 14 gun tutulur).
function VeriYedekle {
  return   # yedek klasoru tutulmuyor (Dilay istemedi)
  try {
    $kok = Join-Path $PSScriptRoot "yedek"
    $hedef = Join-Path $kok (Get-Date).ToString("yyyy-MM-dd")
    if (-not (Test-Path -LiteralPath $hedef)) {
      $var = $false
      foreach ($ad in "plan.json", "takip.json", "ayarlar.json", "ilac.json", "kapali.json", "serbest.json", "mj_sira.txt") {
        $kay = Join-Path $PSScriptRoot $ad
        if (Test-Path -LiteralPath $kay) {
          if (-not $var) { New-Item -ItemType Directory -Path $hedef -Force | Out-Null; $var = $true }
          Copy-Item -LiteralPath $kay -Destination (Join-Path $hedef $ad) -Force
        }
      }
      if ($var) { Log ("Gunluk yedek alindi: " + $hedef) }
    }
    if (Test-Path -LiteralPath $kok) {
      foreach ($d in @(Get-ChildItem -LiteralPath $kok -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -Skip 14)) {
        Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue
      }
    }
  } catch { Log ("Yedek alinamadi: " + $_) }
}
function YedekKontrol($simdi) {
  if ($Test -ne "") { return }
  $g = $simdi.ToString("yyyyMMdd")
  if ($script:yedekGun -eq $g) { return }
  $script:yedekGun = $g
  VeriYedekle
}

# ================= ILAC TAKIBI =================
# Kayit ilac.json'a yazilir (plan / takip dosyalarina dokunmaz). "yyyy-MM-dd|id" -> icilen saat ("HH:mm") ya da "var"
$IlacDosya = Join-Path $PSScriptRoot "ilac.json"
$script:IlacVeri = @{}
$script:ilacTetik = @{}
$script:ilacAktif = ""
$script:ilacDk = ""
$script:yedekGun = ""
$IlacGunSayisi = 10
if (Test-Path -LiteralPath $IlacDosya) {
  try {
    $oku = Get-Content -LiteralPath $IlacDosya -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($pr in $oku.PSObject.Properties) { $script:IlacVeri[$pr.Name] = [string]$pr.Value }
  } catch {
    Log ("ilac.json okunamadi, yedeklendi: " + $_)
    try { Copy-Item -LiteralPath $IlacDosya -Destination ($IlacDosya + ".bozuk") -Force } catch { }
  }
}
function IlacKaydet {
  try { ($script:IlacVeri | ConvertTo-Json) | Set-Content -LiteralPath $IlacDosya -Encoding UTF8 } catch { Log ("ilac.json kaydedilemedi: " + $_) }
}
function IlacAlindiMi($tarih, $id) {
  return $script:IlacVeri.ContainsKey($tarih.ToString("yyyy-MM-dd") + "|" + $id)
}
function IlacAyarla($tarih, $id, $alindi) {
  $k = $tarih.ToString("yyyy-MM-dd") + "|" + $id
  if ($alindi) {
    $v = "var"
    if ($tarih.Date -eq (Get-Date).Date) { $v = (Get-Date).ToString("HH:mm") }
    $script:IlacVeri[$k] = $v
  } elseif ($script:IlacVeri.ContainsKey($k)) {
    $script:IlacVeri.Remove($k)
  }
  IlacKaydet
  $script:veriRev++
  Log ("Ilac: " + $k + " -> " + $alindi)
  $script:ilacDk = ""
  IlacGuncelle
}

$frmIlac = New-Object System.Windows.Forms.Form
$frmIlac.Text = "İlaç Takibi"
$frmIlac.ClientSize = New-Object System.Drawing.Size((166 + $Ilaclar.Count * 182), 600)
$frmIlac.StartPosition = "CenterScreen"
$frmIlac.FormBorderStyle = "FixedSingle"
$frmIlac.MaximizeBox = $false
$frmIlac.BackColor = $cZemin
$frmIlac.ForeColor = $cBeyaz
$frmIlac.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$ilBaslik = YeniEtiket "İLAÇ TAKİBİ" 16 10 400 30 15 $true $cBeyaz
$ilAlt = YeniEtiket "Alarm saatinde Michael Jackson çalar. İçince 'İçtim' tuşuna bas. Kutuya tıklayarak da işaretleyebilir ya da geri alabilirsin." 16 42 850 36 9 $false $cGri
$ilOzet = YeniEtiket "" 16 82 850 24 11 $true $cAltin
$frmIlac.Controls.AddRange(@($ilBaslik, $ilAlt, $ilOzet))
$script:ilacBas = @()
for ($c = 0; $c -lt $Ilaclar.Count; $c++) {
  $hl = YeniEtiket "" (150 + $c * 182) 110 174 40 9 $true $cBeyaz
  $frmIlac.Controls.Add($hl)
  $script:ilacBas += $hl
}
$script:ilacHucre = @{}
$script:ilacGunEt = @()
for ($r = 0; $r -lt $IlacGunSayisi; $r++) {
  $y = 154 + $r * 42
  $lg = YeniEtiket "" 16 ($y + 6) 130 24 9.5 $false $cBeyaz
  $frmIlac.Controls.Add($lg)
  $script:ilacGunEt += $lg
  for ($c = 0; $c -lt $Ilaclar.Count; $c++) {
    $b = YeniDugme "" (150 + $c * 182) $y 174 36 ([System.Drawing.Color]::FromArgb(55, 55, 66)) 9.5
    $b.Tag = "$r|$c"
    $b.Add_Click({ param($s, $e) IlacHucreTikla $s })
    $frmIlac.Controls.Add($b)
    $script:ilacHucre["$r|$c"] = $b
  }
}

function IlacHucreTikla($b) {
  $pp = ([string]$b.Tag).Split("|")
  $d = (Get-Date).Date.AddDays(0 - [int]$pp[0])
  $id = $Ilaclar[[int]$pp[1]].Id
  IlacAyarla $d $id (-not (IlacAlindiMi $d $id))
}

function IlacGuncelle {
  $simdi = Get-Date
  $bugun = $simdi.Date
  $due = @()
  $alinan = @()
  foreach ($il in $Ilaclar) { $due += 0; $alinan += 0 }
  for ($r = 0; $r -lt $IlacGunSayisi; $r++) {
    $d = $bugun.AddDays(0 - $r)
    $gunAdi = $GunTR[$d.DayOfWeek.ToString()]
    if ($r -eq 0) {
      $script:ilacGunEt[$r].Text = "Bugün  (" + $gunAdi + ")"
      $script:ilacGunEt[$r].ForeColor = $cAltin
    } else {
      $script:ilacGunEt[$r].Text = $gunAdi + "  " + $d.ToString("dd.MM")
      $script:ilacGunEt[$r].ForeColor = $cBeyaz
    }
    for ($c = 0; $c -lt $Ilaclar.Count; $c++) {
      $il = $Ilaclar[$c]
      $k = $d.ToString("yyyy-MM-dd") + "|" + $il.Id
      $sp = (IlacSaat $il $d).Split(":")
      $z = $d.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
      $b = $script:ilacHucre["$r|$c"]
      if ($script:IlacVeri.ContainsKey($k)) {
        $v = [string]$script:IlacVeri[$k]
        if ($v -match '^\d\d:\d\d$') { $b.Text = "içildi  " + $v } else { $b.Text = "içildi" }
        $b.BackColor = [System.Drawing.Color]::FromArgb(40, 140, 80)
        if ($r -lt 7) { $due[$c] = $due[$c] + 1; $alinan[$c] = $alinan[$c] + 1 }
      } elseif ($z -le $simdi) {
        $b.Text = "İÇİLMEDİ"
        $b.BackColor = [System.Drawing.Color]::FromArgb(150, 50, 50)
        if ($r -lt 7) { $due[$c] = $due[$c] + 1 }
      } else {
        $b.Text = "bekleniyor  " + (IlacSaat $il $d)
        $b.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 66)
      }
    }
  }
  for ($c = 0; $c -lt $Ilaclar.Count; $c++) {
    $ek = ""
    if ($due[$c] -gt 0) { $ek = "   (son 7 gün %" + [int][math]::Round(100 * $alinan[$c] / $due[$c]) + ")" }
    $script:ilacBas[$c].Text = $Ilaclar[$c].Ad + "`n" + (IlacSaatMetin $Ilaclar[$c]) + $ek
  }
  $bugunAl = 0
  foreach ($il in $Ilaclar) { if (IlacAlindiMi $bugun $il.Id) { $bugunAl++ } }
  $enYakin = $null
  $enYakinZ = $null
  foreach ($il in $Ilaclar) {
    for ($d2 = 0; $d2 -le 1; $d2++) {
      $dd = $bugun.AddDays($d2)
      $sp = (IlacSaat $il $dd).Split(":")
      $z = $dd.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
      if ($z -gt $simdi -and -not (IlacAlindiMi $dd $il.Id)) {
        if ($null -eq $enYakinZ -or $z -lt $enYakinZ) { $enYakinZ = $z; $enYakin = $il }
        break
      }
    }
  }
  $ozet = ("Bugün {0} / {1} içildi" -f $bugunAl, $Ilaclar.Count)
  if ($enYakin) { $ozet = $ozet + "     |     Sıradaki: " + $enYakin.Ad + "  " + $enYakinZ.ToString("HH:mm") }
  $ilOzet.Text = $ozet
}

function IlacTik {
  if (-not $frmIlac.Visible) { return }
  $dk = (Get-Date).ToString("yyyyMMddHHmm")
  if ($script:ilacDk -eq $dk) { return }
  $script:ilacDk = $dk
  IlacGuncelle
}

function IlacGoster {
  IlacGuncelle
  $script:ilacDk = (Get-Date).ToString("yyyyMMddHHmm")
  if (-not $frmIlac.Visible) { $frmIlac.Show() }
  if ($frmIlac.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { $frmIlac.WindowState = [System.Windows.Forms.FormWindowState]::Normal }
  $frmIlac.Activate()
  $frmIlac.BringToFront()
}
$frmIlac.Add_FormClosing({ param($s, $e) if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true; $frmIlac.Hide() } })

# alarm saati: MJ calar + "Ictim" tusu. Ictim denmezse $IlacTekrarDk dakikada bir tekrar eder
function IlacTetikle($il, $tekrar) {
  $baslik = "İlaç vakti: " + $il.Ad
  $mesaj = (IlacSaat $il (Get-Date)) + " - " + $il.Ad + " içme zamanı."
  if ($tekrar -gt 0) {
    $baslik = "İlaç hatırlatma: " + $il.Ad
    $mesaj = $il.Ad + " henüz içildi diye işaretlenmedi. İçince 'İçtim' tuşuna bas."
  }
  Log ("Ilac alarmi: " + $il.Id + " tekrar=" + $tekrar)
  Bildir $baslik $mesaj
  if (-not (SesVarMi "IL")) { return }   # ses ayarlarinda "Ilac hatirlatma" kapaliysa sadece bildirim
  if ($script:tip -eq "mj") { PencereGoster $baslik $true $il.Id; return }   # MJ zaten caliyor: kesmeden "Ictim" tusunu goster
  SonrakiMj
  if ($script:mjOk) {
    $script:tip = "mj"
    $script:durdurZamani = $null
  } else {
    [System.Media.SystemSounds]::Exclamation.Play()
  }
  PencereGoster $baslik $script:mjOk $il.Id
}

function IlacKontrol($simdi) {
  $hhmm = $simdi.ToString("HH:mm")
  $gunKey = $simdi.ToString("yyyyMMdd")
  foreach ($il in $Ilaclar) {
    $sp = (IlacSaat $il $simdi).Split(":")
    $baz = $simdi.Date.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
    for ($n = 0; $n -le $IlacTekrarSayisi; $n++) {
      $z = $baz.AddMinutes($n * $IlacTekrarDk)
      if ($z.Date -ne $simdi.Date) { continue }
      if ($z.ToString("HH:mm") -ne $hhmm) { continue }
      $k = $gunKey + "|" + $il.Id + "|" + $n
      if ($script:ilacTetik.ContainsKey($k)) { continue }
      $script:ilacTetik[$k] = $true
      if ($n -gt 0 -and (IlacAlindiMi $simdi.Date $il.Id)) { continue }
      $ak = $simdi.ToString("yyyyMMddHHmm") + "|IL:" + $il.Id
      if ($n -eq 0 -and $script:atlanan.ContainsKey($ak)) {
        $script:atlanan.Remove($ak)
        AtlananKaydet
        $script:yaklasanDk = ""
        Log ("ATLANDI (tek seferlik): " + $ak)
        continue
      }
      IlacTetikle $il $n
    }
  }
}

function IlacPopupIctim {
  if ($script:ilacAktif -like "GR:*") { GorevYapildi $script:ilacAktif.Substring(3) }
  elseif ($script:ilacAktif -eq "SU") { SuEkle 1; $script:wSon = ""; WidgetGuncelle }
  elseif ($script:ilacAktif -ne "") { IlacAyarla (Get-Date).Date $script:ilacAktif $true }
  Durdur
}

# ---- rutin / yapacaklarim alarmi ----
$script:gorevTetik = @{}
function GorevYapildi($id) {
  $simdi = Get-Date
  $ds = $simdi.ToString("yyyy-MM-dd")
  $script:SerbestVeri["T|$ds|" + $id] = $simdi.ToString("HH:mm")
  # listeli rutin / mola: Tamamlandi deyince icindeki butun maddeler isaretlenir
  foreach ($g in @(GorevlerGun $simdi.Date)) {
    if ($g.Id -ne $id -or @($g.Liste).Count -eq 0) { continue }
    $mad = @(MolaMaddeler $simdi.Date $g)
    $hep = @($mad | Where-Object { -not $_.Ev } | ForEach-Object { $_.I })
    if ($hep.Count -gt 0) { $script:SerbestVeri["M|$ds|" + $id] = ($hep -join ",") }
    if (@($mad | Where-Object { $_.Ev }).Count -gt 0 -and -not $script:SerbestVeri.ContainsKey("T|$ds|ev0")) { $script:SerbestVeri["T|$ds|ev0"] = $simdi.ToString("HH:mm") }
  }
  SerbestKaydet
  $script:veriRev++
  $script:yaklasanDk = ""; $script:apiYakDk = ""
  Log ("Rutin/yapilacak yapildi: " + $id)
}
function GorevTetikle($g) {
  if ($g.Liste -and @($g.Liste).Count -gt 0) { MolaTetikle $g; return }
  $baslik = $g.Saat + "  " + $g.Ad
  $mesaj = $g.Ad + " zamanı. Yapınca 'YAPTIM' tuşuna bas."
  Log ("Rutin/yapilacak alarmi: " + $g.Id + " " + $g.Ad)
  Bildir $baslik $mesaj
  if (-not (SesVarMi "GR")) { return }
  if ($script:tip -eq "mj") { PencereGoster $baslik $true ("GR:" + $g.Id); return }
  SonrakiMj
  if ($script:mjOk) {
    $script:tip = "mj"
    $script:durdurZamani = $null
  } else {
    [System.Media.SystemSounds]::Exclamation.Play()
  }
  PencereGoster $baslik $script:mjOk ("GR:" + $g.Id)
}
# 29 Kasim 2026 Pazar deneme gunu: 08:30-14:59 arasi pomodoro, on uyari, mola ve rutin alarmlari calmaz
# 28-29 Kasim 2026 (Cumartesi, Pazar): ilac disinda hicbir alarm calmaz, mola penceresi acilmaz. Yeni program 30 Kasim Pazartesi baslar
function DenemeSessiz($an) { $d = $an.ToString("yyyy-MM-dd"); return ($d -eq "2026-11-28" -or $d -eq "2026-11-29") }
function GorevKontrol($simdi) {
  $hhmm = $simdi.ToString("HH:mm")
  if (DenemeSessiz $simdi) { return }
  if ($script:alarmBaslangicGun -and $simdi.Date -lt $script:alarmBaslangicGun) { return }
  foreach ($g in (GorevlerGun $simdi.Date)) {
    if ($g.Saat -ne $hhmm) { continue }
    $k = $simdi.ToString("yyyyMMdd") + "|" + $g.Id
    if ($script:gorevTetik.ContainsKey($k)) { continue }
    $script:gorevTetik[$k] = $true
    if (GorevYapildiMi $simdi.Date $g.Id) { continue }
    $ak = $simdi.ToString("yyyyMMddHHmm") + "|GR:" + $g.Id
    if ($script:atlanan.ContainsKey($ak)) {
      $script:atlanan.Remove($ak)
      AtlananKaydet
      $script:yaklasanDk = ""
      Log ("ATLANDI (tek seferlik): " + $ak)
      continue
    }
    GorevTetikle $g
  }
}

# ================= SERBEST MOLA (haftalik takipte, her 3 pomodoronun altindaki 4 kutu) =================
# Kutuya sag tik: etkinlik sec (1 saat). Sol tik: yapildi / geri al
$script:sbMenuZ = $null
function SerbestAyarla($z, $ad) {
  $k = SerbestKey $z
  if ($script:SerbestVeri.ContainsKey($k + "|T")) { $script:SerbestVeri.Remove($k + "|T") }
  if ($ad -eq "") {
    if ($script:SerbestVeri.ContainsKey($k)) { $script:SerbestVeri.Remove($k) }
  } else {
    $script:SerbestVeri[$k] = $ad
  }
  SerbestKaydet
  Log ("Serbest mola plani: " + $k + " = " + $ad)
  $script:yaklasanDk = ""
  if ($takip.Visible) { TakipSerbestGuncelle }
}
function SerbestYapildiDegistir($z) {
  $k = (SerbestKey $z) + "|T"
  if ($script:SerbestVeri.ContainsKey($k)) { $script:SerbestVeri.Remove($k) } else { $script:SerbestVeri[$k] = "1" }
  SerbestKaydet
  if ($takip.Visible) { TakipSerbestGuncelle }
}
function SerbestMenuSec($ad) {
  if ($null -ne $script:sbMenuZ) { SerbestAyarla $script:sbMenuZ $ad }
}
$sbMenu = New-Object System.Windows.Forms.ContextMenuStrip
foreach ($a in $SerbestAdlari) {
  $mi = $sbMenu.Items.Add($a)
  $mi.Tag = $a
  $mi.Add_Click({ param($s, $e) SerbestMenuSec ([string]$s.Tag) })
}
$sbAyrac = New-Object System.Windows.Forms.ToolStripSeparator
[void]$sbMenu.Items.Add($sbAyrac)
$miSbOzel = $sbMenu.Items.Add("Başka bir ad yaz...")
$miSbOzel.Add_Click({
  if ($null -eq $script:sbMenuZ) { return }
  $ad = KutuAdSor "Serbest mola" "Bu 1 saatte ne yapacaksın?" (SerbestPlanAdi $script:sbMenuZ) $SerbestAdlari
  if ($null -ne $ad) { SerbestAyarla $script:sbMenuZ $ad }
})
$miSbTemiz = $sbMenu.Items.Add("Planı temizle")
$miSbTemiz.Add_Click({ if ($null -ne $script:sbMenuZ) { SerbestAyarla $script:sbMenuZ "" } })

# ana pencere "Yaklasan olaylar" listesinde serbest mola satirina sag tik -> planla
$lv.Add_MouseUp({
  param($s, $e)
  if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Right) { return }
  $it = $lv.GetItemAt($e.X, $e.Y)
  if (-not $it) { return }
  if (([string]$it.Tag) -match '^(\d{12})\|S$') {
    $it.Selected = $true
    $script:sbMenuZ = [datetime]::ParseExact($Matches[1], "yyyyMMddHHmm", [System.Globalization.CultureInfo]::InvariantCulture)
    $sbMenu.Show($lv, $e.Location)
  }
})

# ---- Tepsi simgesi ----
$ni = New-Object System.Windows.Forms.NotifyIcon
$ni.Icon = [System.Drawing.SystemIcons]::Information
$ni.Text = "Polifazik Alarm (tıkla = pencereyi aç)"
$ni.Visible = $true
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miAc      = $menu.Items.Add("Pencereyi aç")
$miTakip   = $menu.Items.Add("Haftalık takip")
$miPlan    = $menu.Items.Add("Pomodoro planı")
$miIlac    = $menu.Items.Add("İlaç takibi")
$miDurdur  = $menu.Items.Add("Müziği durdur")
$miSonraki = $menu.Items.Add("Sonraki şarkı")
$miCikis   = $menu.Items.Add("Tümünü kapat (çıkış)")
$ni.ContextMenuStrip = $menu

# ---- Oynatici ve durum ----
$player = New-Object System.Windows.Media.MediaPlayer
$script:tip = ""          # "", "mj", "delta", "dongu", "kisa"
$script:acilis = Get-Date
$script:durdurZamani = $null
$script:medyaBitti = $false
$script:mjListe = @()
$script:mjIndex = 0       # SIRADAKI sarki (kalici)
$script:mjSimdi = -1      # su an calan sarki
$script:mjOk = $false
$script:calindi = @{}
$script:testIstek = $Test
$script:testBitis = $null
$script:ilkTik = $true
$script:yaklasan = @()
$script:yaklasanDk = ""
$script:gizleBildirildi = $false
$script:sonPom = $null
$script:sonPomDk = ""
$script:atlanan = @{}      # "yyyyMMddHHmm|KOD" -> $true (tek seferlik atlanan olaylar)
if (Test-Path -LiteralPath $AtlananDosya) {
  $simdiAnahtar = (Get-Date).ToString("yyyyMMddHHmm")
  try {
    foreach ($satir in (Get-Content -LiteralPath $AtlananDosya -Encoding UTF8)) {
      $t = ([string]$satir).Trim()
      if ($t -ne "" -and [string]::CompareOrdinal($t.Split("|")[0], $simdiAnahtar) -ge 0) { $script:atlanan[$t] = $true }
    }
  } catch { }
}
$player.Add_MediaEnded({ $script:medyaBitti = $true })

if (Test-Path $DurumDosya) {
  try { $script:mjIndex = [int](Get-Content $DurumDosya -TotalCount 1) } catch { $script:mjIndex = 0 }
}

$ctx = New-Object System.Windows.Forms.ApplicationContext
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1000

function Bildir($baslik, $metin) {
  $ni.BalloonTipTitle = $baslik
  $ni.BalloonTipText  = $metin
  $ni.ShowBalloonTip(10000)
}

function Bul($ad) {
  if ($ad -eq "") { return $null }
  foreach ($uz in "mp3", "wav") {
    $a = Join-Path $MuzikKlasor ($ad + "." + $uz)
    if (Test-Path -LiteralPath $a) { return $a }
  }
  return $null
}

function Cal($yol, $ses) {
  $player.Stop()
  $script:medyaBitti = $false
  $player.Open((New-Object System.Uri($yol)))
  $player.Volume = $ses
  $player.Play()
  $script:acilis = Get-Date
}

function SarkiAdi($f) { return [System.IO.Path]::GetFileNameWithoutExtension($f.Name) }

function MjYukle {
  $script:mjListe = @(Get-ChildItem -LiteralPath $MjKlasor -File -ErrorAction SilentlyContinue |
    Where-Object { @(".mp3", ".wav", ".m4a", ".wma") -contains $_.Extension.ToLower() } |
    Sort-Object Name)
  $lstMj.Items.Clear()
  $k = 0
  foreach ($f in $script:mjListe) {
    $k++
    [void]$lstMj.Items.Add(("{0:00}  {1}" -f $k, (SarkiAdi $f)))
  }
}

# MJ: dosya adi sirasina gore, kaldigi yerden; son sarkidan sonra basa doner
function SonrakiMj {
  $script:mjOk = $false
  if ($script:mjListe.Count -eq 0) { MjYukle }
  if ($script:mjListe.Count -eq 0) { Log "muzik\mj klasoru bos!"; return }
  $i = $script:mjIndex % $script:mjListe.Count
  $f = $script:mjListe[$i]
  $script:mjIndex = ($i + 1) % $script:mjListe.Count
  $script:mjSimdi = $i
  if ($Test -eq "") { try { Set-Content -Path $DurumDosya -Value $script:mjIndex -Encoding ASCII } catch {} }
  Cal $f.FullName $MjSes
  $script:durdurZamani = $null
  $lblParca.Text = "Çalıyor (" + ($i + 1) + "/" + $script:mjListe.Count + "): " + (SarkiAdi $f)
  Log ("MJ: " + $f.Name)
  $script:mjOk = $true
}

# Listeden secilen sarkiyi hemen cal
function MjSec($i) {
  if ($script:mjListe.Count -eq 0 -or $i -lt 0) { return }
  $script:mjIndex = $i
  SonrakiMj
  if ($script:mjOk) {
    $script:tip = "mj"
    $script:durdurZamani = $null
    PencereGoster "Michael Jackson" $true
  }
}

function MjPaneliGuncelle {
  if ($script:mjListe.Count -eq 0) { MjYukle }
  $n = $script:mjListe.Count
  if ($n -eq 0) { $lblMjDurum.Text = "muzik\mj klasörü boş"; return }
  if ($script:tip -eq "mj" -and $script:mjSimdi -ge 0) {
    $i = $script:mjSimdi
    $lblMjDurum.Text = "Çalıyor: " + ($i + 1) + ". " + (SarkiAdi $script:mjListe[$i])
  } else {
    $i = $script:mjIndex % $n
    $lblMjDurum.Text = "Sıradaki şarkı: " + ($i + 1) + ". " + (SarkiAdi $script:mjListe[$i])
  }
  if ($lstMj.SelectedIndex -ne $i) { $lstMj.SelectedIndex = $i }
}

function PencereGoster($baslik, $sarkiButonu, $ilac = "") {
  # icilmemis ilac penceresi acikken baska bir alarm gelirse "ICTIM" tusu kaybolmasin
  $bek = $script:ilacAktif
  if ($bek -ne "" -and $bek -notlike "GR:*" -and $bek -ne "SU" -and ($ilac -eq "" -or $ilac -like "GR:*" -or $ilac -eq "SU") -and -not (IlacAlindiMi (Get-Date).Date $bek)) {
    $ilac = $bek
    $adi = $bek; foreach ($il in $Ilaclar) { if ($il.Id -eq $bek) { $adi = $il.Ad } }
    $baslik = "İlaç vakti: " + $adi
  }
  $lblBaslik.Text = $baslik
  $btnSonraki.Visible = $sarkiButonu
  $script:ilacAktif = $ilac
  if ($ilac -ne "") {
    if ($ilac -like "GR:*") { $btnIctim.Text = "YAPTIM" }
    elseif ($ilac -eq "SU") { $btnIctim.Text = "💧 SU İÇTİM (+1)" }
    else { $btnIctim.Text = "İÇTİM" }
    $btnIctim.Visible = $true
    $form.ClientSize = New-Object System.Drawing.Size(440, 372)
    $form.AcceptButton = $btnIctim
  } else {
    $btnIctim.Visible = $false
    $form.ClientSize = New-Object System.Drawing.Size(440, 300)
    $form.AcceptButton = $btnDurdur
  }
  if (-not $form.Visible) { $form.Show() }
  $form.TopMost = $true
  $form.BringToFront()
}

function AnaGoster {
  $script:yaklasanDk = ""
  if (-not $ana.Visible) { $ana.Show() }
  if ($ana.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { $ana.WindowState = [System.Windows.Forms.FormWindowState]::Normal }
  $ana.Activate()
  $ana.BringToFront()
  ArayuzGuncelle
}

function Cikis {
  $timer.Stop()
  try { $srvTimer.Stop(); if ($script:srv) { $script:srv.Stop() } } catch { }
  PlanHemenKaydet
  $plan.Hide()
  $player.Stop()
  $player.Close()
  $form.Hide()
  $ana.Hide()
  $takip.Hide()
  $frmIlac.Hide()
  $ni.Visible = $false
  $ni.Dispose()
  $ctx.ExitThread()
}

function Durdur {
  $player.Stop()
  $player.Close()
  $script:tip = ""
  $script:durdurZamani = $null
  $form.Hide()
  $script:ilacAktif = ""
  Log "Kullanici durdurdu"
  if ($Test -ne "") { Cikis }
}

# ---- Yaklasan olaylar ----
function ZamanMetni($z) {
  $fark = ($z.Date - (Get-Date).Date).Days
  if ($fark -eq 0) { $g = "Bugün" } elseif ($fark -eq 1) { $g = "Yarın" } else { $g = $GunTR[$z.DayOfWeek.ToString()] }
  return ($g + " " + $z.ToString("HH:mm"))
}

function OlayAdi($kod, $etiket, $uyanis) {
  $t = $Turler[$kod]
  if ($kod -like "P?") { $ad = "$etiket. Pomodoro başlıyor" }
  elseif ($kod -eq "PRE") { $ad = "$etiket. Pomodoro 1 dk sonra (MJ)" }
  elseif ($kod -eq "S") { $ad = "Serbest mola ($etiket dk)" }
  else { $ad = $t[0] }
  if ($uyanis) { $ad = "UYANIŞ: " + $ad + " (MJ)" }
  return $ad
}

# Su anki blok (en son baslayan olay) ve bir sonraki blogun baslangici
function SuAnBlok {
  $simdi = Get-Date
  $onceki = $null
  $sonraki = $null
  for ($d = -1; $d -le 1; $d++) {
    $tarih = $simdi.Date.AddDays($d)
    $gun = $tarih.DayOfWeek.ToString()
    foreach ($e in (GirisGun $tarih)) {
      if ($e.Kod -eq "PRE") { continue }
      $sp = $e.Saat.Split(":")
      $z = $tarih.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
      $o = [pscustomobject]@{ Zaman = $z; Kod = $e.Kod; Etiket = $e.Etiket }
      if ($z -le $simdi) { $onceki = $o }
      elseif (-not $sonraki) { $sonraki = $o }
    }
  }
  return [pscustomobject]@{ Simdi = $onceki; Sonraki = $sonraki }
}

function Yapilacak($kod) {
  $k = $kod
  if ($kod -like "P?") { $k = "P" }
  if ($YapilacakMetin.ContainsKey($k)) { return $YapilacakMetin[$k] }
  return ""
}

function BlokAdi($kod, $etiket) {
  if ($kod -like "P?") { return "$etiket. Pomodoro" }
  if ($kod -eq "S") { return "Serbest mola ($etiket dk)" }
  return $Turler[$kod][0]
}

function YaklasanlariHesapla {
  $simdi = Get-Date
  $l = New-Object System.Collections.ArrayList
  for ($d = 0; $d -le 7; $d++) {
    $tarih = $simdi.Date.AddDays($d)
    $gun = $tarih.DayOfWeek.ToString()
    foreach ($e in (GirisGun $tarih)) {
      $sp = $e.Saat.Split(":")
      $z = $tarih.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
      if ($z -le $simdi) { continue }
      if ($script:alarmBaslangicGun -and $z.Date -lt $script:alarmBaslangicGun) { continue }
      if (IsinmaDisi $tarih $e.Kod $e.Etiket $e.PomNo $e.Saat) { continue }
      $uy = $Uyanis.ContainsKey("$gun $($e.Saat)")
      $uyEf = ($uy -and (SesVarMi "UYANIS"))
      $mj = ($uyEf -or ($e.Kod -eq "PRE" -and (SesVarMi "PRE")))
      $ses = ($mj -or ($e.Kod -ne "PRE" -and (SesVarMi $e.Kod)))
      $ad = OlayAdi $e.Kod $e.Etiket $uyEf
      if ($e.Kod -eq "S") { $spl = SerbestPlanAdi $z; if ($spl -ne "") { $ad = "Serbest mola: " + $spl + " (1 saat)" } }
      if ($e.Kod -eq "TM") { $ad = TemizlikBaslik $tarih }
      $ak = $z.ToString("yyyyMMddHHmm") + "|" + $e.Kod
      $atla = $script:atlanan.ContainsKey($ak)
      if ($atla) { $ses = $false; $mj = $false }
      [void]$l.Add([pscustomobject]@{ Zaman = $z; Kod = $e.Kod; Ad = $ad; Ses = $ses; MJ = $mj; Anahtar = $ak; Atlandi = $atla })
      if ($l.Count -ge 60) { break }
    }
    if ($l.Count -ge 60) { break }
  }
  $ilSes = (SesVarMi "IL")
  foreach ($il in $Ilaclar) {
    for ($d = 0; $d -le 7; $d++) {
      $sp = (IlacSaat $il $simdi.Date.AddDays($d)).Split(":")
      $z = $simdi.Date.AddDays($d).AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
      if ($z -le $simdi) { continue }
      if ($script:alarmBaslangicGun -and $z.Date -lt $script:alarmBaslangicGun) { continue }
      $ak = $z.ToString("yyyyMMddHHmm") + "|IL:" + $il.Id
      $atla = $script:atlanan.ContainsKey($ak)
      [void]$l.Add([pscustomobject]@{ Zaman = $z; Kod = "IL"; Ad = ("İLAÇ: " + $il.Ad); Ses = ($ilSes -and -not $atla); MJ = ($ilSes -and -not $atla); Anahtar = $ak; Atlandi = $atla })
    }
  }
  $suSes = (SesVarMi "SU")
  $suBugun = SuSay
  for ($d = 0; $d -le 7; $d++) {
    $tarih = $simdi.Date.AddDays($d)
    if ($script:alarmBaslangicGun -and $tarih -lt $script:alarmBaslangicGun) { continue }
    if (-not (YeniProgramMi $tarih)) { continue }
    for ($si = 0; $si -lt $SuSaatleri.Count; $si++) {
      if ($d -eq 0 -and $suBugun -ge ($si + 1)) { continue }
      $sp = $SuSaatleri[$si].Split(":")
      $z = $tarih.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
      if ($z -le $simdi) { continue }
      $ak = $z.ToString("yyyyMMddHHmm") + "|SU:" + $si
      $atla = $script:atlanan.ContainsKey($ak)
      [void]$l.Add([pscustomobject]@{ Zaman = $z; Kod = "SU"; Ad = ("💧 SU: " + ($si + 1) + ". bardak"); Ses = ($suSes -and -not $atla); MJ = $false; Anahtar = $ak; Atlandi = $atla })
    }
  }
  try {
    $grSes = (SesVarMi "GR")
    for ($d = 0; $d -le 7; $d++) {
      $tarih = $simdi.Date.AddDays($d)
      if ($script:alarmBaslangicGun -and $tarih -lt $script:alarmBaslangicGun) { continue }
      foreach ($g in (GorevlerGun $tarih)) {
        if ($g.Saat -eq "") { continue }
        $sp = $g.Saat.Split(":")
        $z = $tarih.AddHours([int]$sp[0]).AddMinutes([int]$sp[1])
        if ($z -le $simdi -or (GorevYapildiMi $tarih $g.Id)) { continue }
        $ak = $z.ToString("yyyyMMddHHmm") + "|GR:" + $g.Id
        $atla = $script:atlanan.ContainsKey($ak)
        $on = "Yapacağım: "
        if ($g.Tur -eq "R") { $on = "Rutin: " }
        [void]$l.Add([pscustomobject]@{ Zaman = $z; Kod = "GR"; Ad = ($on + $g.Ad); Ses = ($grSes -and -not $atla); MJ = ($grSes -and -not $atla); Anahtar = $ak; Atlandi = $atla })
      }
    }
  } catch { Log ("Rutin listesi hatasi: " + $_) }
  $script:yaklasan = @($l | Sort-Object Zaman)
}

function AtlananKaydet {
  try { Set-Content -LiteralPath $AtlananDosya -Value @($script:atlanan.Keys) -Encoding UTF8 } catch { Log ("Atlanan kaydedilemedi: " + $_) }
}

function AtlaDugmeGuncelle {
  if ($lv.SelectedItems.Count -eq 0) {
    $btnAtla.Enabled = $false
    $btnAtla.Text = "Atlamak için listeden bir olay seç"
    return
  }
  $k = [string]$lv.SelectedItems[0].Tag
  $btnAtla.Enabled = $true
  if ($script:atlanan.ContainsKey($k)) { $btnAtla.Text = "Atlamayı geri al" }
  else { $btnAtla.Text = "Seçili alarmı atla (tek seferlik)" }
}

function AtlaDegistir {
  if ($lv.SelectedItems.Count -eq 0) { return }
  $k = [string]$lv.SelectedItems[0].Tag
  if ($script:atlanan.ContainsKey($k)) { $script:atlanan.Remove($k) } else { $script:atlanan[$k] = $true }
  AtlananKaydet
  Log ("Atla/geri al: " + $k)
  $script:yaklasanDk = ""
  ArayuzGuncelle
}

function ArayuzGuncelle {
  if (-not $ana.Visible) { return }
  $simdi = Get-Date
  $dk = $simdi.ToString("yyyyMMddHHmm")
  if ($script:yaklasanDk -ne $dk) {
    $script:yaklasanDk = $dk
    YaklasanlariHesapla
    $secTag = $null
    if ($lv.SelectedItems.Count -gt 0) { $secTag = [string]$lv.SelectedItems[0].Tag }
    $topIdx = 0
    if ($lv.TopItem) { $topIdx = $lv.TopItem.Index }
    $lv.BeginUpdate()
    $lv.Items.Clear()
    $n = 0
    foreach ($o in $script:yaklasan) {
      $sesM = "sadece bildirim"
      if ($o.Ses) { $sesM = "ses" }
      $adG = $o.Ad
      if ($o.Atlandi) { $sesM = "ATLANDI"; $adG = "(atlandı) " + $o.Ad }
      $zm = ZamanMetni $o.Zaman
      $it = New-Object System.Windows.Forms.ListViewItem($zm)
      [void]$it.SubItems.Add($adG)
      [void]$it.SubItems.Add($sesM)
      $it.Tag = $o.Anahtar
      if ($o.Kod -eq "IL" -and $o.Ses) { $it.ForeColor = $cIlac } elseif ($o.Kod -eq "SU" -and $o.Ses) { $it.ForeColor = $cMavi } elseif ($o.MJ) { $it.ForeColor = $cAltin } elseif ($o.Ses) { $it.ForeColor = $cBeyaz } else { $it.ForeColor = $cGri }
      [void]$lv.Items.Add($it)
      if ($secTag -and $o.Anahtar -eq $secTag) { $it.Selected = $true }
      $n++
      if ($n -ge 16) { break }
    }
    if ($topIdx -gt 0 -and $lv.Items.Count -gt $topIdx) { try { $lv.TopItem = $lv.Items[$topIdx] } catch { } }
    $lv.EndUpdate()
    AtlaDugmeGuncelle
  }

  $ilkAlarm = $null
  $ilkOlay = $null
  foreach ($o in $script:yaklasan) {
    if ($o.Zaman -le $simdi) { continue }
    if ($o.Atlandi) { continue }
    if (-not $ilkOlay) { $ilkOlay = $o }
    if ($o.Ses) { $ilkAlarm = $o; break }
  }
  if ($ilkAlarm) {
    $ts = $ilkAlarm.Zaman - $simdi
    $sa = [int][math]::Floor($ts.TotalHours)
    $lblGeriSayim.Text = ("{0:00}:{1:00}:{2:00}" -f $sa, $ts.Minutes, $ts.Seconds)
    $zm = ZamanMetni $ilkAlarm.Zaman
    $lblSonrakiOlay.Text = $zm + "  —  " + $ilkAlarm.Ad
    if ($ilkAlarm.Kod -eq "IL") { $lblGeriSayim.ForeColor = $cIlac; $lblSonrakiOlay.ForeColor = $cIlac }
    else { $lblGeriSayim.ForeColor = $cMavi; $lblSonrakiOlay.ForeColor = $cBeyaz }
  } else {
    $lblGeriSayim.ForeColor = $cMavi
    $lblSonrakiOlay.ForeColor = $cBeyaz
    $lblGeriSayim.Text = "--:--:--"
    $lblSonrakiOlay.Text = "Yaklaşan sesli alarm yok"
  }
  if ($ilkOlay) {
    $zm = ZamanMetni $ilkOlay.Zaman
    $ek = ""
    if (-not $ilkOlay.Ses) { $ek = "   (sadece bildirim)" }
    $lblBildirim.Text = "Sonraki bildirim: " + $zm + "  —  " + $ilkOlay.Ad + $ek
  } else {
    $lblBildirim.Text = ""
  }
  TamamlaDugmeGuncelle
  GenelEtiketGuncelle
  $b = SuAnBlok
  if ($b.Simdi -and $b.Sonraki) {
    $ad = BlokAdi $b.Simdi.Kod $b.Simdi.Etiket
    $kal = $b.Sonraki.Zaman - $simdi
    $sa = [int][math]::Floor($kal.TotalHours)
    $kalM = "{0:00}:{1:00}:{2:00}" -f $sa, $kal.Minutes, $kal.Seconds
    $yap = Yapilacak $b.Simdi.Kod
    if ($b.Simdi.Kod -eq "S") { $spl = SerbestPlanAdi $b.Simdi.Zaman; if ($spl -ne "") { $ad = "Serbest mola: " + $spl; $yap = "1 saat: " + $spl } }
    if ($b.Simdi.Kod -eq "TM") { $ad = TemizlikBaslik $b.Simdi.Zaman.Date; $td = TemizlikDetay $b.Simdi.Zaman.Date; if ($td -ne "") { $yap = $td } }
    if (GunSilindiMi $b.Simdi.Zaman.Date) { $ad = "Bu gün silindi"; $yap = "Bu gün takipten silindi: alarm yok" }
    elseif (IsinmaDisi $b.Simdi.Zaman.Date $b.Simdi.Kod $b.Simdi.Etiket 0 ($b.Simdi.Zaman.ToString("HH:mm"))) { $ad = $ad + " (bugünkü hedef dışı)"; $yap = "Bugün hedefin dışında: dinlen / serbest" }
    $lblSuAnAd.Text = $ad
    $lblSuAnDetay.Text = $b.Simdi.Zaman.ToString("HH:mm") + " - " + $b.Sonraki.Zaman.ToString("HH:mm") + "   |   kalan " + $kalM + "   |   " + $yap + "   |   saat " + $simdi.ToString("HH:mm:ss")
  } else {
    $lblSuAnAd.Text = "-"
    $lblSuAnDetay.Text = "saat " + $simdi.ToString("HH:mm:ss")
  }
  MjPaneliGuncelle
}

# ---- Olay tetikleme ----
function Tetikle($kod, $uyanis, $etiket) {
  $t = $Turler[$kod]
  if (-not $t) { return }
  if (DenemeSessiz (Get-Date)) { Log "Deneme gunu, calmadi: $kod $etiket"; return }
  Log "Olay: $kod  etiket=$etiket  uyanis=$uyanis"
  if ($kod -eq "O" -and $PlanOtomatikAc) { PlanGoster }
  $uykuBasi = @("C", "N", "R", "H") -contains $kod
  # ayarlardan: uyanista MJ kapaliysa uyanis normal olay gibi davranir
  $uyanis = ($uyanis -and (SesVarMi "UYANIS"))
  $mjBaslat = ($uyanis -or ($kod -eq "PRE" -and (SesVarMi "PRE")))

  # basliga / mesaja etiketi isle (pomodoro no, serbest mola suresi)
  $baslik = $t[0]
  $mesaj  = $t[1]
  if ($etiket -ne "") {
    if ($kod -like "P?") { $baslik = "$etiket. Pomodoro" }
    elseif ($kod -eq "PRE") { $baslik = "Pomodoro 1 dk sonra: $etiket. Pomodoro" }
    else { $mesaj = $mesaj.Replace("@", $etiket) }
  } elseif ($mesaj.Contains("@")) {
    $mesaj = $mesaj.Replace("@", "30")
  }
  if ($kod -eq "S") {
    $spl = SerbestPlanAdi (Get-Date)
    if ($spl -ne "") { $baslik = "Serbest Mola: " + $spl; $mesaj = "1 saat serbest zaman: " + $spl + "." }
  }
  if ($kod -eq "TM") {
    $baslik = TemizlikBaslik (Get-Date).Date
    $td = TemizlikDetay (Get-Date).Date
    if ($td -ne "") { $mesaj = $td }
  }

  # MJ calarken (uyku baslangici disindaki) olaylar muzigi kesmez, sadece bildirim gelir
  if ($script:tip -eq "mj" -and -not $mjBaslat -and -not $uykuBasi) {
    Bildir $baslik $mesaj
    return
  }

  # --- MJ baslatan olaylar: Core/Recovery'den UYANIS ve POMODORO'DAN 5 DK ONCE ---
  if ($mjBaslat) {
    if ($uyanis) { $baslik = "Uyanma vakti! " + $baslik }
    Bildir $baslik $mesaj
    if ($script:tip -eq "mj") { return }   # zaten caliyor, kesmeden devam
    SonrakiMj
    if ($script:mjOk) {
      $script:tip = "mj"
      $script:durdurZamani = $null
      PencereGoster $baslik $true
    } else {
      [System.Media.SystemSounds]::Exclamation.Play()
    }
    return
  }

  # --- Bu tur icin ses kapali: sadece bildirim ---
  if ($kod -eq "PRE" -or -not (SesVarMi $kod)) {
    Bildir $baslik $mesaj
    if ($uykuBasi) {   # uyku basliyorsa calan muzik yine de durur
      $player.Stop(); $script:tip = ""; if ($script:ilacAktif -eq "" -or $script:ilacAktif -like "GR:*") { $form.Hide() }
    }
    return
  }

  Bildir $baslik $mesaj
  # onceki muzik (delta / dongu) birakilir
  $player.Stop()
  $script:tip = ""
  if ($script:ilacAktif -eq "" -or $script:ilacAktif -like "GR:*") { $form.Hide() }

  # --- NP Hazirlik: Delta dalgalari ---
  if ($kod -eq "H") {
    $d = Bul "delta"
    if ($d) {
      Cal $d $DeltaSes
      $script:tip = "delta"
      $script:durdurZamani = $null
      $lblParca.Text = "Delta dalgaları (2 Hz) çalıyor"
      PencereGoster "Uykuya hazırlık + diş" $false
    } else {
      [System.Media.SystemSounds]::Exclamation.Play()
    }
    return
  }

  # --- Diger olaylar: kisa ses / dongu ---
  $dosya = Bul $t[2]
  if ($dosya) {
    Cal $dosya $DigerSes
    if ($t[3] -eq 1) { $script:tip = "dongu"; $script:durdurZamani = $null }
    else { $script:tip = "kisa"; $script:durdurZamani = $null }
    # her calan alarmda DURDUR penceresi (meditasyon / uyku sesleri dahil)
    $lblParca.Text = $mesaj
    PencereGoster $baslik $false
  } else {
    [System.Media.SystemSounds]::Exclamation.Play()
  }
}

function Kontrol {
  $simdi = Get-Date
  YedekKontrol $simdi

  # DURDUR.vbs'den kapatma istegi
  if (Test-Path -LiteralPath $DurdurBayrak) {
    Remove-Item -LiteralPath $DurdurBayrak -Force -ErrorAction SilentlyContinue
    Log "Kapatma istegi alindi (durdur.flag)"
    Cikis
    return
  }
  # ALARM.vbs'den "pencereyi goster" istegi
  if (Test-Path -LiteralPath $GosterBayrak) {
    Remove-Item -LiteralPath $GosterBayrak -Force -ErrorAction SilentlyContinue
    AnaGoster
  }
  if ($script:ilkTik) {
    $script:ilkTik = $false
    if ($Test -eq "" -and $Sessiz) { Bildir "Polifazik Alarm çalışıyor" "Arka planda çalışıyor. Pencere için tepsi simgesine tıkla." }
  }

  # test istegi (ilk tikta)
  if ($script:testIstek -ne "") {
    $ti = $script:testIstek
    $script:testIstek = ""
    if ($ti -eq "W") { Tetikle "O" $true "" }
    elseif ($ti -eq "PRE") { Tetikle "PRE" $false "26" }
    else {
      if (-not $Turler.ContainsKey($ti)) { $ti = "P1" }
      Tetikle $ti $false ""
      if ($ti -ne "H") { $script:testBitis = (Get-Date).AddSeconds(25) }
    }
    return
  }
  if ($script:testBitis -and $simdi -gt $script:testBitis) { Cikis; return }

  if ($script:durdurZamani -and $simdi -gt $script:durdurZamani) {
    $player.Stop(); $player.Close(); $script:tip = ""; $script:durdurZamani = $null
    if ($script:ilacAktif -eq "") { $form.Hide() }
  }

  # parca bitti mi? (MJ -> siradaki sarki, delta/dongu -> basa sar)
  if (@("mj", "delta", "dongu") -contains $script:tip) {
    $gec = ($simdi - $script:acilis).TotalSeconds
    $bitti = $false
    if ($script:medyaBitti -and $gec -gt 2) { $bitti = $true }
    elseif ($player.NaturalDuration.HasTimeSpan) {
      if ($gec -gt 2 -and $player.Position -ge ($player.NaturalDuration.TimeSpan - [TimeSpan]::FromMilliseconds(400))) { $bitti = $true }
    }
    elseif ($gec -gt 8) { $bitti = $true }   # dosya acilamadi
    if ($bitti) {
      if ($script:tip -eq "mj") { SonrakiMj }
      else { $script:medyaBitti = $false; $player.Position = [TimeSpan]::Zero; $player.Play(); $script:acilis = Get-Date }
    }
  }

  if ($Test -ne "") { return }
  if ($script:alarmBaslangicGun -and $simdi.Date -lt $script:alarmBaslangicGun) { return }   # alarm baslangic tarihinden once calmaz

  # zamanlayici
  $gun = $simdi.DayOfWeek.ToString()
  $hhmm = $simdi.ToString("HH:mm")
  $anahtar = $simdi.ToString("yyyyMMdd") + $hhmm
  if (-not $script:calindi.ContainsKey($anahtar)) {
    $script:calindi[$anahtar] = $true
    foreach ($e in (GirisGun $simdi.Date)) {
      if ($e.Saat -eq $hhmm) {
        if (IsinmaDisi $simdi.Date $e.Kod $e.Etiket $e.PomNo $e.Saat) { Log ("Hedef disi, atlandi: " + $e.Kod + " " + $e.Etiket); continue }
        $ak = $simdi.ToString("yyyyMMddHHmm") + "|" + $e.Kod
        if ($script:atlanan.ContainsKey($ak)) {
          $script:atlanan.Remove($ak)
          AtlananKaydet
          $script:yaklasanDk = ""
          Log ("ATLANDI (tek seferlik): " + $ak)
          continue
        }
        Tetikle $e.Kod ($Uyanis.ContainsKey("$gun $hhmm")) $e.Etiket
      }
    }
  }
  IlacKontrol $simdi
  try { GorevKontrol $simdi } catch { Log ("GorevKontrol hatasi: " + $_) }
  try { SuKontrol $simdi } catch { Log ("SuKontrol hatasi: " + $_) }
}

# ---- Olaylar ----
$btnDurdur.Add_Click({ Durdur })
$btnSonraki.Add_Click({ if ($script:tip -eq "mj") { SonrakiMj } })
$btnMjDurdur.Add_Click({ Durdur })
$btnMjSonraki.Add_Click({
  if ($script:tip -eq "mj") { SonrakiMj }
  else { MjSec ($script:mjIndex % [math]::Max(1, $script:mjListe.Count)) }
})
$btnKapat.Add_Click({
  $c = [System.Windows.Forms.MessageBox]::Show($ana, "Alarm tamamen kapanacak: müzik durur ve yeniden açana kadar HİÇBİR alarm çalmaz.`n`nKapatılsın mı?", "Tümünü kapat", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
  if ($c -eq [System.Windows.Forms.DialogResult]::Yes) { Cikis }
})
$btnPlan.Add_Click({ PlanGoster })
$btnAtla.Add_Click({ AtlaDegistir })
$lv.Add_SelectedIndexChanged({ AtlaDugmeGuncelle })
$lstMj.Add_DoubleClick({ if ($lstMj.SelectedIndex -ge 0) { MjSec $lstMj.SelectedIndex } })
$miAc.Add_Click({ AnaGoster })
$miTakip.Add_Click({ TakipGoster })
$miPlan.Add_Click({ PlanGoster })
$btnTakip.Add_Click({ TakipGoster })
$btnIlac.Add_Click({ IlacGoster })
$miIlac.Add_Click({ IlacGoster })
$btnIctim.Add_Click({ IlacPopupIctim })
$btnTamamla.Add_Click({ TamamlaTikla })
$miDurdur.Add_Click({ Durdur })
$miSonraki.Add_Click({ if ($script:tip -eq "mj") { SonrakiMj } })
$miCikis.Add_Click({ Cikis })
$ni.Add_MouseClick({ param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { UygulamaAc } })
$ni.Add_BalloonTipClicked({ UygulamaAc })
$form.Add_FormClosing({ param($s, $e) if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true; Durdur } })
$ana.Add_FormClosing({
  param($s, $e)
  if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) {
    $e.Cancel = $true
    $ana.Hide()
    if (-not $script:gizleBildirildi) {
      $script:gizleBildirildi = $true
      Bildir "Alarm arka planda çalışıyor" "Pencereyi açmak için tepsi simgesine tıkla. Tamamen kapatmak için pencerede TÜMÜNÜ KAPAT."
    }
  }
})
# ================= YKS APP KOPRUSU =================
# Birlesik "YKS App" (yks-app\index.html) bu yerel kopru ile alarm verilerini okur / yazar.
# Sadece bu bilgisayardan (127.0.0.1) erisilir. Veriler yine ayni json dosyalarina kaydedilir.
$AppPort = 47800
$AppKlasor = Join-Path (Split-Path $PSScriptRoot -Parent) "yks-app"
$AppHtml = Join-Path $AppKlasor "index.html"
$script:veriRev = 1
$script:apiYakDk = ""
$script:srv = $null
$script:apiDepo = @{ plan = $PlanVeri; takip = $TakipVeri; kapali = $script:KutuOzel; serbest = $script:SerbestVeri; ses = $SesAyar; ilac = $script:IlacVeri; atlanan = $script:atlanan }

function UygulamaAc {
  $tar = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
    "$env:LocalAppData\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
  if (-not $tar) { AnaGoster; return }
  # Dilay Takip (internetten acilir); eski yks-app artik kullanilmiyor
  $url = "https://diars427.github.io/dilay-takip/"
  try { Start-Process -FilePath $tar -ArgumentList ('--app="' + $url + '"') } catch { Log ("Uygulama acilamadi: " + $_); AnaGoster }
}

function ApiVeri {
  $prog = [ordered]@{}
  foreach ($g in $SiraGun) {
    $l = @()
    foreach ($e in $Giris[$g]) { $l += [ordered]@{ s = $e.Saat; k = $e.Kod; e = $e.Etiket; p = $e.PomNo } }
    $prog[$g] = $l
  }
  $progO = [ordered]@{}
  foreach ($g in $SiraGun) { $l = @(); foreach ($e in $GirisOnceki[$g]) { $l += [ordered]@{ s = $e.Saat; k = $e.Kod; e = $e.Etiket; p = $e.PomNo } }; $progO[$g] = $l }
  $progE = [ordered]@{}
  foreach ($g in $SiraGun) { $l = @(); foreach ($e in $GirisEski[$g]) { $l += [ordered]@{ s = $e.Saat; k = $e.Kod; e = $e.Etiket; p = $e.PomNo } }; $progE[$g] = $l }
  $tn = @{}
  foreach ($k in $Turler.Keys) { $tn[$k] = $Turler[$k][0] }
  $o = [ordered]@{
    rev = $script:veriRev
    plan = $PlanVeri; takip = $TakipVeri; kapali = $script:KutuOzel; serbest = $script:SerbestVeri
    ses = $SesAyar; ilac = $script:IlacVeri; atlanan = @($script:atlanan.Keys)
    ayar = [ordered]@{
      takipBaslangic = $TakipBaslangic; programBaslangic = $ProgramBaslangic; sinavTYT = $script:sinavTYT.ToString("yyyy-MM-dd"); sinavAYT = $script:sinavAYT.ToString("yyyy-MM-dd")
      isinma = $IsinmaHedef; varsayilanSessiz = $VarsayilanSessiz; ilaclar = @($Ilaclar | ForEach-Object { [ordered]@{ Id = $_.Id; Saat = $_.Saat; Ad = $_.Ad; SaatYeni = [string]$IlacYeniSaat[$_.Id] } }); ilacTekrarDk = $IlacTekrarDk; ilacTekrarSayisi = $IlacTekrarSayisi
      kutuAdlari = $KutuAdlari; gunAdlari = $GunAdlari; serbestAdlari = $SerbestAdlari; ayarListesi = $AyarListesi
    }
    program = $prog; programOnceki = $progO; programOncekiBit = "2026-11-30"; programEski = $progE; yeniProgramBas = $YeniProgramBas; uyanis = @($Uyanis.Keys); turler = $tn; yapilacak = $YapilacakMetin
  }
  return ($o | ConvertTo-Json -Depth 6 -Compress)
}

function ApiDurum {
  $simdi = Get-Date
  $dk = $simdi.ToString("yyyyMMddHHmm")
  if ($script:apiYakDk -ne $dk) { $script:apiYakDk = $dk; YaklasanlariHesapla }
  GenelVerimGuncelle
  SonPomGuncelle
  $su = $null
  $b = SuAnBlok
  if ($b.Simdi -and $b.Sonraki) {
    $ad = BlokAdi $b.Simdi.Kod $b.Simdi.Etiket
    $yap = Yapilacak $b.Simdi.Kod
    if ($b.Simdi.Kod -eq "S") { $spl = SerbestPlanAdi $b.Simdi.Zaman; if ($spl -ne "") { $ad = "Serbest mola: " + $spl; $yap = "1 saat: " + $spl } }
    if ($b.Simdi.Kod -eq "TM") { $ad = TemizlikBaslik $b.Simdi.Zaman.Date; $td = TemizlikDetay $b.Simdi.Zaman.Date; if ($td -ne "") { $yap = $td } }
    if (GunSilindiMi $b.Simdi.Zaman.Date) { $ad = "Bu gün silindi"; $yap = "Bu gün takipten silindi: alarm yok" }
    elseif (IsinmaDisi $b.Simdi.Zaman.Date $b.Simdi.Kod $b.Simdi.Etiket 0 ($b.Simdi.Zaman.ToString("HH:mm"))) { $ad = $ad + " (bugünkü hedef dışı)"; $yap = "Bugün hedefin dışında: dinlen / serbest" }
    $su = [ordered]@{ ad = $ad; yap = $yap; kod = $b.Simdi.Kod; etiket = $b.Simdi.Etiket; bas = $b.Simdi.Zaman.ToString("s"); son = $b.Sonraki.Zaman.ToString("s") }
  }
  $yak = @()
  foreach ($o in $script:yaklasan) {
    if ($o.Zaman -le $simdi) { continue }
    $yak += [ordered]@{ z = $o.Zaman.ToString("s"); kod = $o.Kod; ad = $o.Ad; ses = [bool]$o.Ses; mj = [bool]$o.MJ; k = $o.Anahtar; atla = [bool]$o.Atlandi }
    if ($yak.Count -ge 30) { break }
  }
  $sp = $null
  if ($script:sonPom -and ((Get-Date) - $script:sonPom.Zaman).TotalHours -le 4) { $sp = [ordered]@{ hafta = $script:sonPom.Hafta; tag = $script:sonPom.Tag; no = [string]$script:sonPom.No } }
  $g = $script:genel
  $gn = $null
  if ($g) { $gn = [ordered]@{ due = $g.Due; done = $g.Done; plan = $g.Plan; planDone = $g.PlanDone } }
  if ($script:mjListe.Count -eq 0) { MjYukle }
  $mj = @()
  foreach ($f in $script:mjListe) { $mj += (SarkiAdi $f) }
  $o = [ordered]@{
    ok = $true; rev = $script:veriRev; simdi = $simdi.ToString("s"); suAn = $su; yaklasan = $yak; sonPom = $sp; genel = $gn
    sinavTYT = $script:sinavTYT.ToString("yyyy-MM-dd"); sinavAYT = $script:sinavAYT.ToString("yyyy-MM-dd"); programBaslangic = $ProgramBaslangic
    tip = $script:tip; mjSimdi = $script:mjSimdi; mjIndex = $script:mjIndex; mj = $mj
    popup = [bool]$form.Visible; popupBaslik = $lblBaslik.Text; parca = $lblParca.Text; ilacAktif = $script:ilacAktif
    wDers = [bool]$wid.Visible; wMola = [bool]$mw.Visible
  }
  return ($o | ConvertTo-Json -Depth 5 -Compress)
}

function ApiDegerCevir($s, $v) {
  if ($s -eq "ses") { return [bool]$v }
  if ($s -eq "atlanan") { return $true }
  if ($s -eq "takip" -and $v -is [bool]) { return $true }
  return [string]$v
}

function ApiSet($body) {
  $j = $body | ConvertFrom-Json
  $degisen = @()
  $ops = @($j.ops)
  if ($plan.Visible) { PlanHemenKaydet }
  foreach ($op in $ops) {
    $s = [string]$op.s
    if (-not $script:apiDepo.ContainsKey($s)) { continue }
    $h = $script:apiDepo[$s]
    if ($null -ne $op.tum) {
      # tum depoyu degistir (yedekten geri yukleme)
      $h.Clear()
      foreach ($pr in $op.tum.PSObject.Properties) { $h[$pr.Name] = ApiDegerCevir $s $pr.Value }
    } else {
      $k = [string]$op.k
      if ($k -eq "") { continue }
      if ($null -eq $op.v) { if ($h.ContainsKey($k)) { $h.Remove($k) } }
      else { $h[$k] = ApiDegerCevir $s $op.v }
    }
    if ($degisen -notcontains $s) { $degisen += $s }
  }
  foreach ($s in $degisen) {
    switch ($s) {
      "plan" { PlanKaydet }
      "takip" { TakipKaydet }
      "kapali" { KutuKaydet }
      "serbest" { SerbestKaydet }
      "ses" { AyarKaydet }
      "ilac" { IlacKaydet }
      "atlanan" { AtlananKaydet }
    }
  }
  if ($degisen.Count -gt 0) {
    $script:veriRev++
    $script:genelDk = ""; $script:yaklasanDk = ""; $script:apiYakDk = ""; $script:ilacDk = ""; $script:sonPomDk = ""
    if ($degisen -contains "ses") {
      $script:yukleniyor = $true
      for ($i = 0; $i -lt $AyarListesi.Count; $i++) { $script:ayarCb[$i].Checked = (SesVarMi $AyarListesi[$i].K) }
      $script:yukleniyor = $false
    }
    if ($takip.Visible) { TakipHaftaYukle }
    if ($plan.Visible) { $script:planKirli = $false; PlanYukle }
    if ($frmIlac.Visible) { IlacGuncelle }
    TamamlaDugmeGuncelle
    Log ("YKS App veri degisikligi: " + ($degisen -join ","))
  }
  return ('{"ok":true,"rev":' + $script:veriRev + '}')
}

function ApiKomut($body) {
  $j = $body | ConvertFrom-Json
  switch ([string]$j.c) {
    "durdur" { Durdur }
    "sonraki" { if ($script:tip -eq "mj") { SonrakiMj } else { MjSec ($script:mjIndex % [math]::Max(1, $script:mjListe.Count)) } }
    "mjsec" { MjSec ([int]$j.i) }
    "ictim" {
      $id = [string]$j.id
      if ($id -eq "") { $id = $script:ilacAktif }
      if ($id -like "GR:*") { GorevYapildi $id.Substring(3) }
      elseif ($id -ne "") { IlacAyarla (Get-Date).Date $id $true; $script:veriRev++ }
      if ($script:ilacAktif -ne "" -and $script:ilacAktif -eq $id) { Durdur }
    }
    "pencere" { AnaGoster }
    "kpencere" {
      $ac = [bool]$j.ac
      if ([string]$j.w -eq "ders") { if ($ac) { WidgetGoster } else { $script:wAyar.acik = $false; WidgetAyarKaydet; $wid.Hide() } }
      else { if ($ac) { MolaGoster } else { MolaGizle } }
      return ('{"ok":true,"rev":' + $script:veriRev + ',"wDers":' + ([string][bool]$wid.Visible).ToLower() + ',"wMola":' + ([string][bool]$mw.Visible).ToLower() + '}')
    }
    "su" { SuEkle ([int]$j.n); $script:wSon = "" }
    "kavanoz" { KavanozEkle; $script:wSon = "" }
    "cikis" { Cikis }
  }
  return ('{"ok":true,"rev":' + $script:veriRev + '}')
}

$ApiTurler = @{ ".html" = "text/html; charset=utf-8"; ".js" = "application/javascript; charset=utf-8"; ".css" = "text/css; charset=utf-8"; ".json" = "application/json; charset=utf-8"; ".png" = "image/png"; ".ico" = "image/x-icon" }

function ApiYanit($st, $kod, $govde, $tur, $origin) {
  if ($govde -is [byte[]]) { $b = $govde } else { $b = [System.Text.Encoding]::UTF8.GetBytes([string]$govde) }
  $ad = @{ 200 = "OK"; 204 = "No Content"; 400 = "Bad Request"; 403 = "Forbidden"; 404 = "Not Found"; 500 = "Error" }[[int]$kod]
  $ao = "*"
  if ($origin -and $origin -ne "") { $ao = $origin }
  $h = "HTTP/1.1 $kod $ad`r`nContent-Type: $tur`r`nContent-Length: $($b.Length)`r`nAccess-Control-Allow-Origin: $ao`r`nAccess-Control-Allow-Methods: GET, POST, OPTIONS`r`nAccess-Control-Allow-Headers: Content-Type`r`nAccess-Control-Allow-Private-Network: true`r`nCache-Control: no-store`r`nConnection: close`r`n`r`n"
  $hb = [System.Text.Encoding]::ASCII.GetBytes($h)
  $st.Write($hb, 0, $hb.Length)
  if ($b.Length -gt 0) { $st.Write($b, 0, $b.Length) }
  $st.Flush()
}

function ApiIstek($c) {
  $c.ReceiveTimeout = 1500
  $c.SendTimeout = 3000
  $st = $c.GetStream()
  $buf = New-Object byte[] 65536
  $ms = New-Object System.IO.MemoryStream
  $bas = Get-Date
  $son = -1; $cl = 0
  while ($true) {
    if ($st.DataAvailable) {
      $r = $st.Read($buf, 0, $buf.Length)
      if ($r -le 0) { break }
      $ms.Write($buf, 0, $r)
      if ($son -lt 0) {
        $tx = [System.Text.Encoding]::ASCII.GetString($ms.ToArray())
        $son = $tx.IndexOf("`r`n`r`n")
        if ($son -ge 0 -and $tx.Substring(0, $son) -match '(?im)^Content-Length:\s*(\d+)') { $cl = [int]$Matches[1] }
      }
      if ($son -ge 0 -and $ms.Length -ge ($son + 4 + $cl)) { break }
    } else {
      if (((Get-Date) - $bas).TotalMilliseconds -gt 1200) { break }
      Start-Sleep -Milliseconds 4
    }
  }
  if ($son -lt 0) { return }
  $hepsi = $ms.ToArray()
  $bas2 = [System.Text.Encoding]::ASCII.GetString($hepsi, 0, $son)
  $govde = ""
  if ($cl -gt 0) { $govde = [System.Text.Encoding]::UTF8.GetString($hepsi, $son + 4, [math]::Min($cl, $hepsi.Length - $son - 4)) }
  $ilk = ($bas2 -split "`r`n")[0].Split(" ")
  $met = $ilk[0]
  $yol = ($ilk[1] -split '\?')[0]
  $origin = ""
  if ($bas2 -match '(?im)^Origin:\s*(\S+)') { $origin = $Matches[1] }
  # sadece bu bilgisayardaki dosyalardan (file:// = "null") ya da kopru adresinden gelen isteklere izin ver
  # + masaustundeki "Dilay Takip" uygulamasi (diars427.github.io) alarm verilerini eslemek icin
  if ($origin -ne "" -and $origin -ne "null" -and $origin -notmatch '^http://(127\.0\.0\.1|localhost):(47800|8766)$' -and $origin -ne 'https://diars427.github.io') {
    ApiYanit $st 403 '{"ok":false}' "application/json; charset=utf-8" ""
    return
  }
  $js = "application/json; charset=utf-8"
  try {
    if ($met -eq "OPTIONS") { ApiYanit $st 204 "" "text/plain" $origin; return }
    if ($met -eq "GET" -and $yol -eq "/api/durum") { ApiYanit $st 200 (ApiDurum) $js $origin; return }
    if ($met -eq "GET" -and $yol -eq "/api/data") { ApiYanit $st 200 (ApiVeri) $js $origin; return }
    if ($met -eq "POST" -and $yol -eq "/api/set") { ApiYanit $st 200 (ApiSet $govde) $js $origin; return }
    if ($met -eq "POST" -and $yol -eq "/api/cmd") { ApiYanit $st 200 (ApiKomut $govde) $js $origin; return }
    if ($met -eq "GET" -and $yol -match '^/kok/((yks-app|dilay-takip)/[A-Za-z0-9_\-\.]+)$') {
      # test: klasor yapisi file:// ile ayni olsun diye ana klasorden sunar (sadece bu iki klasor)
      # alarm dilay-takip klasorunun kendisinde: dilay-takip/ = bu klasor
      $dosya = Join-Path (Split-Path $PSScriptRoot -Parent) ($Matches[1].Replace('/', '\'))
      if (Test-Path -LiteralPath $dosya -PathType Leaf) {
        $uz = [System.IO.Path]::GetExtension($dosya).ToLower()
        $tur = "application/octet-stream"
        if ($ApiTurler.ContainsKey($uz)) { $tur = $ApiTurler[$uz] }
        ApiYanit $st 200 ([System.IO.File]::ReadAllBytes($dosya)) $tur $origin
        return
      }
    }
    if ($met -eq "GET" -and $yol -match '^/app/([A-Za-z0-9_\-\.]+)$') {
      # test / yedek amacli: yks-app klasorundeki dosyalari da sunar
      $dosya = Join-Path $AppKlasor $Matches[1]
      if (Test-Path -LiteralPath $dosya -PathType Leaf) {
        $uz = [System.IO.Path]::GetExtension($dosya).ToLower()
        $tur = "application/octet-stream"
        if ($ApiTurler.ContainsKey($uz)) { $tur = $ApiTurler[$uz] }
        ApiYanit $st 200 ([System.IO.File]::ReadAllBytes($dosya)) $tur $origin
        return
      }
    }
    ApiYanit $st 404 '{"ok":false}' $js $origin
  } catch {
    Log ("API hatasi: " + $yol + " " + $_)
    try { ApiYanit $st 500 ('{"ok":false,"hata":' + (ConvertTo-Json ([string]$_)) + '}') $js $origin } catch { }
  }
}

function SunucuTik {
  if (-not $script:srv) { return }
  $n = 0
  while ($script:srv.Pending() -and $n -lt 10) {
    $n++
    $c = $script:srv.AcceptTcpClient()
    try { ApiIstek $c } catch { Log ("Istek hatasi: " + $_) } finally {
      # once gonderimi bitir (buyuk yanitlar kesilmesin), sonra kapat
      try { $c.Client.Shutdown([System.Net.Sockets.SocketShutdown]::Send) } catch { }
      try { $bt = Get-Date; $tmp = New-Object byte[] 4096; while (((Get-Date) - $bt).TotalMilliseconds -lt 300) { if ($c.Client.Poll(20000, [System.Net.Sockets.SelectMode]::SelectRead)) { if ($c.Client.Receive($tmp) -le 0) { break } } } } catch { }
      try { $c.Close() } catch { }
    }
  }
}

if ($Test -eq "") {
  try {
    $script:srv = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $AppPort)
    $script:srv.Start()
    Log ("YKS App koprusu acildi: 127.0.0.1:" + $AppPort)
  } catch { Log ("YKS App koprusu acilamadi: " + $_); $script:srv = $null }
}
$srvTimer = New-Object System.Windows.Forms.Timer
$srvTimer.Interval = 60
$srvTimer.Add_Tick({ try { SunucuTik } catch { Log ("Sunucu hatasi: " + $_) } })

# tepsi: tikla = YKS App acilir
$miApp = New-Object System.Windows.Forms.ToolStripMenuItem("YKS App'i aç")
$miApp.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$miApp.Add_Click({ UygulamaAc })
$menu.Items.Insert(0, $miApp)
$miAc.Text = "Eski alarm penceresi"
$ni.Text = "YKS App / Polifazik Alarm (tıkla = YKS App)"

# ================= KUCUK PENCERE (widget): hep ustte; su anki blok, pomodoro plani, Tamamlandi, basari =================
# Alarm programi calistikca saat her saniye ilerler; pencere kaybolursa / saat durursa alarm programi calismiyor demektir.
$WidgetDosya = Join-Path $PSScriptRoot "widget.json"
$script:wAyar = @{ acik = $true; x = -1; y = -1 }
if (Test-Path -LiteralPath $WidgetDosya) {
  try { $wj = Get-Content -LiteralPath $WidgetDosya -Raw -Encoding UTF8 | ConvertFrom-Json; foreach ($pr in $wj.PSObject.Properties) { $script:wAyar[$pr.Name] = $pr.Value } } catch { }
}
function WidgetAyarKaydet {
  try { ([pscustomobject]$script:wAyar | ConvertTo-Json) | Set-Content -LiteralPath $WidgetDosya -Encoding UTF8 } catch { Log ("Widget ayari kaydedilemedi: " + $_) }
}
$W_GEN = 330
$script:wHedef = $null
$script:wSon = ""
$script:wYukleniyor = $false
$script:wSatirIdx = @()
$script:wSur = $null
$script:wHata = ""
$wFontN = New-Object System.Drawing.Font("Segoe UI", 9.5)
$wFontS = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Strikeout)

$wid = New-Object System.Windows.Forms.Form
$wid.Text = "Şu an"
$wid.FormBorderStyle = "None"
$wid.ShowInTaskbar = $false
$wid.TopMost = $true
$wid.StartPosition = "Manual"
$wid.BackColor = $cBorder
# ekran olcegi (%125 vb.): yazi tipleri buyudugu icin kutular da ayni oranda buyur
$wg0 = $wid.CreateGraphics(); $script:wS = $wg0.DpiX / 96.0; $wg0.Dispose()
# yazi gercekte ne kadar buyuk ciziliyor? (96 dpi'de bu ornek 321 px)
try {
  $wOlc = [System.Windows.Forms.TextRenderer]::MeasureText("Pomodoro planı ve başarı", (New-Object System.Drawing.Font("Segoe UI", 20))).Width / 321.0
  if ($wOlc -gt $script:wS) { $script:wS = $wOlc }
} catch { }
Log ("Kucuk pencere olcegi: " + [math]::Round($script:wS, 2))
function ws($v) { return [int][math]::Round($v * $script:wS) }
$wid.ClientSize = New-Object System.Drawing.Size((ws $W_GEN), (ws 220))
$wPan = New-Object System.Windows.Forms.Panel
$wPan.BackColor = $cZemin
$wPan.Location = New-Object System.Drawing.Point(1, 1)
$wPan.Size = New-Object System.Drawing.Size(((ws $W_GEN) - 2), ((ws 220) - 2))
$wid.Controls.Add($wPan)
$lblWTarih = YeniEtiket "" (ws 10) (ws 6) (ws 280) (ws 20) 9 $false $cGri
$btnWKapat = YeniDugme "×" (ws ($W_GEN - 32)) (ws 2) (ws 28) (ws 24) $cZemin 11
$btnWKapat.ForeColor = $cGri
$lblWBlok = YeniEtiket "" (ws 10) (ws 28) (ws 210) (ws 28) 11 $true $cBeyaz
$lblWBlok.AutoEllipsis = $true
$lblWKalan = YeniEtiket "" (ws 214) (ws 30) (ws 106) (ws 24) 10 $true $cMavi
$lblWKalan.TextAlign = [System.Drawing.ContentAlignment]::TopRight
$lblWHedef = YeniEtiket "" (ws 10) (ws 58) (ws 310) (ws 22) 9 $true $cAltin
$lblWBos = YeniEtiket "Plan yazılmamış. (Plan tuşuyla yazabilirsin.)" (ws 12) (ws 84) (ws 306) (ws 22) 9 $false $cGri
$wPan.Controls.AddRange(@($lblWTarih, $btnWKapat, $lblWBlok, $lblWKalan, $lblWHedef, $lblWBos))
$script:wCb = @()
for ($i = 0; $i -lt 9; $i++) {
  $wc = New-Object System.Windows.Forms.CheckBox
  $wc.Location = New-Object System.Drawing.Point((ws 12), (ws (82 + $i * 26)))
  $wc.Size = New-Object System.Drawing.Size((ws 308), (ws 26))
  $wc.Font = $wFontN
  $wc.ForeColor = $cBeyaz
  $wc.AutoEllipsis = $true
  $wc.Tag = $i
  $wc.Visible = $false
  $wc.Add_CheckedChanged({ param($s, $e) try { WidgetMaddeTik $s } catch { Log ("Widget madde hatasi: " + $_) } })
  $wPan.Controls.Add($wc)
  $script:wCb += $wc
}
$btnWTamam = YeniDugme "Tamamlandı" (ws 10) (ws 100) (ws 236) (ws 36) ([System.Drawing.Color]::FromArgb(40, 140, 80)) 10
$btnWPlan = YeniDugme "Plan" (ws 252) (ws 100) (ws 68) (ws 36) ([System.Drawing.Color]::FromArgb(55, 55, 66)) 9.5
$lblWVerim = YeniEtiket "" (ws 10) (ws 142) (ws 310) (ws 22) 9.5 $true $cBeyaz
$lblWSonraki = YeniEtiket "" (ws 10) (ws 166) (ws 310) (ws 20) 8.5 $false $cGri
$btnWSu = YeniDugme "💧 Su içtim +1" (ws 10) (ws 190) (ws 310) (ws 28) ([System.Drawing.Color]::FromArgb(24, 88, 120)) 9
$wPan.Controls.AddRange(@($btnWTamam, $btnWPlan, $lblWVerim, $lblWSonraki, $btnWSu))
$script:wTip = New-Object System.Windows.Forms.ToolTip
$script:wTip.SetToolTip($btnWKapat, "Gizle (tepsi simgesine sağ tık > Küçük pencere ile geri açılır)")

# surukleyerek tasima (pencerenin bos yerinden / yazilardan tut)
$wSurBas = { param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $cp = [System.Windows.Forms.Cursor]::Position; $script:wSur = New-Object System.Drawing.Point(($cp.X - $wid.Left), ($cp.Y - $wid.Top)) } }
$wSurHareket = { param($s, $e) if ($script:wSur -and $e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $cp = [System.Windows.Forms.Cursor]::Position; $wid.Location = New-Object System.Drawing.Point(($cp.X - $script:wSur.X), ($cp.Y - $script:wSur.Y)) } }
$wSurBit = { param($s, $e) if ($script:wSur) { $script:wSur = $null; $script:wAyar.x = $wid.Left; $script:wAyar.y = $wid.Top; WidgetAyarKaydet } }
foreach ($c in @($wPan, $lblWTarih, $lblWBlok, $lblWKalan, $lblWHedef, $lblWBos, $lblWVerim, $lblWSonraki)) { $c.Add_MouseDown($wSurBas); $c.Add_MouseMove($wSurHareket); $c.Add_MouseUp($wSurBit) }

# hangi pomodoro gosterilsin: icindeysen o; az once bittiyse ve isaretlemediysen o; yoksa siradaki
function WidgetHedef {
  $simdi = Get-Date
  $b = SuAnBlok
  if ($b.Simdi -and ($b.Simdi.Kod -like "P?") -and (PomAktif $b.Simdi.Zaman.Date ([int]$b.Simdi.Etiket))) {
    return [pscustomobject]@{ Tarih = $b.Simdi.Zaman.Date; No = [int]$b.Simdi.Etiket; Bas = $b.Simdi.Zaman; Tur = "su" }
  }
  $sp = $script:sonPom
  if ($sp -and ($simdi - $sp.Zaman).TotalMinutes -lt 75 -and (PomAktif $sp.Zaman.Date ([int]$sp.No)) -and -not (PomTamamMi $sp.Zaman.Date ([int]$sp.No))) {
    return [pscustomobject]@{ Tarih = $sp.Zaman.Date; No = [int]$sp.No; Bas = $sp.Zaman; Tur = "bitti" }
  }
  $h = SuAnPomHedef
  if ($h) {
    $gi = ([int]$h.Tarih.DayOfWeek + 6) % 7
    $bas = $h.Tarih
    if ($PomBas.ContainsKey("$gi|" + $h.No)) { $bas = $h.Tarih.AddMinutes([int](PomBasDk $h.Tarih $h.No)) }
    return [pscustomobject]@{ Tarih = $h.Tarih; No = [int]$h.No; Bas = $bas; Tur = "sira" }
  }
  return $null
}
function WidgetGecerli($t, $n) {
  $gi = ([int]$t.DayOfWeek + 6) % 7
  if (-not $PomBas.ContainsKey("$gi|$n")) { return $false }
  if (-not (PomAktif $t $n)) { return $false }
  if ($t -ge $script:sinavTYT) { return $false }
  if ((HaftaBaslangic $t) -lt $script:tkIlkHafta) { return $false }
  return $true
}
# bugunun basarisi: gun %100 baslar, saati gecip isaretlenmeyen her pomodoro dusurur
function WidgetGunVerim {
  $simdi = Get-Date; $t = $simdi.Date; $gi = ([int]$t.DayOfWeek + 6) % 7
  $top = 0; $iyi = 0; $yap = 0
  for ($no = 1; $no -le (GunMax $t); $no++) {
    if (-not (PomAktif $t $no) -or -not $PomBas.ContainsKey("$gi|$no")) { continue }
    $top++
    $d = PomTamamMi $t $no
    if ($d) { $yap++ }
    if ($d -or $t.AddMinutes([int](PomBasDk $t $no) + 45) -gt $simdi) { $iyi++ }
  }
  $y = 100
  if ($top -gt 0) { $y = [int][math]::Round(100 * $iyi / $top) }
  return [pscustomobject]@{ Yuzde = $y; Top = $top; Yap = $yap }
}

function WidgetIcerik($h) {
  $script:wYukleniyor = $true
  $script:wHedef = $h
  $n = 0
  $script:wSatirIdx = @()
  if ($h) {
    $saat = $h.Bas.ToString("HH:mm")
    if ($h.Tur -eq "su") { $lblWHedef.Text = "Bu pomodoroda yapacakların:" }
    elseif ($h.Tur -eq "bitti") { $lblWHedef.Text = ("Az önce biten {0}. pomodoro ({1}) — işaretle:" -f $h.No, $saat) }
    else {
      $gun = ""
      if ($h.Tarih -ne (Get-Date).Date) { $gun = $GunTR[$h.Tarih.DayOfWeek.ToString()] + " " }
      $lblWHedef.Text = ("Sıradaki: {0}. pomodoro ({1}{2})" -f $h.No, $gun, $saat)
    }
    $key = $h.Tarih.ToString("yyyy-MM-dd") + "|" + $h.No
    $satirlar = @()
    if ($PlanVeri.ContainsKey($key)) { $satirlar = @(([string]$PlanVeri[$key]) -split "`n") }
    for ($ri = 0; $ri -lt $satirlar.Count -and $n -lt 9; $ri++) {
      $p = @($satirlar[$ri] -split '\|', 3)
      if ($p.Count -lt 3 -or $p[2].Trim() -eq "") { continue }
      $cb = $script:wCb[$n]
      $t = $p[2].Trim()
      if ($p[1].Trim() -ne "") { $t = $t + "  (" + $p[1].Trim() + " dk)" }
      $kisa = $t
      if ($t -match '^(.*?)\s-\s(Ders \d.*)$') {
        $on = $Matches[1]; $kisa = $Matches[2]
        if ($on -match '(Fizik|Kimya|Biyoloji|Matematik|Geometri|Türkçe|Tarih|Coğrafya|Felsefe)') { $kisa = $Matches[1] + " · " + $kisa }
      }
      $cb.Text = $kisa
      $script:wTip.SetToolTip($cb, $t)
      $cb.Checked = ($p[0] -eq "1")
      if ($cb.Checked) { $cb.Font = $wFontS; $cb.ForeColor = $cGri } else { $cb.Font = $wFontN; $cb.ForeColor = $cBeyaz }
      $cb.Visible = $true
      $script:wSatirIdx += $ri
      $n++
    }
    if (WidgetGecerli $h.Tarih $h.No) {
      $btnWTamam.Enabled = $true
      if (PomTamamMi $h.Tarih $h.No) {
        $btnWTamam.Text = ("✓ {0}. pomodoro TAMAM (geri al)" -f $h.No)
        $btnWTamam.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 66)
      } else {
        $btnWTamam.Text = ("{0}. pomodoro: Tamamlandı" -f $h.No)
        $btnWTamam.BackColor = [System.Drawing.Color]::FromArgb(40, 140, 80)
      }
    } else {
      $btnWTamam.Enabled = $false
      $btnWTamam.Text = "Takipte sayılmaz"
      $btnWTamam.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 66)
    }
  } else {
    $lblWHedef.Text = "Yaklaşan pomodoro yok"
    $btnWTamam.Enabled = $false
    $btnWTamam.Text = "Tamamlandı"
    $btnWTamam.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 66)
  }
  for ($i = $n; $i -lt 9; $i++) { $script:wCb[$i].Visible = $false }
  $lblWBos.Visible = ($h -and $n -eq 0)
  # yerlesim: satir sayisina gore pencere uzar / kisalir
  $y = 82 + [math]::Max($n, 1) * 26 + 8
  $btnWTamam.Top = (ws $y); $btnWPlan.Top = (ws $y)
  $lblWVerim.Top = (ws ($y + 44))
  $btnWSu.Top = (ws ($y + 68))
  $lblWSonraki.Top = (ws ($y + 100))
  $yuk = ws ($y + 124)
  $sn = SuSay
  # su dugmesi yeni programla baslar (Shorts kavanozu kaldirildi); oncesinde gizli
  $btnWSu.Visible = (YeniProgramMi (Get-Date))
  if (-not $btnWSu.Visible) { $lblWSonraki.Top = (ws ($y + 68)); $yuk = ws ($y + 92) }
  else { $btnWSu.BackColor = [System.Drawing.Color]::FromArgb(24, 88, 120); $btnWSu.Text = ("💧 Su içtim +1      (bugün {0} / {1} bardak · {2} ml)" -f $sn, $SuHedefBardak, ($sn * 250)) }
  $alt = $wid.Bottom
  $wPan.Size = New-Object System.Drawing.Size(((ws $W_GEN) - 2), ($yuk - 2))
  $wid.ClientSize = New-Object System.Drawing.Size((ws $W_GEN), $yuk)
  # pencere ekranin altina yakinsa boy degisince alt kenari sabit kalsin (asagi tasmasin)
  if ($wid.Visible -and $alt -gt 0) { $wa = [System.Windows.Forms.Screen]::FromControl($wid).WorkingArea; if ($alt -gt $wa.Bottom - 80) { $wid.Top = [math]::Min($wa.Bottom, $alt) - $wid.Height } }
  # basari
  $gv = WidgetGunVerim
  GenelVerimGuncelle
  $g = $script:genel
  $gm = ""
  if ($g -and $g.Due -gt 0) { $gm = ("   ·   Genel %{0}" -f [math]::Round(100 * $g.Done / $g.Due, 1)) }
  if (GunKapaliMi (Get-Date).Date) {
    $lblWVerim.Text = "Bugün kapalı: " + (GunKapaliAdi (Get-Date).Date) + $gm
    $lblWVerim.ForeColor = $cGri
  } else {
    $lblWVerim.Text = ("Bugün %{0}  ({1}/{2} tamam){3}" -f $gv.Yuzde, $gv.Yap, $gv.Top, $gm)
    $lblWVerim.ForeColor = VerimRenk $gv.Yuzde
  }
  # sonraki sesli alarm (ana pencere kapaliyken liste burada hesaplanir)
  if (-not $ana.Visible) { YaklasanlariHesapla }
  $simdi = Get-Date
  $ilk = $null
  foreach ($o in $script:yaklasan) { if ($o.Zaman -gt $simdi -and $o.Ses -and -not $o.Atlandi) { $ilk = $o; break } }
  if ($ilk) { $lblWSonraki.Text = "Sonraki alarm: " + (ZamanMetni $ilk.Zaman) + " — " + $ilk.Ad } else { $lblWSonraki.Text = "Yaklaşan sesli alarm yok" }
  $script:wYukleniyor = $false
}

function WidgetGuncelle {
  if (-not $wid.Visible) { return }
  $simdi = Get-Date
  $lblWTarih.Text = ("{0} {1} {2}   {3}" -f $GunTR[$simdi.DayOfWeek.ToString()], $simdi.Day, $TakipAylar[$simdi.Month - 1], $simdi.ToString("HH:mm:ss"))
  $b = SuAnBlok
  if ($b.Simdi -and $b.Sonraki) {
    $ad = BlokAdi $b.Simdi.Kod $b.Simdi.Etiket
    if ($b.Simdi.Kod -eq "S") { $spl = SerbestPlanAdi $b.Simdi.Zaman; if ($spl -ne "") { $ad = "Serbest: " + $spl } }
    if ($b.Simdi.Kod -eq "TM") { $ad = TemizlikBaslik $b.Simdi.Zaman.Date }
    if (($b.Simdi.Kod -like "P?") -and -not (PomAktif $b.Simdi.Zaman.Date ([int]$b.Simdi.Etiket))) {
      $ka = KutuAdi $b.Simdi.Zaman.Date ([int]$b.Simdi.Etiket)
      if ($ka -ne "") { $ad = $ad + " (" + $ka + ")" } else { $ad = $ad + " (kapalı)" }
    }
    $lblWBlok.Text = $ad
    $lblWTarih.Text = $lblWTarih.Text + "   ·   " + $b.Simdi.Zaman.ToString("HH:mm") + "–" + $b.Sonraki.Zaman.ToString("HH:mm")
    $kal = $b.Sonraki.Zaman - $simdi
    $lblWKalan.Text = ("{0:00}:{1:00}:{2:00}" -f [int][math]::Floor($kal.TotalHours), $kal.Minutes, $kal.Seconds)
    if ($b.Simdi.Kod -like "P?") { $lblWBlok.ForeColor = $cBeyaz } else { $lblWBlok.ForeColor = $cMavi }
  } else { $lblWBlok.Text = "-"; $lblWKalan.Text = "" }
  $h = WidgetHedef
  $hk = ""
  if ($h) { $hk = $h.Tarih.ToString("yyyy-MM-dd") + "|" + $h.No + "|" + $h.Tur }
  $pk = ""
  if ($h) { $pk = [string]$PlanVeri[$h.Tarih.ToString("yyyy-MM-dd") + "|" + $h.No] }
  $imza = $simdi.ToString("yyyyMMddHHmm") + "|" + $script:veriRev + "|" + $hk + "|" + $TakipVeri.Count + "|" + $pk
  if ($imza -ne $script:wSon) { $script:wSon = $imza; WidgetIcerik $h }
}

function WidgetMaddeTik($cb) {
  if ($script:wYukleniyor -or -not $script:wHedef) { return }
  $h = $script:wHedef
  $key = $h.Tarih.ToString("yyyy-MM-dd") + "|" + $h.No
  PlanHemenKaydet   # plan penceresinde kaydedilmemis yazi varsa once onu kaydet
  if (-not $PlanVeri.ContainsKey($key)) { return }
  $satirlar = @(([string]$PlanVeri[$key]) -split "`n")
  $ri = [int]$script:wSatirIdx[[int]$cb.Tag]
  if ($ri -ge $satirlar.Count) { return }
  $p = @($satirlar[$ri] -split '\|', 3)
  if ($p.Count -lt 3) { return }
  $isaret = "0"
  if ($cb.Checked) { $isaret = "1" }
  $satirlar[$ri] = $isaret + "|" + $p[1] + "|" + $p[2]
  $PlanVeri[$key] = ($satirlar -join "`n")
  PlanKaydet
  $script:veriRev++
  if ($plan.Visible -and (PlanAnahtar) -eq $key) { PlanYukle }
  TakipPlanDurumYenile
  # plandaki her sey bittiyse (ve plan penceresindeki "hepsi bitince tamamla" aciksa) pomodoroyu da isaretle
  if ($cb.Checked -and $cbOtoTamam.Checked) {
    $top = 0; $bit = 0
    foreach ($s in $satirlar) { $q = @($s -split '\|', 3); if ($q.Count -ge 3 -and $q[2].Trim() -ne "") { $top++; if ($q[0] -eq "1") { $bit++ } } }
    if ($top -gt 0 -and $top -eq $bit -and (WidgetGecerli $h.Tarih $h.No)) { PomodoroIsaretle $h.Tarih $h.No }
  }
  $script:wSon = ""
}

function WidgetKonumla {
  $x = [int]$script:wAyar.x; $y = [int]$script:wAyar.y
  $ekranda = $false
  foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
    if ($scr.WorkingArea.Contains((New-Object System.Drawing.Point(($x + 40), ($y + 10))))) { $ekranda = $true }
  }
  if ($x -lt 0 -or -not $ekranda) {
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $x = $wa.Right - $wid.Width - 16
    $y = $wa.Bottom - $wid.Height - 16
  }
  $wid.Location = New-Object System.Drawing.Point($x, $y)
}
function WidgetGoster {
  $script:wAyar.acik = $true
  WidgetAyarKaydet
  $script:wSon = ""
  if (-not $wid.Visible) {
    $wid.Show()
    # alarm gizli baslatilinca Windows surecin ilk penceresini de gizler: bir kez kapatip yeniden goster
    if (-not $script:wIlkGosterildi) { $script:wIlkGosterildi = $true; $wid.Hide(); $wid.Show() }
  }
  WidgetGuncelle
  WidgetKonumla
  $wid.TopMost = $true
}
function WidgetGizle {
  $script:wAyar.acik = $false
  WidgetAyarKaydet
  $wid.Hide()
  Bildir "Küçük pencere gizlendi" "Tekrar açmak için tepsideki saat simgesine sağ tıkla: Küçük pencere."
}
$btnWKapat.Add_Click({ WidgetGizle })
$btnWTamam.Add_Click({ try { if ($script:wHedef) { PomodoroTamamDegistir $script:wHedef.Tarih $script:wHedef.No; $script:wSon = ""; WidgetGuncelle } } catch { Log ("Widget tamam hatasi: " + $_) } })
$btnWPlan.Add_Click({ if ($script:wHedef) { PlanAcBelirli $script:wHedef.Tarih $script:wHedef.No } else { PlanGoster } })
$wid.Add_FormClosing({ param($s, $e) if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true; WidgetGizle } })
$miWidget = New-Object System.Windows.Forms.ToolStripMenuItem("Küçük pencere (göster / gizle)")
$miWidget.Add_Click({ if ($wid.Visible) { WidgetGizle } else { WidgetGoster } })
$menu.Items.Insert(1, $miWidget)
$btnWSu.Add_Click({ try { if (YeniProgramMi (Get-Date)) { SuEkle 1 }; $script:wSon = ""; WidgetGuncelle } catch { Log ("Su hatasi: " + $_) } })

# ---- Shorts kavanozu (yeni programa kadar): serbest["K|yyyy-MM-dd"] = sayi ----
function KavanozSay {
  $bk = "K|" + (Get-Date).ToString("yyyy-MM-dd"); $top = 0; $bu = 0
  foreach ($k in @($script:SerbestVeri.Keys)) {
    if ($k -notlike "K|*") { continue }
    $n = 0; [void][int]::TryParse([string]$script:SerbestVeri[$k], [ref]$n)
    $top += $n; if ($k -eq $bk) { $bu = $n }
  }
  return [pscustomobject]@{ Bugun = $bu; Top = $top }
}
function KavanozEkle {
  $k = "K|" + (Get-Date).ToString("yyyy-MM-dd"); $n = 0
  if ($script:SerbestVeri.ContainsKey($k)) { [void][int]::TryParse([string]$script:SerbestVeri[$k], [ref]$n) }
  $script:SerbestVeri[$k] = [string]($n + 1)
  SerbestKaydet
  $script:veriRev++
  Log ("Shorts kavanozu +1 (bugun " + ($n + 1) + ")")
}

# ---- Su takibi: serbest["SU|yyyy-MM-dd"] = icilen bardak (250 ml). Hedef 4 bardak = 1 L (Dilay Takip Bugun sayfasinda da gorunur) ----
function SuSay {
  $n = 0; $k = "SU|" + (Get-Date).ToString("yyyy-MM-dd")
  if ($script:SerbestVeri.ContainsKey($k)) { [void][int]::TryParse([string]$script:SerbestVeri[$k], [ref]$n) }
  return $n
}
function SuEkle($d) {
  $k = "SU|" + (Get-Date).ToString("yyyy-MM-dd")
  $n = [math]::Max(0, (SuSay) + [int]$d)
  if ($n -gt 0) { $script:SerbestVeri[$k] = [string]$n } elseif ($script:SerbestVeri.ContainsKey($k)) { $script:SerbestVeri.Remove($k) }
  SerbestKaydet
  $script:veriRev++
  $script:yaklasanDk = ""; $script:apiYakDk = ""
  Log ("Su: bugun " + $n + " bardak")
}
# hatirlatma: $SuSaatleri[i] geldiginde o ana kadar (i+1) bardak icilmediyse alarm + "SU ICTIM" penceresi
$script:suTetik = @{}
function SuKontrol($simdi) {
  if (DenemeSessiz $simdi) { return }
  if ($script:alarmBaslangicGun -and $simdi.Date -lt $script:alarmBaslangicGun) { return }
  if (-not (YeniProgramMi $simdi)) { return }
  $hm = $simdi.ToString("HH:mm")
  for ($i = 0; $i -lt $SuSaatleri.Count; $i++) {
    if ($SuSaatleri[$i] -ne $hm) { continue }
    $k = $simdi.ToString("yyyyMMdd") + "|" + $i
    if ($script:suTetik.ContainsKey($k)) { continue }
    $script:suTetik[$k] = $true
    $n = SuSay
    if ($n -ge ($i + 1)) { continue }
    $ak = $simdi.ToString("yyyyMMddHHmm") + "|SU:" + $i
    if ($script:atlanan.ContainsKey($ak)) {
      $script:atlanan.Remove($ak)
      AtlananKaydet
      $script:yaklasanDk = ""
      Log ("ATLANDI (tek seferlik): " + $ak)
      continue
    }
    $hedef = $i + 1
    $mesaj = ("Bugün {0} / {1} bardak ({2} ml). {3}. bardak (250 ml) suyunu iç!" -f $n, $SuHedefBardak, ($n * 250), $hedef)
    Log ("Su alarmi: " + $hm + " (bugun " + $n + "/" + $SuHedefBardak + ")")
    Bildir ("💧 Su vakti · " + $hm) $mesaj
    if (-not (SesVarMi "SU")) { continue }
    if ($script:tip -eq "") {
      $dosya = Bul "serbest"
      if (-not $dosya) { $dosya = Bul "mola" }
      if ($dosya) {
        Cal $dosya $DigerSes
        $script:tip = "kisa"
        $script:durdurZamani = $null
      } else {
        [System.Media.SystemSounds]::Exclamation.Play()
      }
      $lblParca.Text = $mesaj
      PencereGoster ("💧 Su vakti (" + $hedef + ". bardak)") $false "SU"
    } elseif ($script:ilacAktif -eq "") {
      # ayni dakikada kisa mola alarmi acildiysa ayni pencerede SU ICTIM dugmesini de goster
      $mevcut = $lblBaslik.Text
      $yeniBas = "💧 Su vakti (" + $hedef + ". bardak)"
      if ($mevcut -and $mevcut -notlike "*Su*") { $yeniBas = $mevcut + "  +  💧 SU" }
      $lblParca.Text = $mesaj
      PencereGoster $yeniBas ($script:tip -eq "mj") "SU"
    }
  }
}
# ================= MOLA PENCERESI: liste olan rutin (mola) baslayinca acilir, Tamamlandi'ya kadar ekranda kalir =================
# serbest["M|tarih|id"] = "0,2,5" isaretli maddeler; "{ev}" maddesi = gunun ev gorevi (T|tarih|ev0)
$EvEski = @("Robot süpürge", "Banyo temizliği", "Bulaşık makinesi", "Mutfak temizliği", "Çalışma alanı / masalar", "Mutfak dolabı", "Baba + telafi")
$EvVarsayilan = @("Salon", "Banyo", "Yatak odası", "Çamaşır + camlar", "Mutfak", "Telafi + depo kapısı", "Ara oda")
$TemizlikVarsayilan = @(
  "Koltuk/yatak kedi tüyleri · Yerdeki eşyalar · Robot süpürge · Işık düğmeleri · Salonu sil · Salon kapısı",
  "Banyoyu topla · Klozet · Lavabo · Dolap · Banyo camı · Ayna · Banyo kapısı · Yeri sil",
  "Çarşafı düzelt · Çekmeceler · Masalar · Raflar · Kalorifer · Kapı kolları · Yatak odası kapısı",
  "Çamaşırları makineye at · Tüm camları sil · Çamaşırları as",
  "Çamaşırları topla · Tezgâhı sil · Ocağı sil · Mutfak kapısını sil · Çamaşırları katla",
  "Haftada kalanları telafi et · Deponun kapısını sil",
  "Çamaşırları dolaba yerleştir · Ara oda dolabı · Komodin · Kalorifer · Ara oda kapısı"
)
function EvGorev($tarih) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  $l = $EvVarsayilan
  if (-not (YeniProgramMi $tarih)) { $l = $EvEski }
  if ($script:SerbestVeri.ContainsKey("EV|plan")) { $p = GorevJson $script:SerbestVeri["EV|plan"]; if ($p -and @($p).Count -gt 0 -and @($p)[0].g) { $l = @(@($p)[0].g) } }
  if ($gi -lt $l.Count) { return [string]$l[$gi] } else { return "" }
}
function TemizlikBaslik($tarih) {
  $eg = EvGorev $tarih
  if ($eg -ne "") { return ("Temizlik: " + $eg) }
  return "Temizlik"
}
function TemizlikDetay($tarih) {
  $gi = ([int]$tarih.DayOfWeek + 6) % 7
  $rk = "R|yp4g" + $gi
  if ($script:SerbestVeri.ContainsKey($rk)) {
    $o = GorevJson $script:SerbestVeri[$rk]
    if ($o -and $o.liste) {
      $maddeler = @()
      foreach ($s in @($o.liste)) {
        $t = [string]$s
        if ($t -match '^19:30\s+(.*)$') {
          $m = $Matches[1].Trim()
          if ($m -ne "" -and -not $m.Contains("{ev}")) { $maddeler += $m }
        }
      }
      if ($maddeler.Count -gt 0) { return ($maddeler -join " · ") }
    }
  }
  if ($gi -lt $TemizlikVarsayilan.Count) { return $TemizlikVarsayilan[$gi] }
  return "Temizlik (45 dk)"
}
function IdZaman($id) {
  # Dilay Takip id'si = olusturulma zamani (ms, 36 tabaninda) + 3 harf
  try {
    $s = ([string]$id).Substring(0, ([string]$id).Length - 3); $v = [int64]0
    foreach ($c in $s.ToCharArray()) { $d = "0123456789abcdefghijklmnopqrstuvwxyz".IndexOf($c); if ($d -lt 0) { return $null }; $v = $v * 36 + $d }
    if ($v -lt 1600000000000 -or $v -gt 4000000000000) { return $null }
    return ([DateTimeOffset]::FromUnixTimeMilliseconds($v)).LocalDateTime
  } catch { return $null }
}
function MolaMaddeler($tarih, $g) {
  $ds = $tarih.ToString("yyyy-MM-dd")
  $on = @()
  if ($script:SerbestVeri.ContainsKey("M|$ds|" + $g.Id)) { $on = @(([string]$script:SerbestVeri["M|$ds|" + $g.Id]) -split ',' | Where-Object { $_ -ne "" } | ForEach-Object { [int]$_ }) }
  $l = @(); $i = 0
  foreach ($s in @($g.Liste)) {
    $saat = ""; $t = [string]$s
    if ($t -match '^(\d\d:\d\d)\s+(.*)$') { $saat = $Matches[1]; $t = $Matches[2] }
    $ev = $t.Contains("{ev}")
    if ($ev) { $eg = EvGorev $tarih; if ($eg -eq "") { $eg = "—" }; $t = $t.Replace("{ev}", "Günün ev görevi: " + $eg) }
    if ($ev) { $isa = $script:SerbestVeri.ContainsKey("T|$ds|ev0") } else { $isa = ($on -contains $i) }
    $l += [pscustomobject]@{ I = $i; Saat = $saat; Yazi = $t; Ev = $ev; On = $isa }
    $i++
  }
  return $l
}
# su an ekranda olmasi gereken mola (basladi, tamamlanmadi). Birden fazlaysa en son baslayan.
function MolaBul {
  $simdi = Get-Date; $hm = $simdi.ToString("HH:mm"); $akt = $null
  if (DenemeSessiz $simdi) { return $null }
  if ($script:alarmBaslangicGun -and $simdi.Date -lt $script:alarmBaslangicGun) { return $null }
  foreach ($g in (GorevlerGun $simdi.Date)) {
    if (@($g.Liste).Count -eq 0 -or $g.Saat -eq "" -or $g.Saat -gt $hm) { continue }
    if (GorevYapildiMi $simdi.Date $g.Id) { continue }
    $iz = IdZaman $g.Id
    if ($iz -and $iz -gt $simdi.Date.AddMinutes([int]$g.Saat.Substring(0, 2) * 60 + [int]$g.Saat.Substring(3, 2))) { continue }   # mola eklenmeden once baslamis
    if (-not $akt -or $g.Saat -gt $akt.Saat) { $akt = $g }
  }
  if ($akt) { return [pscustomobject]@{ G = $akt; Tarih = $simdi.Date; Aktif = $true } }
  return $null
}
function MolaSiradaki {
  $simdi = Get-Date
  for ($e = 0; $e -le 1; $e++) {
    $t = $simdi.Date.AddDays($e); $en = $null
    foreach ($g in (GorevlerGun $t)) {
      if (@($g.Liste).Count -eq 0 -or $g.Saat -eq "") { continue }
      if ($e -eq 0 -and $g.Saat -le $simdi.ToString("HH:mm")) { continue }
      if (-not $en -or $g.Saat -lt $en.Saat) { $en = $g }
    }
    if ($en) { return [pscustomobject]@{ G = $en; Tarih = $t; Aktif = $false } }
  }
  return $null
}
function MolaAnahtar($m) { return $m.Tarih.ToString("yyyy-MM-dd") + "|" + $m.G.Id }

$M_GEN = 330
$script:mGizli = ""
$script:mElle = $false
$script:mSon = ""
$script:mHedef = $null
$script:mMadde = @()
$script:mYukleniyor = $false
$script:mSur = $null
$script:mIlk = $false
$mw = New-Object System.Windows.Forms.Form
$mw.Text = "Mola"
$mw.FormBorderStyle = "None"
$mw.ShowInTaskbar = $false
$mw.TopMost = $true
$mw.StartPosition = "Manual"
$mw.BackColor = [System.Drawing.Color]::FromArgb(90, 160, 255)
$mw.ClientSize = New-Object System.Drawing.Size((ws $M_GEN), (ws 200))
$mPan = New-Object System.Windows.Forms.Panel
$mPan.BackColor = $cZemin
$mPan.Location = New-Object System.Drawing.Point(2, 2)
$mPan.Size = New-Object System.Drawing.Size(((ws $M_GEN) - 4), ((ws 200) - 4))
$mw.Controls.Add($mPan)
$lblMSaat = YeniEtiket "" (ws 10) (ws 6) (ws 280) (ws 20) 9 $false $cGri
$btnMKapat = YeniDugme "×" (ws ($M_GEN - 32)) (ws 2) (ws 28) (ws 24) $cZemin 11
$btnMKapat.ForeColor = $cGri
$lblMBaslik = YeniEtiket "" (ws 10) (ws 28) (ws 310) (ws 28) 11 $true $cMavi
$lblMBaslik.AutoEllipsis = $true
$mPan.Controls.AddRange(@($lblMSaat, $btnMKapat, $lblMBaslik))
$script:mCb = @()
for ($i = 0; $i -lt 14; $i++) {
  $mc = New-Object System.Windows.Forms.CheckBox
  $mc.Location = New-Object System.Drawing.Point((ws 12), (ws (60 + $i * 26)))
  $mc.Size = New-Object System.Drawing.Size((ws 308), (ws 26))
  $mc.Font = $wFontN
  $mc.ForeColor = $cBeyaz
  $mc.AutoEllipsis = $true
  $mc.Tag = $i
  $mc.Visible = $false
  $mc.Add_CheckedChanged({ param($s, $e) try { MolaMaddeTik $s } catch { Log ("Mola madde hatasi: " + $_) } })
  $mPan.Controls.Add($mc)
  $script:mCb += $mc
}
$btnMTamam = YeniDugme "Tamamlandı" (ws 10) (ws 100) (ws 186) (ws 36) ([System.Drawing.Color]::FromArgb(40, 140, 80)) 10
$btnMMuzik = YeniDugme "Müziği durdur" (ws 202) (ws 100) (ws 118) (ws 36) ([System.Drawing.Color]::FromArgb(150, 60, 60)) 9
$lblMAlt = YeniEtiket "" (ws 10) (ws 142) (ws 215) (ws 20) 8.5 $false $cGri
$btnMGenis = YeniDugme "▾ Tümü" (ws 230) (ws 142) (ws 90) (ws 22) ([System.Drawing.Color]::FromArgb(55, 55, 66)) 8.5
$mPan.Controls.AddRange(@($btnMTamam, $btnMMuzik, $lblMAlt, $btnMGenis))
$script:mGenis = $false
$script:mDilim = $null
$script:mDilimSon = ""
$script:mTum = @()
# molanin adimlari: ayni saatteki maddeler bir adim. Su an yapilacak = baslamis ve bitmemis en son adim; yoksa siradaki adim
function MolaDilim($m) {
  $L = @(MolaMaddeler $m.Tarih $m.G)
  $saatler = @(); $grup = @{}; $son = $m.G.Saat
  foreach ($x in $L) { $sa = $x.Saat; if ($sa -eq "") { $sa = $son }; $son = $sa; if (-not $grup.ContainsKey($sa)) { $grup[$sa] = @(); $saatler += $sa }; $grup[$sa] += $x.I }
  $hm = (Get-Date).ToString("HH:mm"); $sec = $null; $tur = ""
  if ($m.Aktif) {
    foreach ($sa in $saatler) { if ($sa -le $hm -and @($grup[$sa] | Where-Object { -not $L[$_].On }).Count -gt 0) { $sec = $sa; $tur = "su" } }
    if (-not $sec) { foreach ($sa in $saatler) { if ($sa -gt $hm -and @($grup[$sa] | Where-Object { -not $L[$_].On }).Count -gt 0) { $sec = $sa; $tur = "sira"; break } } }
  } elseif ($saatler.Count -gt 0) { $sec = $saatler[0]; $tur = "sira" }
  if (-not $sec) { return $null }
  $i = [array]::IndexOf($saatler, $sec); $bit = $m.G.Bitis; if ($i + 1 -lt $saatler.Count) { $bit = $saatler[$i + 1] }
  return [pscustomobject]@{ Bas = $sec; Bit = $bit; Idx = @($grup[$sec]); Tur = $tur; Ilk = $L[@($grup[$sec])[0]].Yazi }
}
# Tamamlandi: sadece su anki adimin maddeleri isaretlenir; hepsi bittiyse mola da tamamlanir
function MolaDilimBitir($m, $d) {
  $ds = $m.Tarih.ToString("yyyy-MM-dd"); $L = @(MolaMaddeler $m.Tarih $m.G)
  $on = @($L | Where-Object { $_.On -and -not $_.Ev } | ForEach-Object { $_.I })
  foreach ($i in $d.Idx) { if ($L[$i].Ev) { if (-not $script:SerbestVeri.ContainsKey("T|$ds|ev0")) { $script:SerbestVeri["T|$ds|ev0"] = (Get-Date).ToString("HH:mm") } } else { $on += [int]$i } }
  $on = @($on | Sort-Object -Unique)
  if ($on.Count -gt 0) { $script:SerbestVeri["M|$ds|" + $m.G.Id] = ($on -join ",") }
  SerbestKaydet
  $script:veriRev++
  Log ("Mola adimi bitti: " + $m.G.Id + " " + $d.Bas)
  if (@(MolaMaddeler $m.Tarih $m.G | Where-Object { -not $_.On }).Count -eq 0) { GorevYapildi $m.G.Id }
}
$script:wTip.SetToolTip($btnMKapat, "Gizle (Dilay Takip > Bugün > Küçük pencereler ile tekrar açılır)")
$mSurBas = { param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $cp = [System.Windows.Forms.Cursor]::Position; $script:mSur = New-Object System.Drawing.Point(($cp.X - $mw.Left), ($cp.Y - $mw.Top)) } }
$mSurHareket = { param($s, $e) if ($script:mSur -and $e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $cp = [System.Windows.Forms.Cursor]::Position; $mw.Location = New-Object System.Drawing.Point(($cp.X - $script:mSur.X), ($cp.Y - $script:mSur.Y)) } }
$mSurBit = { param($s, $e) if ($script:mSur) { $script:mSur = $null; $script:wAyar.mx = $mw.Left; $script:wAyar.my = $mw.Top; WidgetAyarKaydet } }
foreach ($c in @($mPan, $lblMSaat, $lblMBaslik, $lblMAlt)) { $c.Add_MouseDown($mSurBas); $c.Add_MouseMove($mSurHareket); $c.Add_MouseUp($mSurBit) }

function MolaIcerik($m) {
  $script:mYukleniyor = $true
  $script:mHedef = $m
  $g = $m.G
  $ara = $g.Saat
  if ($g.Bitis -ne "") { $ara = $ara + "–" + $g.Bitis }
  if ($m.Aktif) { $lblMBaslik.Text = $g.Ad + "   " + $ara; $lblMBaslik.ForeColor = $cMavi }
  else {
    $gun = "bugün"; if ($m.Tarih -ne (Get-Date).Date) { $gun = "yarın" }
    $lblMBaslik.Text = "Sıradaki: " + $g.Ad + " (" + $gun + " " + $g.Saat + ")"; $lblMBaslik.ForeColor = $cGri
  }
  $L = @(MolaMaddeler $m.Tarih $g)
  $script:mTum = $L
  $d = $script:mDilim
  $goster = $L
  if (-not $script:mGenis -and $d) {
    $goster = @($d.Idx | ForEach-Object { $L[[int]$_] })
    $on2 = "Şimdi"; if ($d.Tur -ne "su") { $on2 = "Sıradaki" }
    $lblMBaslik.Text = $on2 + " " + $d.Bas + "–" + $d.Bit + "  ·  " + $g.Ad
  }
  $script:mMadde = $goster
  $n = 0
  foreach ($x in $goster) {
    if ($n -ge 14) { break }
    $cb = $script:mCb[$n]
    $t = $x.Yazi; if ($x.Saat -ne "") { $t = $x.Saat + "  " + $t }
    $cb.Text = $t
    $script:wTip.SetToolTip($cb, $t)
    $cb.Checked = $x.On
    $cb.Enabled = $m.Aktif
    if ($x.On) { $cb.Font = $wFontS; $cb.ForeColor = $cGri } else { $cb.Font = $wFontN; $cb.ForeColor = $cBeyaz }
    $cb.Visible = $true
    $n++
  }
  for ($i = $n; $i -lt 14; $i++) { $script:mCb[$i].Visible = $false }
  $y = 60 + [math]::Max($n, 1) * 26 + 8
  $btnMTamam.Top = (ws $y); $btnMMuzik.Top = (ws $y); $btnMGenis.Top = (ws ($y + 42))
  if ($script:mGenis) { $btnMGenis.Text = "▴ Şimdiki" } else { $btnMGenis.Text = "▾ Tümü" }
  $btnMGenis.Visible = ($null -ne $d)
  $lblMAlt.Top = (ws ($y + 44))
  $btnMTamam.Enabled = $m.Aktif
  $btnMKapat.Visible = -not $m.Aktif
  $bit = @($L | Where-Object { $_.On }).Count
  if ($m.Aktif -and -not $script:mGenis -and $d) { $lblMAlt.Text = ("Molada {0}/{1} bitti · Tamamlandı = bu adım" -f $bit, $L.Count); $btnMTamam.Text = "Tamamlandı" }
  elseif ($m.Aktif) { $lblMAlt.Text = ("{0}/{1} madde bitti · Tamamlandı = tüm mola" -f $bit, $L.Count); $btnMTamam.Text = "Molayı bitir" } else { $lblMAlt.Text = "Mola başlayınca alarm çalar, liste burada açılır." }
  $yuk = ws ($y + 68)
  $alt = $mw.Bottom
  $mPan.Size = New-Object System.Drawing.Size(((ws $M_GEN) - 4), ($yuk - 4))
  $mw.ClientSize = New-Object System.Drawing.Size((ws $M_GEN), $yuk)
  if ($mw.Visible -and $alt -gt 0) { $wa = [System.Windows.Forms.Screen]::FromControl($mw).WorkingArea; if ($alt -gt $wa.Bottom - 80) { $mw.Top = [math]::Min($wa.Bottom, $alt) - $mw.Height } }
  $script:mYukleniyor = $false
}
function MolaKonumla {
  $x = -1; $y = -1
  if ($null -ne $script:wAyar.mx) { $x = [int]$script:wAyar.mx; $y = [int]$script:wAyar.my }
  $ekranda = $false
  foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) { if ($scr.WorkingArea.Contains((New-Object System.Drawing.Point(($x + 40), ($y + 10))))) { $ekranda = $true } }
  if ($x -lt 0 -or -not $ekranda) {
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $x = $wa.Right - $mw.Width - 16
    $y = $wa.Top + 16
  }
  $mw.Location = New-Object System.Drawing.Point($x, $y)
}
$script:mOnbellek = ""
$script:mOnDeger = $null
function MolaGuncelle {
  # liste dakikada bir (ya da veri degisince) yeniden hesaplanir
  $ok = (Get-Date).ToString("yyyyMMddHHmm") + "|" + $script:veriRev + "|" + $script:mElle + "|" + $script:mGizli
  if ($ok -ne $script:mOnbellek) {
    $script:mOnbellek = $ok
    $m = MolaBul
    if ($m -and $script:mGizli -eq (MolaAnahtar $m) -and -not $script:mElle) { $m = $null }
    if (-not $m -and $script:mElle) { $m = MolaSiradaki }
    $script:mDilim = $null
    if ($m) { $script:mDilim = MolaDilim $m }
    if ($m -and $m.Aktif -and -not $script:mDilim) { GorevYapildi $m.G.Id; $m = $null }
    $dk = ""; if ($m -and $script:mDilim) { $dk = (MolaAnahtar $m) + "|" + $script:mDilim.Bas + "|" + $script:mDilim.Tur }
    if ($dk -ne $script:mDilimSon) {
      if ($dk -ne "" -and $m.Aktif -and $script:mDilim.Tur -eq "su" -and $script:mDilimSon.StartsWith((MolaAnahtar $m) + "|")) { Bildir ("Şimdi " + $script:mDilim.Bas + ": " + $script:mDilim.Ilk) "Bitince mola penceresinde Tamamlandı'ya bas." }
      $script:mDilimSon = $dk
    }
    $script:mOnDeger = $m
  }
  $m = $script:mOnDeger
  if (-not $m) { if ($mw.Visible) { $mw.Hide() }; $script:mSon = ""; return }
  $simdi = Get-Date
  $s = ("{0} {1} {2}   {3}" -f $GunTR[$simdi.DayOfWeek.ToString()], $simdi.Day, $TakipAylar[$simdi.Month - 1], $simdi.ToString("HH:mm:ss"))
  if ($m.Aktif -and $m.G.Bitis -ne "") {
    $bz = $simdi.Date.AddMinutes([int]$m.G.Bitis.Substring(0, 2) * 60 + [int]$m.G.Bitis.Substring(3, 2))
    $kal = $bz - $simdi
    if ($kal.TotalSeconds -gt 0) { $s = $s + ("   ·   bitişe {0:00}:{1:00}" -f [int][math]::Floor($kal.TotalMinutes), $kal.Seconds) } else { $s = $s + "   ·   süre doldu" }
  }
  $lblMSaat.Text = $s
  $btnMMuzik.Visible = ($script:tip -ne "")
  $imza = (MolaAnahtar $m) + "|" + $m.Aktif + "|" + $script:veriRev + "|" + $script:mGenis + "|" + $script:mDilimSon
  if ($imza -ne $script:mSon) { $script:mSon = $imza; MolaIcerik $m }
  if (-not $mw.Visible) {
    MolaKonumla
    $mw.Show()
    if (-not $script:mIlk) { $script:mIlk = $true; $mw.Hide(); $mw.Show() }
    MolaKonumla
  }
  $mw.TopMost = $true
}
function MolaMaddeTik($cb) {
  if ($script:mYukleniyor -or -not $script:mHedef -or -not $script:mHedef.Aktif) { return }
  $m = $script:mHedef; $ds = $m.Tarih.ToString("yyyy-MM-dd")
  $x = $script:mMadde[[int]$cb.Tag]
  if (-not $x) { return }
  if ($x.Ev) {
    $k = "T|$ds|ev0"
    if ($cb.Checked) { $script:SerbestVeri[$k] = (Get-Date).ToString("HH:mm") } elseif ($script:SerbestVeri.ContainsKey($k)) { $script:SerbestVeri.Remove($k) }
  } else {
    $on = @($script:mTum | Where-Object { $_.On -and -not $_.Ev } | ForEach-Object { $_.I })
    if ($cb.Checked) { $on = @($on + $x.I | Sort-Object -Unique) } else { $on = @($on | Where-Object { $_ -ne $x.I }) }
    $k = "M|$ds|" + $m.G.Id
    if ($on.Count -gt 0) { $script:SerbestVeri[$k] = ($on -join ",") } elseif ($script:SerbestVeri.ContainsKey($k)) { $script:SerbestVeri.Remove($k) }
  }
  SerbestKaydet
  $script:veriRev++
  $script:mSon = ""
}
function MolaTetikle($g) {
  $script:mGenis = $false
  Log ("Mola alarmi: " + $g.Id + " " + $g.Ad)
  Bildir ($g.Saat + "  " + $g.Ad) ("Mola başladı: " + @($g.Liste).Count + " madde. Liste ekranda; bitince Tamamlandı'ya bas.")
  $script:mGizli = ""
  if (SesVarMi "GR") {
    if ($script:tip -ne "mj") {
      if ($script:tip -ne "" -and $script:ilacAktif -eq "") { $player.Stop(); $script:tip = "" }
      SonrakiMj
      if ($script:mjOk) { $script:tip = "mj"; $script:durdurZamani = $null } else { [System.Media.SystemSounds]::Exclamation.Play() }
    }
    # ayni anda acilan DURDUR penceresi gereksiz: muzik mola penceresinden durdurulur (ilac penceresi kalir)
    if ($form.Visible -and $script:ilacAktif -eq "") { $form.Hide() }
  }
  $script:mSon = ""
  MolaGuncelle
}
function MolaGoster { $script:mElle = $true; $script:mGizli = ""; $script:mSon = ""; MolaGuncelle }
function MolaGizle {
  $script:mElle = $false
  $mm = MolaBul
  if ($mm) { $script:mGizli = MolaAnahtar $mm }
  MolaGuncelle
}
$btnMKapat.Add_Click({ MolaGizle })
$btnMGenis.Add_Click({ try { $script:mGenis = -not $script:mGenis; $script:mSon = ""; MolaGuncelle } catch { Log ("Mola genislet hatasi: " + $_) } })
$btnMMuzik.Add_Click({ try { Durdur; $btnMMuzik.Visible = $false } catch { Log ("Mola muzik hatasi: " + $_) } })
$btnMTamam.Add_Click({
  try {
    if ($script:mHedef -and $script:mHedef.Aktif) {
      if (-not $script:mGenis -and $script:mDilim) { MolaDilimBitir $script:mHedef $script:mDilim } else { GorevYapildi $script:mHedef.G.Id }
      $script:mOnbellek = ""
      if ($script:tip -ne "") { Durdur }
      $script:mElle = $false
      $script:mSon = ""
      MolaGuncelle
    }
  } catch { Log ("Mola tamam hatasi: " + $_) }
})
$mw.Add_FormClosing({ param($s, $e) if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true; MolaGizle } })
$miMola = New-Object System.Windows.Forms.ToolStripMenuItem("Mola penceresi (göster / gizle)")
$miMola.Add_Click({ if ($mw.Visible) { MolaGizle } else { MolaGoster } })
$menu.Items.Insert(2, $miMola)

$wTimer = New-Object System.Windows.Forms.Timer
$wTimer.Interval = 1000
$wTimer.Add_Tick({
  try { WidgetGuncelle; $script:wHata = "" }
  catch { $m = [string]$_; if ($m -ne $script:wHata) { $script:wHata = $m; Log ("Widget hatasi: " + $m) } }
  try { MolaGuncelle; $script:mHata = "" }
  catch { $m = [string]$_; if ($m -ne $script:mHata) { $script:mHata = $m; Log ("Mola penceresi hatasi: " + $m) } }
})

$timer.Add_Tick({ try { Kontrol; SonPomGuncelle; ArayuzGuncelle; TakipGuncelle; PlanKaydetKontrol; PlanTamamTik; IlacTik } catch { Log ("HATA: " + $_) } })

if ($script:ikonBuyuk) {
  foreach ($fx in @($ana, $form, $takip, $plan, $frmIlac)) { $fx.Icon = $script:ikonBuyuk }
  if ($script:ikonKucuk) { $ni.Icon = $script:ikonKucuk }
}
# Alarm acikken bilgisayar kendiliginden uykuya gecmesin (ekran yine kapanabilir; kapak/guc tusu yine uyutur)
if ($Test -eq "") {
  try {
    Add-Type -Namespace Uyanik -Name Guc -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);' -ErrorAction Stop
    $null = [Uyanik.Guc]::SetThreadExecutionState([uint32]2147483649)   # ES_CONTINUOUS | ES_SYSTEM_REQUIRED
    $uyanikTimer = New-Object System.Windows.Forms.Timer
    $uyanikTimer.Interval = 60000
    $uyanikTimer.Add_Tick({ try { $null = [Uyanik.Guc]::SetThreadExecutionState([uint32]2147483649) } catch { } })
    $uyanikTimer.Start()
    Log "Uyku engellendi (alarm acikken bilgisayar kendiliginden uyumaz)"
  } catch { Log ("Uyku engellenemedi: " + $_) }
}
Log "Alarm basladi (Test='$Test', Sessiz=$Sessiz)"
MjYukle
MjPaneliGuncelle
$timer.Start()
$srvTimer.Start()
$wTimer.Start()
if ($Test -eq "" -and $script:wAyar.acik) { try { WidgetGoster } catch { Log ("Widget acilamadi: " + $_) } }
if ($Test -eq "" -and -not $Sessiz) { AnaGoster }
[System.Windows.Forms.Application]::Run($ctx)
