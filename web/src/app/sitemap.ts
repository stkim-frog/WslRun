import type { MetadataRoute } from "next";

const SITE_URL = "https://thinkthenrun.com";

export default function sitemap(): MetadataRoute.Sitemap {
  const now = new Date();
  const routes: { path: string; priority: number; freq: MetadataRoute.Sitemap[number]["changeFrequency"] }[] = [
    { path: "/", priority: 1, freq: "weekly" },
    { path: "/ai", priority: 0.9, freq: "weekly" },
    { path: "/create", priority: 0.8, freq: "monthly" },
    { path: "/oneline", priority: 0.8, freq: "monthly" },
    { path: "/card", priority: 0.8, freq: "monthly" },
    { path: "/jazz", priority: 0.6, freq: "monthly" },
    { path: "/ai-pool", priority: 0.5, freq: "weekly" },
    { path: "/download", priority: 0.7, freq: "monthly" },
    { path: "/privacy", priority: 0.3, freq: "yearly" },
  ];
  return routes.map((r) => ({
    url: `${SITE_URL}${r.path}`,
    lastModified: now,
    changeFrequency: r.freq,
    priority: r.priority,
  }));
}
