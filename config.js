/* YKS Dilay Takip - ayarlar. Supabase projesi kurulunca bu iki satır doldurulur.
   Bu anahtar "herkese açık" (publishable / anon) anahtardır; şifre değildir. Verileri koruyan şey
   veritabanındaki erişim kurallarıdır: sadece listedeki iki e-posta (Dilay ve koç) girebilir. */
window.DT_AYAR = {
  SUPABASE_URL: 'https://rmtbjjtmsrccmgfuncmx.supabase.co',
  SUPABASE_KEY: 'sb_publishable_zgInqFuFvFFrGoYeT7vKKw_l0ejsFKL',
  KULLANICI_ALANI: 'dilaytakip.local',   // kullanici adi 'kisi1' -> kisi1@dilaytakip.local (gercek e-posta degil)
  programBaslangic: '2026-11-30',
  sinavTYT: '2027-06-19',
  sinavAYT: '2027-06-20',
  // gunluk 10 pomodoronun baslangic saatleri (5 set x 2 pomodoro, 45 dk)
  pomSaat: ['04:00', '05:15', '07:00', '08:15', '10:00', '11:15', '13:00', '14:15', '16:00', '17:15'],
  // her gun 03:00 kalkis, 20:00 yatis (7 saat uyku · 04:00 ilk pomodoro)
  pomYeniBas: '2026-11-30',
  pomSaatYeni: ['04:00', '05:15', '07:00', '08:15', '10:00', '11:15', '13:00', '14:15', '16:00', '17:15']
};
