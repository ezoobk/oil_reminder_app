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

- **أيقونة المتجر 512×512:** جاهزة في `docs/store/play-icon-512.png`. أيقونة التطبيق نفسها (Android بكل المقاسات، وأيقونة متكيّفة لـ Android 8+، والويب) مأخوذة من «أيقونة التطبيق» في الهوية البصرية.
- **سياسة الخصوصية:** جاهزة في `docs/privacy-policy.html`. قبل النشر:
  1. القيم معبّأة (الجهة المشغّلة، بريد التواصل، تاريخ السريان 24 ديسمبر 2026). الملف مستقل: الأنماط والشعار داخله، فلا يحتاج ملفاً آخر.
  2. ارفعه على رابط عام. أبسط طريقة: افتح app.netlify.com/drop واسحب الملف (مجاني)، أو Google Sites. ثم ضع الرابط في Play Console ← App content ← Privacy policy.
- **نموذج «أمان البيانات» (Data safety):** أجب بما في السياسة: يجمع الاسم والهاتف واسم المستخدم (الحساب)، والصور (اختيارية)، ونشاط التطبيق، ومعرّفات الجهاز (رمز الإشعارات)، وتقارير الأعطال. لا يجمع الموقع. البيانات مشفّرة أثناء النقل، ولا تُباع ولا تُشارك لأغراض إعلانية. يمكن طلب حذفها.
- **حذف الحساب:** Google Play يطلب أن يستطيع المستخدم حذف حسابه **من داخل التطبيق ومن رابط ويب**. داخل التطبيق: الإعدادات ← «حذف الحساب»، وللورشة: «الورشة» ← «حذف حساب الورشة» (الترحيل 0012). رابط الويب: ضع في Play Console ← App content ← Data deletion رابط سياسة الخصوصية نفسه، ففيها قسم «مدة الحفظ والحذف» يشرح الطريقتين.
- لقطات شاشة للهاتف (2 على الأقل) ووصف قصير وطويل.

## 5. لوحة الإدارة على رابط (GitHub Pages)

`.github/workflows/pages.yml` يبني لوحة الإدارة ويضعها مع سياسة الخصوصية:
- السياسة: `https://ezoobk.github.io/oil_reminder_app/privacy-policy.html`
- لوحة الإدارة: `https://ezoobk.github.io/oil_reminder_app/admin/`

مرة واحدة: Settings ← Pages ← Source: **GitHub Actions**. وإن رُفض النشر من الفرع: Settings ← Environments ← github-pages ← أضف الفرع. الدخول بحساب عادي دوره `admin` في جدول `profiles`.

## 6. من نسي كلمة المرور

لا بريد حقيقي للحسابات. يتصل صاحب الحساب بالإدارة، فيضغط المدير زر المفتاح بجانبه في «المستخدمون»، ويقرأ له الكلمة المؤقتة (الترحيل 0013). يغيّرها المستخدم بعد الدخول من «تغيير كلمة المرور». تأكّد من هوية المتصل قبل ذلك.

## 7. نسخة Google Play الموقّعة (AAB) من GitHub

`.github/workflows/release-aab.yml` يبني ملف AAB موقّعاً بمفتاحك، ويرفع رقم الإصدار (versionCode) تلقائياً مع كل بناء. لا يرفع شيئاً إلى Play: تنزّل الملف وترفعه أنت.

1. أنشئ المفتاح على جهازك كما في القسم 1 (`addad-upload.jks`). احفظه مع كلمة المرور ونسخة احتياطية خارج المستودع.
2. حوّله إلى نص base64 في PowerShell:
   ```
   [Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\Users\$env:USERNAME\addad-upload.jks")) | Set-Clipboard
   ```
3. GitHub ← Settings ← Secrets and variables ← Actions، أضف:
   - `ANDROID_KEYSTORE_BASE64`: الصق النص.
   - `ANDROID_KEYSTORE_PASSWORD` و`ANDROID_KEY_PASSWORD`: كلمتا المرور.
   - `ANDROID_KEY_ALIAS`: `upload`.
4. للبناء أرسل وسماً (tag) بالإصدار من مجلد المشروع:
   ```
   git tag v1.0.0
   git push origin v1.0.0
   ```
   ثم Actions ← «Release AAB (signed)» ← Artifacts ← `addad-release-aab`.

إن نقص أي سر يتوقف البناء ويذكر الناقص، ولا يوقّع بمفتاح تطوير أبداً.

## 8. تقارير الأعطال (Sentry) في البناء الآلي

بعد إنشاء المشروع في sentry.io (القسم 2)، أضف سراً باسم `SENTRY_DSN` بقيمة الـ DSN. تستعمله نسخة التجربة (APK) والنسخة الموقّعة (AAB) تلقائياً. بدونه تُبنى النسختان بلا تقارير.

## 9. Supabase المجاني: إبقاؤه مستيقظاً ونسخة احتياطية

`.github/workflows/supabase-keepalive.yml` يعمل مرتين في الأسبوع: يلمس قاعدة البيانات حتى لا يتوقف المشروع (المجاني يتوقف بعد أسبوع بلا نشاط)، ويأخذ نسخة احتياطية **مشفّرة** من قاعدة البيانات تبقى 90 يوماً في Artifacts. التشفير ضروري، لأن ملفات Artifacts في مستودع عام يستطيع أي مستخدم GitHub تنزيلها.

- **يبدأ العمل بعد دمج PR #1 في main،** لأن GitHub لا يشغّل المهام المجدولة إلا من الفرع الرئيسي.
- الإبقاء مستيقظاً يعمل بالسرّين الموجودين أصلاً.
- للنسخة الاحتياطية أضف سرّين:
  - `SUPABASE_DB_URL`: من Supabase ← Connect ← **Session pooler** (ليس Direct)، ومعها كلمة مرور قاعدة البيانات.
  - `BACKUP_PASSPHRASE`: عبارة طويلة تختارها **وتحفظها**. بدونها لا تُفتح النسخة.
- لفك نسخة:
  ```
  gpg --decrypt addad-db-YYYY-MM-DD.sql.gz.gpg > addad-db.sql.gz
  ```
- النسخة تشمل الجداول والحسابات وفهرس الصور، لا ملفات الصور نفسها.
