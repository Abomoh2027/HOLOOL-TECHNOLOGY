# تطبيق حُلول للتقنية (Android)

تطبيق Flutter للعملاء، مبني على واجهات المحتوى المنشور وواجهات استقبال الطلبات الحالية في Supabase. لا يتضمن لوحة إدارة أو بيانات تجريبية لطلبات العملاء.

## المزايا

- واجهة عربية وإنجليزية مع حفظ اللغة المختارة.
- الخدمات والمشاريع المنشورة والمقالات والأسئلة الشائعة من قاعدة حُلول.
- تخزين مؤقت محلي للمحتوى العام وعرض آخر نسخة عند انقطاع الشبكة.
- إرسال عروض الأسعار عبر Edge Function \`submit-quote-request\`.
- إرسال رسائل التواصل عبر Edge Function \`submit-contact-message\`.
- إظهار الرقم المرجعي عند نجاح الإرسال.
- لا توجد كتابة مباشرة إلى جداول الطلبات أو الرسائل، ولا يوجد دخول مسؤول في نسخة العملاء.

## المتطلبات

- Flutter SDK على القناة المستقرة.
- Android SDK وJDK متوافقان مع نسخة Flutter.
- قيم الاتصال العامة بمشروع Supabase.

## تهيئة Android

المصدر المرفق لا يحتوي مجلد Android الأصلي. أنشئ المنصة مرة واحدة من مجلد التطبيق:

\`\`\`bash
cd app
bash scripts/bootstrap_android.sh
flutter pub get
\`\`\`

## التشغيل المحلي

استخدم عنوان Supabase ومفتاح Publishable العام فقط. لا تستخدم \`service_role\` أو أي مفتاح سري في تطبيق الهاتف:

\`\`\`bash
flutter run \\
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \\
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_PUBLIC_KEY
\`\`\`

## الفحص وبناء APK تجريبي

\`\`\`bash
flutter analyze
flutter test
flutter build apk --debug \\
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \\
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_PUBLIC_KEY
\`\`\`

يُشغّل GitHub Actions تحليل Flutter والاختبارات وبناء APK تجريبي عند فتح طلب مراجعة أو تحديث فرع التطبيق، ويحفظ الملف كـ artifact لمدة سبعة أيام.

## إعداد إصدار Google Play

يتطلب النشر إنشاء مفتاح توقيع مملوكًا للجهة، وإعداد \`key.properties\` وملف Gradle الخاص بالتوقيع خارج Git، ومراجعة سياسة الخصوصية وبيانات المتجر وأذونات Android. لا يحتوي هذا المستودع على مفتاح توقيع أو أسرار تشغيلية، ولم يتم نشر التطبيق على Google Play.

## عقود Supabase المستخدمة

- \`services\` + \`service_translations\`
- \`portfolio_projects\` + \`portfolio_project_translations\`
- \`articles\` + \`article_translations\`
- \`faqs\` + \`faq_translations\`
- \`system_settings\` (المفتاح \`company\` و\`is_public = true\` فقط)
- Edge Functions: \`submit-quote-request\` و\`submit-contact-message\`

تُرسل النماذج مع \`source: android\`. تظل قواعد التحقق وتحديد معدل الطلبات وتسجيلها في الخادم داخل Edge Functions. لا يستعلم التطبيق عن \`quote_requests\` أو \`contact_messages\` مباشرة.


## بوابة العميل

- تسجيل حساب عبر البريد وكلمة المرور مع تأكيد البريد وإعادة تعيين كلمة المرور.
- الملف الشخصي يحفظ اللغة المختارة (العربية أو الإنجليزية) في ملف المستخدم.
- عرض طلبات الأسعار وعروض الأسعار الحالية والرد عليها (قبول، رفض، أو طلب تعديل).
- متابعة المشاريع ونسبة الإنجاز والمهام المسموح للعميل برؤيتها فقط.
- عرض الفواتير والمدفوعات غير المسودّة.
- فتح تذاكر الدعم والرد على الرسائل العامة؛ الرسائل الداخلية لا تظهر للعميل.
- مركز إشعارات داخل التطبيق، مع تحديث فوري لإشعارات التطبيق عبر Supabase Realtime.
- فتح المستندات الخاصة عبر روابط موقعة قصيرة الصلاحية، مع بقاء التخزين خاصًا.
- كل استعلام عميل يستخدم جلسة Supabase ويخضع لسياسات RLS. لا تحتوي نسخة الهاتف على مفتاح service-role.

## التوزيع والتوقيع

يُنشئ سير العمل `.github/workflows/android-app-ci.yml` نسخة Debug للفحص الآلي. أما إصدار Production فيتطلب مفتاح توقيع مملوكًا لحُلول.

سير العمل اليدوي `.github/workflows/android-signed-release.yml` يبني AAB موقّعًا وملفات APK منفصلة حسب ABI. لإعداده، أضف الأسرار التالية إلى إعدادات GitHub Actions:

- `ANDROID_KEYSTORE_BASE64`: ملف keystore بصيغة Base64.
- `ANDROID_KEY_ALIAS`: اسم المفتاح داخل keystore.
- `ANDROID_KEY_PASSWORD`: كلمة مرور المفتاح.
- `ANDROID_STORE_PASSWORD`: كلمة مرور ملف keystore.
- `PLAY_STORE_SERVICE_ACCOUNT_JSON` (اختياري): حساب خدمة Google Play للنشر إلى مسار الاختبار الداخلي.

مثال إنشاء keystore محليًا (احتفظ بالملف وكلمات المرور خارج المستودع، وخذ نسخة احتياطية آمنة):

```bash
keytool -genkeypair -v -keystore holool-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias holool-release
base64 -w 0 holool-release.jks
```

لا تضع ملف keystore أو `key.properties` أو أي كلمة مرور في Git. جهّز أسرار GitHub يدويًا قبل تشغيل سير العمل. لا يُنشر التطبيق إلى Google Play تلقائيًا؛ النشر الداخلي يتطلب اختيار `publish_to_play` وتوفير سر حساب الخدمة.

## الإشعارات

مركز الإشعارات داخل التطبيق يتحدّث فور ورود إشعار جديد للمستخدم. إرسال إشعار للنظام عندما يكون التطبيق مغلقًا يحتاج إعداد مزود Push للتطبيق، وتسجيل معرفات الأجهزة، وإضافة بيانات اعتماد المزود إلى أسرار Supabase. لا تُعد إشعارات الخلفية مفعلة بمجرد تشغيل Realtime.

## ملاحظات إصدار

- لم تُفعّل مدفوعات إلكترونية في هذا التطبيق؛ الفواتير والمدفوعات المعتمدة تظهر للعميل للقراءة فقط.
- لم تُضف شاشة إدارة أو أدوات مالية للعميل.
- يجب اختبار التسجيل، تأكيد البريد، رد عروض الأسعار، المستندات، والدعم بحساب عميل حقيقي وعلى جهاز Android فعلي قبل اعتماد الإصدار النهائي.
