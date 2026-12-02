import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  /* config options here */
  cacheComponents: true,
  partialPrefetching: true,
  async rewrites() {
    // 카카오 스크랩 호환 공유 링크 — /i/<slug>/r/<ref> → /i/<slug>?ref=<ref>
    // (쿼리스트링/프래그먼트는 카카오 OG 스크랩 실패 원인)
    return [{ source: "/i/:id/r/:ref", destination: "/i/:id?ref=:ref" }];
  },
  experimental: {
    serverActions: {
      // Vercel serverless 요청 본문 최대치와 동일하게 — 클라이언트 리사이즈가 1차 방어
      bodySizeLimit: "4.5mb",
    },
  },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
