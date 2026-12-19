// Allow the browser to talk to the configured Supabase project (REST, Auth, Edge Functions, Realtime).
function supabaseOrigins() {
  try {
    const url = new URL(process.env.NEXT_PUBLIC_SUPABASE_URL || "");
    return [url.origin, "wss://" + url.host];
  } catch {
    return ["https://*.supabase.co", "wss://*.supabase.co"];
  }
}

// Report-Only first: violations are reported in the browser console without breaking the site.
// After a clean review period, rename the header to "Content-Security-Policy" to enforce it.
const contentSecurityPolicy = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline'",
  "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com",
  "font-src 'self' data: https://fonts.gstatic.com",
  "img-src 'self' data: blob: https:",
  "connect-src 'self' " + supabaseOrigins().join(" "),
  "manifest-src 'self'",
  "worker-src 'self'",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'"
].join("; ");

const nextConfig = {
  poweredByHeader: false,
  compress: true,
  async headers() {
    const securityHeaders = [
      { key: "X-Content-Type-Options", value: "nosniff" },
      { key: "X-Frame-Options", value: "DENY" },
      { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
      { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
      { key: "Strict-Transport-Security", value: "max-age=31536000; includeSubDomains" },
      { key: "Cross-Origin-Opener-Policy", value: "same-origin" },
      { key: "X-DNS-Prefetch-Control", value: "on" }
    ];

    if (process.env.NODE_ENV === "production") {
      securityHeaders.push({ key: "Content-Security-Policy-Report-Only", value: contentSecurityPolicy });
    }

    return [
      {
        source: "/:path*",
        headers: securityHeaders
      },
      {
        // The admin console must never be indexed or cached by shared caches.
        source: "/admin/:path*",
        headers: [
          { key: "X-Robots-Tag", value: "noindex, nofollow" },
          { key: "Cache-Control", value: "no-store" }
        ]
      }
    ];
  },
  async redirects() {
    return [
      {
        source: "/download-app",
        destination: "https://github.com/Abomoh2027/HOLOOL-TECHNOLOGY/releases/download/android-direct-v1.1.1/app-release.apk",
        permanent: false
      }
    ];
  }
};

export default nextConfig;
