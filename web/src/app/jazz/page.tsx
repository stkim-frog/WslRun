import { connection } from "next/server";
import type { Metadata } from "next";
import { JAZZ_TRACKS_URL, type JazzTrack } from "@/lib/jazz";
import { JazzClient } from "./jazz-client";

export const instant = false;

export const metadata: Metadata = {
  title: "재즈 연주 — Gather",
  description: "재즈 연주곡 100곡을 듣는 공간. 초대장과 무관한 감상 전용 페이지입니다.",
};

export default async function JazzPage() {
  await connection();
  let tracks: JazzTrack[] = [];
  let error = false;
  try {
    const res = await fetch(JAZZ_TRACKS_URL, { cache: "no-store" });
    if (res.ok) {
      const data = (await res.json()) as JazzTrack[];
      if (Array.isArray(data)) tracks = data;
    } else {
      error = true;
    }
  } catch {
    error = true;
  }
  return <JazzClient tracks={tracks} loadError={error} />;
}
