export default function sitemap() {
  const baseUrl = "https://holool-technology.vercel.app";
  const lastModified = new Date();
  return [
    {
      url: baseUrl,
      lastModified,
      changeFrequency: "weekly",
      priority: 1
    },
    {
      url: baseUrl + "/privacy",
      lastModified,
      changeFrequency: "yearly",
      priority: 0.3
    }
  ];
}
