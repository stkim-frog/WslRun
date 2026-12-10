import type { Metadata } from "next";
import { CardWizard } from "./card-wizard";

export const instant = false;

export const metadata: Metadata = {
  title: "카드 만들기 — Gather",
  description: "감사·축하·작별 인사 카드를 AI로 만들어 카카오톡으로 보내보세요.",
};

export default function CardPage() {
  return <CardWizard />;
}
