import { Suspense } from "react";
import { createInvitation } from "../actions";
import { RespKeyField } from "./resp-key-field";
import { PrivacyImageField } from "./privacy-image-field";

export const metadata = { title: "초대장 만들기" };

const input =
  "w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-base dark:border-neutral-700 dark:bg-neutral-900";
const label = "block text-sm font-medium mb-1";

export default function CreatePage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string; ai?: string }>;
}) {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-2 pt-6 pb-10">
      <Suspense fallback={null}>
        <ErrorNotice searchParams={searchParams} />
      </Suspense>

      <form action={createInvitation} className="flex flex-col gap-3">
        {/* /ai 페이지에서 선택해 온 AI 이미지 — hidden 필드 + 안내 배너 */}
        <Suspense fallback={null}>
          <AiImageNotice searchParams={searchParams} />
        </Suspense>
        <RespKeyField />
        {/* 브랜드 — 회색 pill 탭 형태 */}
        <div className="mx-auto w-fit rounded-full bg-neutral-200 px-4 py-1.5 text-sm font-extrabold text-neutral-900 dark:bg-neutral-700 dark:text-neutral-100">
          안심 모바일 초대장
        </div>
        <div>
          <label className={label} htmlFor="title">모임 이름 *</label>
          <input id="title" name="title" required className={input} placeholder="토요일 저녁 BBQ" />
        </div>

        <div>
          <label className={label} htmlFor="event_at">일시 *</label>
          <input id="event_at" name="event_at" type="datetime-local" required className={input} />
        </div>

        <div>
          <label className={label} htmlFor="capacity">정원 *</label>
          <input id="capacity" name="capacity" type="number" min={1} required className={input} placeholder="20" />
        </div>

        <div>
          <label className={label} htmlFor="place_name">장소</label>
          <input id="place_name" name="place_name" className={input} placeholder="강남역 근처 OO" />
        </div>

        <div>
          <label className={label} htmlFor="place_url">홈페이지 링크</label>
          <input id="place_url" name="place_url" type="url" className={input} placeholder="https://example.com" />
        </div>

        <div>
          <label className={label} htmlFor="place_address">주소</label>
          <input id="place_address" name="place_address" className={input} placeholder="서울 강남구 ..." />
          <p className="mt-1 text-xs text-neutral-500">
            입력한 주소는 카카오지도와 자동링크 됩니다
          </p>
        </div>

        <div>
          <label className={label} htmlFor="image">장소 사진</label>
          <PrivacyImageField className="w-full text-sm" />
        </div>

        <div>
          <textarea
            id="description"
            name="description"
            aria-label="안내 메시지"
            rows={6}
            className={input}
            defaultValue={"소중한 사람들과 따뜻한 시간 나누고 싶어 작은 자리를 준비했습니다.\n맛있는 음식과 즐거운 이야기가 가득한 밤, 가벼운 마음으로 오셔서 함께 즐겨주세요!"}
          />
        </div>

        {/* 제출 버튼 — 일반 흐름 배치 + 안내 입력창과 충분한 간격 (REQ-042 후속) */}
        <div className="mt-8">
          <button
            type="submit"
            className="w-full rounded-md bg-yellow-400 py-3 text-base font-bold text-neutral-900 active:bg-yellow-500"
          >
            초대장 만들기
          </button>
        </div>
      </form>
    </main>
  );
}

// /ai 페이지에서 '초대장에 사용'으로 넘어온 AI 이미지 URL — form 안쪽에
// hidden input + 안내 배너를 렌더 (searchParams는 Suspense 경계 안에서만 await)
async function AiImageNotice({
  searchParams,
}: {
  searchParams: Promise<{ ai?: string }>;
}) {
  const { ai } = await searchParams;
  if (!ai || !ai.startsWith("https://")) return null;
  return (
    <>
      <input type="hidden" name="ai_image_url" value={ai} />
      <p className="rounded-md bg-yellow-50 px-3 py-2 text-xs text-neutral-700 dark:bg-yellow-950 dark:text-neutral-300">
        ✨ AI 이미지 스튜디오에서 선택한 이미지가 적용됩니다. 사진을 업로드하면
        업로드한 사진이 우선합니다.
      </p>
    </>
  );
}

async function ErrorNotice({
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
