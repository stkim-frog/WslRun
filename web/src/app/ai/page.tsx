import { AiStudio } from "./ai-studio";

export const metadata = { title: "AI 초대장 만들기" };

export default function AiPage() {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-4 pt-6 pb-10">
      <h1 className="mb-4 w-fit rounded-lg bg-yellow-400 px-3 py-1.5 text-lg font-extrabold text-neutral-900">
        ✨ AI 초대장 만들기
      </h1>
      <AiStudio />
    </main>
  );
}
