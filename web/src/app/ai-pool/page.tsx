import type { Metadata } from "next";
import { AiPool } from "./ai-pool";

export const metadata: Metadata = {
  title: "AI 이미지 풀",
  description: "카테고리·화풍·이미지 스타일별 AI 생성 이미지 모아보기",
};

export default function AiPoolPage() {
  return <AiPool />;
}
