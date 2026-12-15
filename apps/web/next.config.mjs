/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  // Allow the Playwright smoke test (127.0.0.1) to load dev resources.
  allowedDevOrigins: ["127.0.0.1", "localhost"],
};

export default nextConfig;
