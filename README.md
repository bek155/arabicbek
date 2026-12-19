# Arabicbek — Arab tilini o‘rganish ilovasi

`Arabicbek` — GitHub Pages va Supabase uchun tayyorlangan oflayn qo‘llab-quvvatlanadigan veb-ilova (PWA).

## Papka tarkibi
- `index.html` — ilovaning asosiy HTML/CSS/JS kodi (A1 bosqichi uchun 5 ta tayyor dars, 28 ta harfli interaktiv arab alifbosi, harakatlar, kartochkalar, moslashtirish, marra, reyting, bozor va admin panel)
- `manifest.webmanifest` — PWA o‘rnatish sozlamalari
- `sw.js` — oflayn ishlash uchun Service Worker
- `icon-192.png`, `icon-512.png`, `icon.svg` — ilova ikonkalari
- `supabase_setup.sql` — Supabase bazasi uchun to‘liq SQL skripti

## 1. GitHub Pages’ga joylash
1. GitHub’da `Arabicbek` (yoki `arabicbek`) nomli yangi public repozitoriy yarating.
2. Ushbu papkadagi barcha fayllarni (`index.html`, `manifest.webmanifest`, `sw.js`, `icon-192.png`, `icon-512.png`, `icon.svg`) repozitoriyga yuklang (`Add file -> Upload files`).
3. Repozitoriyda **Settings → Pages** bo‘limiga kiring:
   - **Source:** `Deploy from a branch`
   - **Branch:** `main` / `/ (root)` → **Save**.
4. 1–2 daqiqada ilova `https://<username>.github.io/Arabicbek/` manzilida ochiladi.

## 2. Supabase ulash (reyting, bulut hisobi, admin panel)
Ilova Supabase’siz ham **Mehmon rejimi**da to‘liq ishlaydi. Bulutli hisob, Marra reytingi, profil rasmi va Admin paneldan Word (`.docx`) dars yuklashni yoqish uchun:
1. [Supabase](https://supabase.com) da `arabicbek` nomli yangi loyiha oching.
2. **SQL Editor** bo‘limiga `supabase_setup.sql` faylidagi barcha kodni joylab **Run** bosing.
3. **Project Settings → API** dan `Project URL` va `anon` (yoki `publishable`) kalitni oling.
4. `index.html` boshidagi `window.ARABICBEK_CONFIG` bo‘limiga `supabaseUrl` va `supabaseKey` qiymatlarini kiriting (va kerak bo‘lsa `APP_VERSION` ni `2` ga oshirib GitHub’ga qayta saqlang).
