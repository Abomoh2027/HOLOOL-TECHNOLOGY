import "./globals.css";

export const metadata = {
  title: "حُلول للتقنية | HOLOOL TECHNOLOGY",
  description: "حلول تقنية وهندسية تساعد الأفراد والمنشآت على التطور والتحول الرقمي.",
  applicationName: "HOLOOL TECHNOLOGY",
  manifest: "/manifest.json",
  icons: { icon: "/icon.svg", shortcut: "/icon.svg" },
  metadataBase: new URL("https://holool-technology.vercel.app"),
  openGraph: {
    title: "حُلول للتقنية | HOLOOL TECHNOLOGY",
    description: "حلول تقنية وهندسية تُحوّل أفكارك إلى واقع.",
    type: "website",
    locale: "ar_YE"
  }
};

export const viewport = {
  width: "device-width",
  initialScale: 1,
  themeColor: "#071a33"
};

export default function RootLayout({ children }) {
  return (
    <html lang="ar" dir="rtl">
      <body>{children}</body>
    </html>
  );
}
