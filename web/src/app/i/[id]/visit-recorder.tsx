"use client";

import { useEffect } from "react";
import { recordVisit } from "@/lib/registry";

// 초대장 열람 시 기기 로컬 레지스트리에 자동 저장 (폐쇄형 목록 — REQ-035 ②)
// 관리자(?t= 유효)로 열면 'made', 일반 열람은 'received'로 기록.
export function VisitRecorder({
  refId,
  title,
  isAdmin,
}: {
  refId: string;
  title: string;
  isAdmin: boolean;
}) {
  useEffect(() => {
    recordVisit(refId, title, isAdmin ? "made" : "received");
  }, [refId, title, isAdmin]);
  return null;
}
