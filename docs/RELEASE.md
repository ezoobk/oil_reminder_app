# قبل النشر على Google Play

ما جهّزه الكود، وما يحتاج منك خطوة بنفسك.

## جاهز في الكود

- معرّف التطبيق و `namespace`: `ly.addad.app`.
- لا حسابات تجريبية ولا كلمات مرورها في نسخة Release (تُبنى فقط مع `--dart-define=ADDAD_DEMO=true` للاختبارات).
- لا إذن `SCHEDULE_EXACT_ALARM`: التذكيرات تُجدول بتوقيت غير دقيق (قد تتأخر دقائق)، وهذا يتوافق مع سياسة Google Play.
- معرّفات الإشعارات منفصلة لكل سيارة.
- تقارير الأعطال عبر Sentry، تعمل حين تضع `SENTRY_DSN`.
- اختبارات RLS في `supabase/tests`.
- إشعارات الخادم (FCM): تعمل حين تضع `android/app/google-services.json` وتنشر دالة `notify`؛ بدونهما يُبنى التطبيق عادياً.

## 1. مفتاح التوقيع (مرة واحدة، واحفظه جيداً)

من دونه لا تستطيع تحديث التطبيق لاحقاً. لا ترفعه إلى Git ولا ترسله لأحد.

1. في سطر الأوامر على Windows (يأتي `keytool` مع Android Studio):

   ```
   keytool -genkey -v -keystore C:\Users\%USERNAME%\addad-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

   اختر كلمة مرور واحفظها مع الملف في مكان آمن (ونسخة احتياطية).
2. انسخ `android/key.properties.example` إلى `android/key.properties` وضع المسار وكلمتي المرور. الملف مستثنى من Git.
3. ابنِ:

   ```
   flutter build appbundle --release --dart-define-from-file=supabase.env.json
   ```

   الناتج في `build/app/outputs/bundle/release/app-release.aab`. ارفعه في Play Console، وفعّل «Play App Signing».

## 2. تقارير الأعطال (Sentry)

1. أنشئ حساباً مجانياً على sentry.io، ثم مشروعاً من نوع **Flutter** باسم `addad`.
2. انسخ الـ DSN من إعدادات المشروع (Client Keys).
3. ضعه في `supabase.env.json` تحت `SENTRY_DSN`. بدونه لا يُرسل شيء.

لا نرسل بيانات الشخص ولا لقطات الشاشة: آثار الأعطال فقط.

## 3. الإشعارات من الخادم (Firebase)

انظر `supabase/functions/notify/README.md`.

## 4. ما يحتاجه Play Console منك

- سياسة خصوصية على رابط عام (التطبيق يجمع: اسم المستخدم، الاسم، الهاتف، المدينة، بيانات السيارة والعداد).
- نموذج «أمان البيانات» بما سبق.
- لقطات شاشة وأيقونة 512×512 (الأيقونة في `web/icons/Icon-512.png`).
