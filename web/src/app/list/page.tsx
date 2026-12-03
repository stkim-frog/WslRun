import { ListClient } from "./list-client";

// 폐쇄형 목록 — 서버에서 전체 초대장을 읽지 않고, 이 기기 로컬 레지스트리의
// "내가 만든/받은" 초대장만 클라이언트가 조회한다 (REQ-035).
export const instant = false;

export const metadata = { title: "내 초대장" };

export default function ListPage() {
  return (
    <main className="mx-auto w-full max-w-md flex-1 px-2 pt-4 pb-10">
      <h1 className="text-2xl font-bold mb-1">내 초대장</h1>
      <p className="text-sm text-neutral-500 mb-4">
        이 기기에서 만든 초대장과 받은 초대장이 표시됩니다.
      </p>
      <ListClient />
    </main>
  );
}
