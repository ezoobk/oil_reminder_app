# دالة `notify` — إشعارات الخادم (FCM)

ترسل إشعاراً إلى هاتف المستخدم عند:

| الحدث | من يصله الإشعار |
|---|---|
| ورشة سجّلت تغيير زيت لسيارة غير مرتبطة بها (`workshop_links` INSERT بحالة `pending`) | صاحب السيارة: «ورشة … سجّلت تغيير زيت — أكّد أو ارفض» |
| تفعيل حساب ورشة من لوحة الإدارة (`workshops` UPDATE إلى `active`) | صاحب الورشة: «تم تفعيل حسابك» |

التطبيق يسجّل رمز الجهاز في جدول `device_tokens` (الترحيل `0008_push.sql`) عند الدخول، ويحذفه عند الخروج.
التذكير بموعد تغيير الزيت نفسه يبقى إشعاراً محلياً على الجهاز ولا يحتاج هذه الدالة.

## ما تفعله أنت (مرة واحدة)

### 1) مشروع Firebase
1. افتح https://console.firebase.google.com ← **Add project** (اسم مثل `addad`)، Analytics اختياري.
2. داخل المشروع: **Add app ← Android**، واكتب اسم الحزمة بالضبط: `ly.addad.app`.
3. نزّل `google-services.json` وضعه في `android/app/google-services.json`.
   الملف مستثنى من Git (`.gitignore`) — لا ترفعه. بدونه يُبنى التطبيق عادياً لكن بلا إشعارات خادم.

### 2) مفتاح حساب الخدمة (للدالة فقط)
1. Firebase ← ⚙️ **Project settings ← Service accounts ← Generate new private key** ← يُنزَّل ملف JSON.
2. هذا الملف سرّ: لا تضعه في المستودع ولا ترسله في محادثة.

### 3) نشر الدالة (Supabase CLI على جهازك)
```bash
supabase login
supabase link --project-ref <معرّف مشروعك>
# سرّ عشوائي تختاره أنت يحمي الدالة من أي طلب لا يأتي من Webhooks
supabase secrets set WEBHOOK_SECRET=<نص عشوائي طويل>
supabase secrets set FCM_SERVICE_ACCOUNT="$(cat path/to/service-account.json)"
supabase functions deploy notify --no-verify-jwt
```
على Windows (PowerShell) بدل السطر الثاني:
`supabase secrets set FCM_SERVICE_ACCOUNT="$(Get-Content path\to\service-account.json -Raw)"`
أو من لوحة Supabase: **Edge Functions ← Secrets** والصق محتوى الملف كاملاً.

`SUPABASE_URL` و`SUPABASE_SERVICE_ROLE_KEY` تتوفّر للدالة تلقائياً.

### 4) شغّل الترحيل
في SQL Editor: `supabase/migrations/0008_push.sql` (بعد 0007).

### 5) Database Webhooks (لوحة Supabase ← Database ← Webhooks ← Create)
أنشئ اثنين بالإعداد نفسه إلا الجدول والحدث:

| الحقل | Webhook 1 | Webhook 2 |
|---|---|---|
| Table | `workshop_links` | `workshops` |
| Events | Insert | Update |
| Type | Supabase Edge Functions ← `notify` | نفسه |
| Method | POST | POST |
| HTTP Header | `x-webhook-secret` = قيمة `WEBHOOK_SECRET` | نفسه |

### 6) جرّب
1. ابنِ التطبيق بعد وضع `google-services.json` وسجّل الدخول بحساب زبون على هاتف Android حقيقي (اسمح بالإشعارات).
2. تحقّق أن صفاً ظهر في `device_tokens`.
3. من حساب ورشة سجّل تغيير زيت لسيارة هذا الزبون غير مرتبطة بالورشة ← يجب أن يصل الإشعار.
4. سجلات الدالة: **Edge Functions ← notify ← Logs**.

## للمطوّر
```bash
deno test supabase/functions/notify/messages_test.ts   # منطق الرسائل
deno check supabase/functions/notify/index.ts
```
الرموز التي يرفضها FCM (`UNREGISTERED`/`INVALID_ARGUMENT`) تُحذف من `device_tokens` تلقائياً.
