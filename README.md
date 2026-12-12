# HOLOOL TECHNOLOGY — حُلول للتقنية

المصدر البرمجي لموقع شركة حُلول للتقنية ولوحة الإدارة.

## بنية المشروع

التطبيق موجود داخل مجلد \`src/\`، ويستخدم Next.js وReact وSupabase.

- \`src/app/page.jsx\`: الموقع العام ونماذج التواصل وطلب الخدمة.
- \`src/app/admin/page.jsx\`: لوحة الإدارة المحمية بتسجيل الدخول وصلاحية \`settings.manage\`.
- \`src/lib/supabase.js\`: عميل Supabase للمتصفح.
- \`src/public/\`: manifest وأيقونة وService Worker.
- \`src/.env.example\`: أسماء متغيرات البيئة المطلوبة دون أي مفاتيح فعلية.

## التشغيل المحلي

1. ثبّت Node.js المتوافق مع إصدار Next.js المحدد في \`src/package.json\`.
2. انسخ \`src/.env.example\` إلى \`src/.env.local\`.
3. أدخل قيم \`NEXT_PUBLIC_SUPABASE_URL\` و\`NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY\` من إعدادات مشروع Supabase.
4. نفّذ:

\`\`\`bash
cd src
npm install
npm run dev
\`\`\`

لإنشاء نسخة الإنتاج:

\`\`\`bash
npm run build
npm start
\`\`\`

## إعداد Vercel

اضبط Root Directory إلى \`src\`، وأضف متغيري البيئة السابقين في Production وPreview وDevelopment. لا تضع مفاتيح Service Role أو كلمات مرور قاعدة البيانات داخل المستودع أو في أي متغير يبدأ بـ \`NEXT_PUBLIC_\`.

## تكامل Supabase

يتوقع الموقع وجود دالة Edge باسم \`submit-quote-request\` وأخرى باسم \`submit-contact-message\`. وتستخدم لوحة الإدارة جدول \`admin_demo_records\` وRPC باسم \`current_user_has_permission\` وسياسة الصلاحيات \`settings.manage\`.

تُستخدم بيانات الشركة من \`system_settings\` بالمفتاح \`company\`. يجب أن تظل سياسات RLS هي مصدر الحماية الفعلي؛ إخفاء عناصر الواجهة ليس بديلاً عن التفويض على الخادم.

## ملاحظات

- لا يحتوي هذا المستودع على أسرار أو مفاتيح تشغيلية.
- ملفات \`.env.local\` وملفات البناء والكاش مستبعدة من Git.
- البيانات في \`admin_demo_records\` تجريبية ويجب ألا تُعامل كسجلات أعمال فعلية.
