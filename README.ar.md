# نظفها — النسخة المستقلة (Flutter + Supabase)

هذه نسخة مبنية من الصفر لتعمل بشكل مستقل بالكامل على **Flutter** و**Supabase**، بدون Replit وبدون Expo Go وبدون Clerk.

## 1. إعداد Supabase (خطوة واحدة)
1. أنشئ مشروعاً جديداً في [Supabase](https://supabase.com).
2. افتح **SQL Editor** في لوحة Supabase، والصق محتوى الملف `supabase/migrations/001_init.sql` وشغّله.
   - هذا ينشئ الجداول (`profiles`, `cleanup_photos`, `cleanup_spots`, `cleanup_members`)، ودوال الأمان وحساب النقاط والمسافات (`5m` و`50m`)، ومخزن الصور `cleanup-photos`.
3. (اختياري/لتفعيل تحليل الصور بالذكاء الاصطناعي):
   - انشر الدالة `supabase/functions/analyze-photo`:
     ```bash
     supabase functions deploy analyze-photo
     supabase secrets set OPENAI_API_KEY=sk-your-key
     ```
4. لتفعيل تسجيل الدخول عبر Google (اختياري بجانب البريد الإلكتروني):
   - من **Authentication -> Providers -> Google** فعّل Google وأضف رابط الرجوع `nadhif://auth-callback` في **Redirect URLs**.
5. من **Project Settings -> API** انسخ:
   - `Project URL` (`SUPABASE_URL`)
   - `anon public` key (`SUPABASE_ANON_KEY`)

## 2. بناء ملف APK على جهازك (مع Android SDK الموجود لديك)
1. ثبّت **Flutter SDK** على Windows وأضف مجلد `flutter\bin` إلى `PATH`.
2. شغّل من داخل مجلد `nadhif_app`:
   ```powershell
   .\build_apk.ps1 -SupabaseUrl "https://YOUR_PROJECT.supabase.co" -SupabaseAnonKey "YOUR_ANON_KEY"
   ```
3. ستجد ملف التثبيت الجاهز للهاتف هنا:
   `build\app\outputs\flutter-apk\app-release.apk`

## 3. أو بناء APK أونلاين عبر GitHub Actions
إذا رفعت مجلد `nadhif_app` إلى مستودع GitHub:
- افتح تبويب **Actions** -> **Build Nadhif Android APK** -> **Run workflow** وأدخل `supabase_url` و`supabase_anon_key` لتحصل على رابط تحميل مباشر لملف `app-release.apk`.
