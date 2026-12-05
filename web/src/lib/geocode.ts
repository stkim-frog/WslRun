// 장소명/주소 → 좌표 지오코딩.
// 1순위: Kakao Local API (KAKAO_REST_API_KEY 설정 시 — 한국 주소 정확도 최고)
// 2순위: Nominatim (OpenStreetMap) — 키 불필요 폴백
export interface GeoResult {
  lat: number;
  lng: number;
}

async function kakaoGeocode(query: string): Promise<GeoResult | null> {
  const key = process.env.KAKAO_REST_API_KEY;
  if (!key) return null;
  try {
    const url = `https://dapi.kakao.com/v2/local/search/address.json?query=${encodeURIComponent(query)}`;
    const res = await fetch(url, {
      headers: { Authorization: `KakaoAK ${key}` },
      cache: "no-store",
    });
    if (!res.ok) return null;
    const json = await res.json();
    const doc = json?.documents?.[0];
    if (!doc) {
      // 주소 검색 실패 시 키워드(장소명) 검색으로 재시도
      const kw = await fetch(
        `https://dapi.kakao.com/v2/local/search/keyword.json?query=${encodeURIComponent(query)}`,
        { headers: { Authorization: `KakaoAK ${key}` }, cache: "no-store" },
      );
      if (!kw.ok) return null;
      const kwJson = await kw.json();
      const place = kwJson?.documents?.[0];
      if (!place) return null;
      return { lat: parseFloat(place.y), lng: parseFloat(place.x) };
    }
    return { lat: parseFloat(doc.y), lng: parseFloat(doc.x) };
  } catch {
    return null;
  }
}

async function nominatimGeocode(query: string): Promise<GeoResult | null> {
  try {
    const url = `https://nominatim.openstreetmap.org/search?format=json&limit=1&countrycodes=kr&q=${encodeURIComponent(query)}`;
    const res = await fetch(url, {
      headers: { "User-Agent": "WslRun/1.0 (https://thinkthenrun.com)" },
      cache: "no-store",
    });
    if (!res.ok) return null;
    const json = await res.json();
    const doc = json?.[0];
    if (!doc) return null;
    return { lat: parseFloat(doc.lat), lng: parseFloat(doc.lon) };
  } catch {
    return null;
  }
}

// 주소 우선, 실패 시 장소명으로 재시도. 둘 다 실패하면 null.
export async function geocodePlace(
  placeAddress: string | null,
  placeName: string | null,
): Promise<GeoResult | null> {
  for (const q of [placeAddress, placeName]) {
    const query = (q ?? "").trim();
    if (!query) continue;
    const kakao = await kakaoGeocode(query);
    if (kakao) return kakao;
    const osm = await nominatimGeocode(query);
    if (osm) return osm;
  }
  return null;
}
