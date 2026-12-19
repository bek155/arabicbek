# Arabicbek — Arab tilini o‘rganish ilovasi

GitHub Pages uchun tayyorlangan PWA. **3-versiya — autentifikatsiya oynasi va mehmon rejimi.**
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
Supabase ulanmagan. Hisoblar uchun alohida loyiha ulanishi kerak; umumiy reyting, chat va admin panel hali faol emas.
SQL sxemasida profil ruxsatlari va administrator roliga dastlabki tuzatishlar kiritilgan, lekin token va reyting ma’lumotlarini serverda ishonchli tasdiqlash, autentifikatsiya, RLS, takroriy so‘rovlar va parallel ro‘yxatdan o‘tish sinovlari yakunlanmagan. SQL faylini ishlab turgan ommaviy bazaga hali qo‘llamang.
Pulli xaridlar va shaxsiy to‘lov rekvizitlari o‘chirilgan; ular alohida tasdiq va xavfsiz to‘lov sozlamalaridan keyin yoqiladi.

## 3-versiya: Deutschbek tartibidagi autentifikatsiya

Kirish va ro‘yxatdan o‘tish shakllari ko‘rinadi. Ular alohida Arabicbek Supabase loyihasiga mo‘ljallangan. 
`ARABICBEK_CONFIG` ichidagi `supabaseUrl` va `supabaseKey` bo‘sh: haqiqiy hisob uchun loyihaning URL va **publishable/anon** kaliti kiritilishi kerak. **Secret/service_role kalitini GitHub'da saqlamang.**
Supabase Auth Email provider va email tasdiqlash sozlamalarini yoqing; Site URL: https://bek155.github.io/arabicbek/
Dastlab faqat Auth ishlaydi: email hisobining username'i Auth metadata'da, o‘quv natijalari esa qurilmada UID bo‘yicha alohida saqlanadi. Username bu yerda ko‘rinadigan nom, noyob identifikator email hisobidir.
`cloudFeaturesEnabled: false` holatini saqlang: umumiy reyting, chat, admin, to‘lov va bulutli progress bazasi alohida xavfsizlik sinovi talab qiladi. Auth uchun SQL faylini ishga tushirish shart emas.
