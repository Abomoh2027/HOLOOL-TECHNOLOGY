"use client";

export default function GlobalError({ reset }) {
  return (
    <main className="system-page" dir="rtl">
      <section className="system-card" role="alert">
        <span className="system-kicker">HOLOOL TECHNOLOGY</span>
        <h1>حدث خطأ غير متوقع</h1>
        <p>تعذر إكمال عرض الصفحة. يمكنك إعادة المحاولة، وإذا استمرت المشكلة فتواصل معنا.</p>
        <button type="button" onClick={() => reset()}>إعادة المحاولة</button>
        <a href="/">العودة إلى الرئيسية</a>
      </section>
    </main>
  );
}
