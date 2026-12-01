"use client";

import { useEffect, useState } from "react";

// 이벤트 시작까지 남은 시간을 1초 단위로 갱신하는 카운트다운 (오픈런)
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

  let digits: string;
  let label: string;
  if (diff <= 0) {
    digits = "00:00:00";
    label = "시작 시간이 지났습니다";
  } else {
    const days = Math.floor(diff / 86400000);
    const h = Math.floor(diff / 3600000) % 24;
    const m = Math.floor(diff / 60000) % 60;
    const s = Math.floor(diff / 1000) % 60;
    const pad = (n: number) => String(n).padStart(2, "0");
    const hhmmss = `${pad(h)}:${pad(m)}:${pad(s)}`;
    digits = days > 0 ? `D-${days}  ${hhmmss}` : hhmmss;
    label = "시작까지";
  }

  return (
    <div className="py-1.5 text-center">
      <p className="text-[11px] text-neutral-500">{label}</p>
      <p className="text-[22px] font-bold leading-tight tabular-nums text-neutral-900 dark:text-neutral-100">
        {digits}
      </p>
    </div>
  );
}
