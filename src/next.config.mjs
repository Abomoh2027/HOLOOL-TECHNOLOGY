const nextConfig = {
  poweredByHeader: false,
  compress: true,
  async headers() {
    return [
      {
        source: "/:path*",
        headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "X-Frame-Options", value: "DENY" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
          { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" }
        ]
      }
    ];
  },
  async redirects() {
    return [
      {
        source: "/download-app",
        destination: "https://github.com/Abomoh2027/HOLOOL-TECHNOLOGY/releases/download/android-debug-direct-v1.0.0/app-debug.apk",
        permanent: false
      }
    ];
  }
};

export default nextConfig;
