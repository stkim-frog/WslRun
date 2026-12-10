"use client";

import { useEffect, useState } from "react";

/** 현재 월(1~12) — 마운트 후 설정. 초기값 0은 부스트 없는 기본 순서.
 *  Cache Components prerender에서 new Date() 직접 호출이 금지되어 훅으로 분리.
 *  orderedCategories(month) / exampleRank(example, month) 에 주입해 사용. */
export function useCurrentMonth(): number {
  const [month, setMonth] = useState(0);
  useEffect(() => {
    // prerender 안정성을 위해 마운트 후에만 실제 월을 읽는다 (Next.js 권장 패턴)
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setMonth(new Date().getMonth() + 1);
  }, []);
  return month;
}
