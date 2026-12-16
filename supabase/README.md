# إعداد Supabase لتطبيق «عدّاد»

خطوات تُنفَّذ مرة واحدة. تأخذ نحو 15 دقيقة.

## 1. إنشاء المشروع

1. ادخل [supabase.com](https://supabase.com) وأنشئ مشروعاً جديداً باسم `addad`.
2. اختر أقرب منطقة متاحة لليبيا (مثلاً Frankfurt).
3. احفظ كلمة مرور قاعدة البيانات في مكان آمن. لا تضعها في الكود ولا في المحادثة.

## 2. إيقاف تأكيد البريد

الدخول في التطبيق باسم مستخدم وكلمة مرور، والبريد داخلي لا يُرسَل إليه شيء.

Authentication ← Sign In / Providers ← Email ← أوقف **Confirm email** ← Save.

## 3. إنشاء الجداول

1. SQL Editor ← New query.
2. الصق محتوى `supabase/migrations/0001_init.sql` كاملاً ← Run.
3. يجب أن ترى `Success`. تشغيله مرة ثانية آمن.

## 4. ربط التطبيق

1. Project Settings ← API: انسخ **Project URL** و **anon public key**.
2. انسخ الملف `supabase.env.example.json` في جذر المشروع إلى `supabase.env.json` وضع القيمتين فيه.
   هذا الملف مُستثنى من Git فلا يُرفع.
3. شغّل التطبيق:

```
flutter pub get
flutter run --dart-define-from-file=supabase.env.json
```

بدون هذا الملف يعمل التطبيق محلياً فقط (للتطوير)، وتظهر في السجل رسالة «Supabase غير مُعدّ».

## 5. جعل حسابك مسؤولاً

بعد أن تسجّل حساباً لنفسك من التطبيق، افتح SQL Editor وشغّل (غيّر اسم المستخدم):

```sql
update public.profiles set role = 'admin' where username = 'اسم_المستخدم';
```

لا يمكن إنشاء حساب مسؤول من التطبيق نفسه.

## 6. تفعيل ورشة سجّلت

الورشة تُسجَّل بحالة `pending`. إلى أن تجهز لوحة الإدارة:

```sql
update public.workshops set status = 'active' where shop_name = 'اسم الورشة';
```

## ما الموجود على الخادم الآن

| الجدول | المحتوى |
| --- | --- |
| `profiles` | الحسابات (زبون، ورشة، مسؤول) |
| `workshops` | الورش وحالة الطلب |
| `vehicles` | السيارات |
| `odometer_readings` | قراءات العداد |
| `maintenance_logs` | تغيير الزيت والصيانة والتكلفة |
| `app_events` | أحداث القياس |

في هذه المرحلة تنتقل **الحسابات** فقط إلى الخادم. السيارات وبيانات الورشة ما زالت على الجهاز، ونقلها هو مهمة الأسبوع 2.
