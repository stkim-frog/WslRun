import { Suspense } from "react";
import { CreateWizard } from "./create-wizard";

export const metadata = { title: "초대장 만들기" };

export default function CreatePage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string; ai?: string }>;
}) {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-2 pt-6 pb-10">
      <h1 className="mb-4 w-fit rounded-lg bg-yellow-400 px-3 py-1.5 text-lg font-extrabold text-neutral-900">
        📝 안심 모바일 초대장 만들기
      </h1>
      <Suspense fallback={null}>
        <Notices searchParams={searchParams} />
      </Suspense>
      <Suspense fallback={null}>
        <Wizard searchParams={searchParams} />
      </Suspense>
    </main>
  );
}

// /ai 페이지에서 '초대장에 사용'으로 넘어온 AI 이미지 URL을 위저드에 전달
async function Wizard({
  searchParams,
}: {
  searchParams: Promise<{ ai?: string }>;
}) {
  const { ai } = await searchParams;
  return <CreateWizard ai={ai && ai.startsWith("https://") ? ai : null} />;
}

async function Notices({
  searchParams,
}: {
  searchParams: Promise<{ error?: string }>;
}) {
  const { error } = await searchParams;
  if (!error) return null;
  return (
    <p className="mb-3 rounded-md bg-red-50 px-3 py-2 text-sm text-red-600 dark:bg-red-950 dark:text-red-300">
      {errorMessage(error)}
    </p>
  );
}

function errorMessage(code: string): string {
  switch (code) {
    case "invalid": return "필수 항목을 확인해주세요.";
    case "image_type": return "지원하지 않는 이미지 형식입니다.";
    case "image_size": return "이미지 파일은 15MB 이하여야 합니다.";
    case "upload": return "이미지 업로드에 실패했습니다.";
    case "create": return "초대장 생성에 실패했습니다.";
    default: return "오류가 발생했습니다.";
  }
}
