# Arabicbek — Arab tilini o‘rganish ilovasi

GitHub Pages uchun tayyorlangan PWA. **4-versiya — alohida Supabase Auth loyihasiga ulangan.**
Antigravity yaratgan dizayn va darslar saqlangan.

## Ishlaydigan qism
- Arab alifbosining 28 ta harfi, A1 darajasining 5 ta tayyor darsi, mashqlar, kartochkalar.
- Mehmon hisobi, qurilmada mahalliy natijalar, marra va tokenlar.
- PWA ikonkasi va birinchi muvaffaqiyatli yuklanishdan keyin oflayn ilova qobig‘i.
- Arabcha talaffuz qurilma va brauzerda mos TTS ovozi mavjudligiga bog‘liq.

## GitHub Pages
1. GitHub’da `bek155/arabicbek` public repozitori yarating.
2. Ushbu papkaning fayllarini repozitoriy ildiziga yuklang.
3. Settings → Pages → Deploy from a branch → main / (root) → Save.
4. Joylash muvaffaqiyatli tugagach, ilova https://bek155.github.io/arabicbek/ manzilida ishlaydi.

## Fayllar
- `index.html`: asosiy ilova
- `manifest.webmanifest`, `sw.js`: PWA va oflayn saqlash
- `icon-192.png`, `icon-512.png`, `icon.svg`: asl ikonka
- `supabase_setup.sql`: ishlanayotgan server sxemasi (hali real bazada sinovdan o‘tkazilmagan)

## Keyingi bosqich
Arabicbek uchun alohida Supabase Auth loyihasi yaratildi. Umumiy reyting, chat va admin panel hali faol emas.
SQL sxemasida profil ruxsatlari va administrator roliga dastlabki tuzatishlar kiritilgan, lekin token va reyting ma’lumotlarini serverda ishonchli tasdiqlash, autentifikatsiya, RLS, takroriy so‘rovlar va parallel ro‘yxatdan o‘tish sinovlari yakunlanmagan. SQL faylini ishlab turgan ommaviy bazaga hali qo‘llamang.
Pulli xaridlar va shaxsiy to‘lov rekvizitlari o‘chirilgan; ular alohida tasdiq va xavfsiz to‘lov sozlamalaridan keyin yoqiladi.

## 3-versiya: Deutschbek tartibidagi autentifikatsiya

Kirish va ro‘yxatdan o‘tish shakllari ko‘rinadi. Ular alohida Arabicbek Supabase loyihasiga mo‘ljallangan. 
`ARABICBEK_CONFIG` ichidagi `supabaseUrl` va `supabaseKey` yangi Arabicbek loyihasi URL va **publishable** kaliti bilan sozlangan. **Secret/service_role kalitini GitHub'da saqlamang.**
Supabase Auth Email provider va email tasdiqlash sozlamalarini yoqing; Site URL: https://bek155.github.io/arabicbek/
Dastlab faqat Auth ishlaydi: email hisobining username'i Auth metadata'da, o‘quv natijalari esa qurilmada UID bo‘yicha alohida saqlanadi. Username bu yerda ko‘rinadigan nom, noyob identifikator email hisobidir.
`cloudFeaturesEnabled: false` holatini saqlang: umumiy reyting, chat, admin, to‘lov va bulutli progress bazasi alohida xavfsizlik sinovi talab qiladi. Auth uchun SQL faylini ishga tushirish shart emas.

## 4-versiya: Supabase loyihasi
Arabicbek alohida loyiha (Mumbai, Free tashkilot) bilan bog‘langan. Hozir faqat Auth ishlatishga mo‘ljallangan. Email tasdiqlash URL va SMTP sozlamalarini Dashboard orqali tekshirish talab etiladi; standart SMTP tashkilot a’zolari bilan cheklangan. Ommaviy ro‘yxatdan o‘tishni server tomonda sinovdan o‘tkazmasdan tasdiqlangan deb hisoblamang.

## Arabcha MP3 talaffuz

`audio/index.js` va MP3 fayllari GitHub Actions orqali Piper ClArTTS modeli yordamida yaratiladi. Brauzer ovoz paketidan mustaqil ishlaydi; birinchi tinglashda internet kerak, avval tinglangan fayllar PWA keshida saqlanishi mumkin. Yangi darslarga audio qo‘shishda Generate Arabic pronunciation workflow'ini qayta ishga tushiring. Sun’iy talaffuzni o‘qituvchi tekshirishi tavsiya etiladi.

## v6 — Majburiy lug‘at

A1: har bir mavjud darsda 20 ta (5 dars); A2: 25 ta, B1: 30 ta, B2: 35 ta, C1: 40 ta (birinchi mavzuli lug‘at darslari). Jami 230 ta majburiy lug‘at yozuvi, barchasi MP3 bilan ta’minlangan. Keyingi Word darslari uchun majburiy so‘zlar soni bosqich bo‘yicha tekshiriladi; yangi audio fayllar alohida generatsiya qilinadi. Ovozlar sun’iy talaffuz; o‘qituvchi tekshiruvi tavsiya etiladi.
