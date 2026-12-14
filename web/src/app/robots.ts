import type { MetadataRoute } from "next";

const SITE_URL = "https://thinkthenrun.com";

export default function robots(): MetadataRoute.Robots {
  return {
    rules: {
      userAgent: "*",
      allow: "/",
      // 개인 초대장/카드 상세·로컬 레지스트리 목록은 색인 제외
      disallow: ["/c/", "/i/", "/list"],
    },
    sitemap: `${SITE_URL}/sitemap.xml`,
  };
}
