import { AiStudio } from "./ai-studio";

export const metadata = { title: "감성초대장" };

export default function AiPage() {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-4 pt-6 pb-10">
      <AiStudio />
    </main>
  );
}
