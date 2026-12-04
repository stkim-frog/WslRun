"use client";

import { useEffect, useState } from "react";

// 이벤트 시작까지 남은 시간을 1초 단위로 갱신하는 카운트다운 (오픈런)
// 앱 detail_screen.dart EventCountdown과 동일한 디지털 시계 스타일
export function EventCountdown({ eventAt }: { eventAt: string }) {
  const [now, setNow] = useState<number | null>(null);

  useEffect(() => {
    const id = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(id);
  }, []);

  // SSR/하이드레이션 시각 불일치 방지 — 마운트 후에만 렌더
  if (now === null) return <div className="py-3" />;

  const event = new Date(eventAt).getTime();
  const diff = event - now;

  const pad = (n: number) => String(n).padStart(2, "0");

  let digits: string;
  let label: string;
  let pulse = false;
  if (diff <= 0) {
    digits = "00:00:00";
    label = "시작 시간이 지났습니다";
  } else {
    const days = Math.floor(diff / 86400000);
    const h = Math.floor(diff / 3600000) % 24;
    const m = Math.floor(diff / 60000) % 60;
    const s = Math.floor(diff / 1000) % 60;
    const hhmmss = `${pad(h)}:${pad(m)}:${pad(s)}`;
    digits = days > 0 ? `D-${days}  ${hhmmss}` : hhmmss;
    label = days > 0 ? "시작까지" : "";
    pulse = diff < 3600000;
  }

  // 1시간 이내는 초 단위 홀짝으로 점멸 (앱 AnimatedOpacity와 동일 효과)
  const dimmed = pulse && Math.floor(now / 1000) % 2 === 1;

  return (
    <div className="my-1 w-full rounded-[10px] bg-[#E8E8EC] px-3.5 py-2.5 text-center">
      {label && (
        <p
          className="text-[10px] font-bold tracking-[0.15em]"
          style={{ color: "rgba(138,138,142,0.8)" }}
        >
          {label}
        </p>
      )}
      <p
        className="mt-0.5 text-[26px] font-black leading-tight tracking-[0.08em] tabular-nums transition-opacity duration-500"
        style={{ color: "#8A8A8E", opacity: dimmed ? 0.45 : 1 }}
      >
        {digits}
      </p>
    </div>
  );
}
