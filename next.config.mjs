import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

/** @type {import('next').NextConfig} */
const nextConfig = {
  // Enable compression
  compress: true,

  // Security headers (also set in middleware, but belt-and-suspenders for static routes)
  async headers() {
    return [
      {
        // Static assets - cache for 1 year
        source: '/(.*)\\.(jpg|jpeg|png|gif|webp|avif|svg|ico|css|js|woff|woff2|ttf|eot)$',
        headers: [
          {
            key: 'Cache-Control',
            value: 'public, max-age=31536000, immutable',
          },
        ],
      },
      {
        // API routes - no caching
        source: '/api/(.*)',
        headers: [
          { key: 'Cache-Control', value: 'no-cache, no-store, must-revalidate' },
          { key: 'Pragma', value: 'no-cache' },
          { key: 'Expires', value: '0' },
        ],
      },
    ];
  },

  // Tautan di UI yang halamannya ada di alamat lain
  async redirects() {
    return [
      { source: '/login', destination: '/auth/login', permanent: false },
      { source: '/register', destination: '/auth/register', permanent: false },
      { source: '/auth/forgot-password', destination: '/recovery', permanent: false },
      { source: '/courses', destination: '/dashboard/courses', permanent: false },
      { source: '/lms', destination: '/dashboard/courses', permanent: false },
      { source: '/research', destination: '/research/findings', permanent: false },
      { source: '/demos', destination: '/dashboard/home', permanent: false },
      { source: '/demo', destination: '/dashboard/home', permanent: false },
      { source: '/achievements', destination: '/dashboard/achievements', permanent: false },
      { source: '/idp', destination: '/idp/create', permanent: false },
      { source: '/assessment/start', destination: '/assessment', permanent: false },
      { source: '/assessment/preview', destination: '/assessment', permanent: false },
      { source: '/faculty/dashboard', destination: '/faculty', permanent: false },
      { source: '/admin', destination: '/admin/dashboard', permanent: false },
      { source: '/supervisor', destination: '/supervisor/dashboard', permanent: false },
      { source: '/dashboard/profile', destination: '/profile', permanent: false },
      { source: '/dashboard/settings', destination: '/settings', permanent: false },
      { source: '/dashboard/notifications', destination: '/notifications', permanent: false },
      { source: '/dashboard/dimensions', destination: '/dashboard/holistic', permanent: false },
      { source: '/dashboard/self-management', destination: '/dashboard/dimensions/self-management', permanent: false },
      { source: '/dashboard/physical', destination: '/dashboard/dimensions/physical', permanent: false },
      { source: '/dashboard/environmental', destination: '/dashboard/dimensions/environmental', permanent: false },
      { source: '/assessment/:dimensi/info', destination: '/assessment/:dimensi', permanent: false },
      { source: '/dashboard/analytics', destination: '/dashboard/assessment-results', permanent: false },
      { source: '/dashboard/mentoring', destination: '/mentorship', permanent: false },
      { source: '/admin/reports', destination: '/admin/analytics', permanent: false },
      { source: '/admin/content', destination: '/admin/lms', permanent: false },
      { source: '/admin/settings', destination: '/admin/configuration', permanent: false },
      { source: '/admin/security', destination: '/admin/configuration', permanent: false },
      { source: '/admin/logs', destination: '/admin/orchestrator', permanent: false },
    ];
  },

  // Image optimization
  images: {
    remotePatterns: [
      { protocol: 'https', hostname: 'lh3.googleusercontent.com' },
      { protocol: 'https', hostname: 'integrate.api.nvidia.com' },
      { protocol: 'https', hostname: '*.supabase.co' },
      { protocol: 'https', hostname: 'books.google.com' },
      { protocol: 'https', hostname: 'covers.openlibrary.org' },
    ],
    formats: ['image/webp', 'image/avif'],
    minimumCacheTTL: 60,
    dangerouslyAllowSVG: false,
  },

  // Webpack configuration for path aliases and bundle analyzer
  webpack: (config, { isServer, dev }) => {
    // Cache build produksi bisa mencapai 1 GB dan melebihi batas unggah Vercel
    if (!dev) config.cache = false;

    // Fix path aliases for Next.js 15.5+ using absolute paths
    config.resolve.alias = {
      ...config.resolve.alias,
      '@': path.resolve(__dirname, './src'),
    };
    
    // Bundle analyzer (conditionally enabled)
    if (process.env.ANALYZE === 'true' && !isServer) {
      const { BundleAnalyzerPlugin } = require('webpack-bundle-analyzer');
      config.plugins.push(
        new BundleAnalyzerPlugin({
          analyzerMode: 'static',
          reportFilename: './analyze/client.html',
          openAnalyzer: false,
        })
      );
    }
    
    return config;
  },

  // Experimental features for performance
  experimental: {
    optimizeCss: true,
    scrollRestoration: true,
    // Tree-shake large icon/component libraries
    optimizePackageImports: [
      'lucide-react',
      '@radix-ui/react-avatar',
      '@radix-ui/react-dialog',
      '@radix-ui/react-label',
      '@radix-ui/react-progress',
      '@radix-ui/react-radio-group',
      '@radix-ui/react-scroll-area',
      '@radix-ui/react-select',
      '@radix-ui/react-separator',
      '@radix-ui/react-slider',
      '@radix-ui/react-slot',
      '@radix-ui/react-switch',
      '@radix-ui/react-tabs',
      '@radix-ui/react-toast',
      '@radix-ui/react-tooltip',
      'framer-motion',
      'recharts',
    ],
  },

  // Enable React strict mode
  reactStrictMode: true,

  // Fix workspace root inference
  outputFileTracingRoot: process.cwd(),

  // Output mode
  output: 'standalone',

  // TypeScript configuration - Temporarily ignore errors to prevent OOM
  // TODO: Re-enable after build optimization or upgrading Vercel plan
  typescript: {
    ignoreBuildErrors: true,
  },

  // ESLint configuration - Skip during build to prevent OOM
  // Run linting separately in CI/CD
  eslint: {
    ignoreDuringBuilds: true,
  },

  // Logging
  logging: {
    fetches: {
      fullUrl: process.env.NODE_ENV === 'development',
    },
  },
};

export default nextConfig;
