# Arabicbek — Arab tilini o‘rganish ilovasi

GitHub Pages uchun tayyorlangan PWA. **2-versiya — mehmon rejimidagi sinov nashri.**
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
Supabase ulanmagan. Hisoblar, umumiy reyting, chat va admin panel shu sababli hozircha faol emas.
SQL sxemasida profil ruxsatlari va administrator roliga dastlabki tuzatishlar kiritilgan, lekin token va reyting ma’lumotlarini serverda ishonchli tasdiqlash, autentifikatsiya, RLS, takroriy so‘rovlar va parallel ro‘yxatdan o‘tish sinovlari yakunlanmagan. SQL faylini ishlab turgan ommaviy bazaga hali qo‘llamang.
Pulli xaridlar va shaxsiy to‘lov rekvizitlari o‘chirilgan; ular alohida tasdiq va xavfsiz to‘lov sozlamalaridan keyin yoqiladi.
