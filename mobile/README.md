# تطبيق حُلول للتقنية — Android

تطبيق عربي RTL مبني بـ Expo SDK 58 وReact Native، ومتكامل مع مشروع Supabase الحالي.

## الوظائف الموجودة

- تسجيل الدخول وإنشاء حساب عميل بالبريد الإلكتروني.
- الملف الشخصي وتحديث الاسم ورقم الهاتف والعنوان.
- استعراض خدمات حُلول المنشورة من قاعدة البيانات.
- عرض المنتجات والباقات التي لها أسعار شراء معتمدة.
- سلة مشتريات وإنشاء طلب عبر RPC الآمن \`create_mobile_order\`.
- متابعة طلبات الشراء وطلبات عروض الأسعار.
- إرسال طلب عرض سعر ورسالة تواصل.
- فتح تذكرة دعم فني للحساب المسجل.
- مركز إشعارات داخل التطبيق مع تعليم الإشعار كمقروء.
- تفضيلات الإشعارات وتسجيل رمز Expo Push للجهاز عند ربط المشروع بـ EAS.
- مساعد ذكي عبر Edge Function الحالية، عند توفر مفتاح مزود الذكاء الاصطناعي في الخادم.

لا يحتوي التطبيق على Service Role Key أو مفاتيح خادم. يستخدم Publishable Key فقط، وتبقى سياسات RLS وEdge Functions هي مصدر التفويض.

## المتطلبات

- Node.js 22.13 أو أحدث.
- Android Studio / Android SDK عند البناء محلياً.
- Expo CLI عبر حزمة المشروع.

## التشغيل

\`\`\`bash
cd mobile
cp .env.example .env
npm install
npm run prepare
npm run setup
npm start
\`\`\`

ثم افتح Expo Go أو استخدم development build على جهاز Android.

## إنشاء APK تجريبي

\`\`\`bash
npm run build:android:release
\`\`\`

سيظهر الملف في:

\`android/app/build/outputs/apk/release/app-release.apk\`

هذه نسخة release تعمل وحدها دون خادم التطوير، لكنها موقّعة بمفتاح debug الافتراضي، فهي للتجربة فقط ولا تصلح للنشر على Google Play.

يمكن أيضاً تنزيل APK من GitHub Actions artifact بعد نجاح سير عمل Android Preview.

## إنشاء نسخة Google Play

1. أنشئ حساب Expo واربط المجلد باستخدام \`eas init\`.
2. أضف متغير \`EXPO_EAS_PROJECT_ID\` في بيئة البناء.
3. جهّز Android application signing credentials عبر EAS.
4. اربط Firebase Cloud Messaging (FCM v1) في إعدادات Android Push الخاصة بمشروع Expo.
5. أضف متغيرات Supabase العامة من \`.env.example\` إلى بيئة EAS.
6. نفّذ \`eas build --platform android --profile production\`.
7. ارفع ملف AAB إلى Google Play Console بعد مراجعة سياسة الخصوصية وبيانات المتجر.

## الإشعارات

الإشعارات داخل التطبيق تعمل عبر جدول Supabase \`notifications\`. تسجيل إشعارات Push يتطلب ربط تطبيق Expo بـ EAS وتهيئة FCM v1. عند عدم ضبط \`EXPO_EAS_PROJECT_ID\` يظل مركز الإشعارات داخل التطبيق متاحاً، ولا يحاول التطبيق تسجيل Push Token.

## الدفع

إنشاء الطلب ينشئ طلباً وفاتورة مسودة وفق تدفق Supabase الحالي. لا يدعي التطبيق إتمام دفعة إلكترونية؛ تتم مراجعة الفاتورة وإصدارها من نظام الشركة أولاً.

## الأمان

- لا تضع أي مفتاح يبدأ بـ \`service_role\` أو \`sb_secret_\` في متغير \`EXPO_PUBLIC_\`.
- لا تضع كلمات المرور أو أسرار مزود الدفع داخل التطبيق.
- لا تعتمد على إخفاء الأزرار كبديل عن RLS.
- ملفات Android المولدة وملفات البيئة مستبعدة من Git.
