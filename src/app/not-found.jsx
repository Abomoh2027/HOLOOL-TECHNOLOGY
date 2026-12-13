export const metadata = {
  title: "الصفحة غير موجودة",
  robots: { index: false, follow: true }
};

export default function NotFound() {
  return (
    <main className="system-page" dir="rtl">
      <section className="system-card">
        <span className="system-kicker">404 · HOLOOL TECHNOLOGY</span>
        <h1>لم نعثر على هذه الصفحة</h1>
        <p>قد يكون الرابط غير صحيح أو أن الصفحة نُقلت إلى مكان آخر.</p>
        <a href="/">العودة إلى الرئيسية</a>
      </section>
    </main>
  );
}
