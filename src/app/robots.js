export default function robots() {
  const siteUrl = "https://holool-technology.vercel.app";

  return {
    rules: [
      {
        userAgent: "*",
        allow: "/",
        disallow: ["/admin", "/admin/"]
      }
    ],
    sitemap: siteUrl + "/sitemap.xml",
    host: siteUrl
  };
}
