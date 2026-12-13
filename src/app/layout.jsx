import "./globals.css";

const siteUrl = "https://holool-technology.vercel.app";
const siteTitle = "حُلول للتقنية | HOLOOL TECHNOLOGY";
const siteDescription = "حلول تقنية وهندسية تساعد المؤسسات على بناء الأنظمة والبرمجيات والتحول الرقمي بثقة.";

export const metadata = {
  metadataBase: new URL(siteUrl),
  title: {
    default: siteTitle,
    template: "%s | حُلول للتقنية"
  },
  description: siteDescription,
  applicationName: "HOLOOL TECHNOLOGY",
  keywords: [
    "حلول تقنية",
    "تطوير الأنظمة",
    "التحول الرقمي",
    "تطوير المواقع",
    "تطبيقات أندرويد",
    "أنظمة ERP",
    "اليمن",
    "صنعاء"
  ],
  alternates: {
    canonical: "/"
  },
  manifest: "/manifest.json",
  icons: {
    icon: "/icon.svg",
    shortcut: "/icon.svg"
  },
  robots: {
    index: true,
    follow: true,
    googleBot: {
      index: true,
      follow: true,
      "max-image-preview": "large",
      "max-snippet": -1,
      "max-video-preview": -1
    }
  },
  openGraph: {
    title: siteTitle,
    description: siteDescription,
    url: siteUrl,
    siteName: "HOLOOL TECHNOLOGY",
    type: "website",
    locale: "ar_YE"
  },
  twitter: {
    card: "summary",
    title: siteTitle,
    description: siteDescription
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
