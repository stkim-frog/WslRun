import { AiStudio } from "./ai-studio";

export const metadata = { title: "AI 이미지 만들기" };

export default function AiPage() {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-4 pt-6 pb-10">
      <h1 className="mb-4 text-lg font-extrabold text-neutral-900 dark:text-neutral-100">
        ✨ AI 장소 이미지
      </h1>
      <AiStudio />
    </main>
  );
}
