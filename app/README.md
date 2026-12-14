# تطبيق حُلول للتقنية (Android)

تطبيق Flutter للعملاء، مبني على واجهات المحتوى المنشور وواجهات استقبال الطلبات الحالية في Supabase. لا يتضمن لوحة إدارة أو بيانات تجريبية لطلبات العملاء.

## المزايا

- واجهة عربية وإنجليزية مع حفظ اللغة المختارة ودعم RTL/LTR.
- ثيم فاتح وداكن وثلاث لوحات ألوان (المحيط، البنفسجي، الأخضر) مع حفظ تفضيلات المظهر.
- البحث داخل الخدمات وعرض صور أغلفة المشاريع والمحتوى الكامل للمقالات.
- روابط اتصال مباشرة للهاتف وواتساب والبريد والخرائط.
- بوابة عملاء بتسجيل دخول آمن عبر Supabase Auth، تعرض المشاريع وعروض الأسعار والفواتير وتذاكر الدعم والإشعارات وفق سياسات RLS الحالية.
- تسجيل الدخول للعملاء المدعوين فقط؛ لا يوجد تسجيل عام أو إنشاء صلاحيات من بيانات المستخدم القابلة للتعديل.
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

## بوابة العملاء

تستخدم بوابة العملاء Supabase Auth لتسجيل الدخول بالبريد وكلمة المرور واستعادة كلمة المرور. التسجيل الذاتي غير متاح؛ تُدار دعوات العملاء من عمليات الشركة الحالية. بعد تسجيل الدخول تقرأ الواجهة `profiles` و`v_projects` و`quotes` و`invoices` و`v_tickets` و`notifications` فقط. لا يكتب التطبيق إلى سجلات المشاريع أو الفواتير أو عروض الأسعار. تعتمد حماية كل سجل على سياسات RLS في Supabase، وتُعرض البيانات وفق هوية المستخدم المسجل فقط.

## اللغات والمظهر

- اللغة والاتجاه محفوظان محليًا؛ العربية RTL والإنجليزية LTR.
- خيارات المظهر: فاتح أو داكن، مع لوحات ألوان Ocean وViolet وEmerald.
- الخط يستخدم خطوط Android النظامية مع دعم Noto Sans Arabic الموجود على أجهزة Android الحديثة، لضمان عمل النص العربي دون تحميل خط عبر الشبكة.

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
