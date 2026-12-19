import "./globals.css";
import "./polish.css";
import PageEnhancements from "../components/PageEnhancements";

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
  authors: [{ name: "HOLOOL TECHNOLOGY", url: siteUrl }],
  creator: "HOLOOL TECHNOLOGY",
  publisher: "HOLOOL TECHNOLOGY",
  category: "technology",
  formatDetection: { telephone: true, email: true, address: false },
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
  themeColor: "#071a33",
  colorScheme: "light"
};

// Structured data helps search engines understand the business. Values mirror the public contact details on the site.
const organizationJsonLd = {
  "@context": "https://schema.org",
  "@type": "ProfessionalService",
  name: "حُلول للتقنية",
  alternateName: "HOLOOL TECHNOLOGY",
  url: siteUrl,
  description: siteDescription,
  email: "Eng.allessani@gmail.com",
  telephone: "+967773658308",
  inLanguage: "ar",
  areaServed: { "@type": "Country", name: "اليمن" },
  address: {
    "@type": "PostalAddress",
    addressLocality: "صنعاء",
    addressCountry: "YE"
  },
  contactPoint: [{
    "@type": "ContactPoint",
    contactType: "customer support",
    telephone: "+967773658308",
    email: "Eng.allessani@gmail.com",
    availableLanguage: ["ar", "en"]
  }]
};

export default function RootLayout({ children }) {
  return (
    <html lang="ar" dir="rtl">
      <body>
        <script
          type="application/ld+json"
          dangerouslySetInnerHTML={{
            __html: JSON.stringify(organizationJsonLd).replace(/</g, "\\u003c")
          }}
        />
        {children}
        <div className="site-legal-bar">
          <a href="/privacy">سياسة الخصوصية</a>
        </div>
        <PageEnhancements />
      </body>
    </html>
  );
}
