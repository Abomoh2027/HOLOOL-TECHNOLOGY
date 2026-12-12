export default function sitemap() {
  const baseUrl = "https://holool-technology.vercel.app";
  return [
    { url: baseUrl, changeFrequency: "weekly", priority: 1 },
    { url: baseUrl + "/#services", changeFrequency: "monthly", priority: 0.8 },
    { url: baseUrl + "/#about", changeFrequency: "monthly", priority: 0.6 },
    { url: baseUrl + "/#contact", changeFrequency: "monthly", priority: 0.6 }
  ];
}
