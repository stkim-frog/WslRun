"use client";

import { useRouter } from "next/navigation";

// REQ-035 ⑧ — 토스/카카오뱅크 스타일 카드형 보안 안내 페이지
// 1카드 = 1핵심 가치, 상세 문구는 아코디언에 점진 공개
const CARDS = [
  {
    chip: "PRIVACY",
    chipStyle: "bg-blue-50 text-blue-600 dark:bg-blue-950 dark:text-blue-300",
    title: "전화번호·이메일·주소를 수집하지 않아요",
    body: "회원가입 없이 닉네임만으로 이용합니다. 입력한 정보는 초대장 표시와 참석 집계 외에는 사용되지 않습니다.",
  },
  {
    chip: "SECURITY",
    chipStyle: "bg-emerald-50 text-emerald-600 dark:bg-emerald-950 dark:text-emerald-300",
    title: "서버 관리자도 원본 사진을 볼 수 없어요",
    body: "사진은 업로드 즉시 기기에서 암호화됩니다. 링크와 함께 전달된 키를 가진 지인만 복호화해서 볼 수 있습니다.",
  },
  {
    chip: "COPYRIGHT",
    chipStyle: "bg-violet-50 text-violet-600 dark:bg-violet-950 dark:text-violet-300",
    title: "저작권은 작성자에게, 도용은 워터마크로 차단",
    body: "사진·글의 저작권과 초상권은 작성자에게 있습니다. 모든 사진에는 모임 이름 워터마크가 자동 삽입됩니다.",
  },
  {
    chip: "CONTROL",
    chipStyle: "bg-orange-50 text-orange-600 dark:bg-orange-950 dark:text-orange-300",
    title: "원할 때 언제든 서버에서 영구 삭제돼요",
    body: "내가 만든/받은 초대장만 내 기기에 보관됩니다. 삭제하면 서버의 초대장과 응답이 즉시 파기됩니다.",
  },
];

const DETAILS = [
  {
    q: "카카오톡 미리보기(썸네일) 이미지 처리 안내",
    a: "비공개 사진이 있는 초대장은 카카오톡에 일러스트 이미지만 표시됩니다. '미리보기 포함'을 선택한 경우에만 픽셀화+워터마크 이미지가 전송되며, 원본 사진은 어떤 경우에도 전송되지 않습니다. 단, 카카오톡 서버는 전송된 이미지를 일정 기간 캐싱할 수 있어 즉시 삭제가 보장되지 않습니다.",
  },
  {
    q: "앱 삭제 및 기기 변경 시 관리 권한 안내",
    a: "초대장 관리 권한(암호화 키, 관리자 토큰)은 기기 로컬에만 보관됩니다. 앱을 삭제하거나 기기를 변경하면 해당 기기의 관리 권한이 소멸할 수 있습니다. 소중한 초대장은 Phase 2의 키 백업/복구 기능을 이용해주세요.",
  },
  {
    q: "타인 초상권 및 저작권 침해 금지 의무",
    a: "초대장에 포함된 사진·글은 작성자 본인의 저작물이어야 합니다. 타인의 얼굴·저작물이 포함된 콘텐츠를 올리는 것은 관련 법령 위반이며, 피해 발생 시 작성자 책임입니다.",
  },
];

export default function PrivacyPage() {
  const router = useRouter();
  return (
    <main className="mx-auto flex min-h-dvh w-full max-w-md flex-1 flex-col bg-white dark:bg-neutral-900">
      {/* 상단 고정 헤더 */}
      <header className="sticky top-0 z-10 flex h-14 items-center border-b border-neutral-200 bg-white px-4 dark:border-neutral-700 dark:bg-neutral-900">
        <button
          onClick={() => router.back()}
          aria-label="뒤로가기"
          className="mr-3 text-xl text-neutral-700 dark:text-neutral-200"
        >
          ←
        </button>
        <h1 className="text-base font-semibold text-neutral-900 dark:text-neutral-100">
          개인정보 및 저작권 안내
        </h1>
      </header>

      {/* 히어로 */}
      <section className="bg-gradient-to-b from-blue-50 to-white px-5 pb-8 pt-10 dark:from-blue-950/40 dark:to-neutral-900">
        <div className="mb-4 text-5xl">🔒</div>
        <h2 className="text-[22px] font-bold leading-[1.35] text-neutral-900 dark:text-neutral-100">
          소중한 사진과 개인정보,
          <br />
          오직 초대받은 분만 볼 수 있어요
        </h2>
        <p className="mt-3 text-sm leading-relaxed text-neutral-500 dark:text-neutral-400">
          안심 모바일 초대장은 불필요한 개인정보를 묻지 않으며,
          <br />
          최고 수준의 암호화 기술로 프라이버시를 지킵니다.
        </p>
      </section>

      {/* 핵심 정책 카드 4종 */}
      <section className="flex flex-col gap-4 px-5">
        {CARDS.map((c) => (
          <div
            key={c.chip}
            className="rounded-2xl bg-neutral-50 p-5 dark:bg-neutral-800"
          >
            <span
              className={`inline-block rounded-full px-2.5 py-1 text-[11px] font-bold tracking-wider ${c.chipStyle}`}
            >
              {c.chip}
            </span>
            <h3 className="mt-3 text-[16px] font-bold leading-snug text-neutral-900 dark:text-neutral-100">
              {c.title}
            </h3>
            <p className="mt-2 text-sm leading-relaxed text-neutral-600 dark:text-neutral-300">
              {c.body}
            </p>
          </div>
        ))}
      </section>

      {/* 상세 안내 아코디언 */}
      <section className="mt-6 px-5">
        <h3 className="mb-3 text-sm font-bold text-neutral-500 dark:text-neutral-400">
          자세히 알아보기
        </h3>
        <div className="divide-y divide-neutral-200 rounded-2xl border border-neutral-200 dark:divide-neutral-700 dark:border-neutral-700">
          {DETAILS.map((d) => (
            <details key={d.q} className="group px-4 py-3">
              <summary className="flex cursor-pointer list-none items-center justify-between text-sm font-medium text-neutral-800 dark:text-neutral-200 [&::-webkit-details-marker]:hidden">
                {d.q}
                <span className="text-neutral-400 transition-transform group-open:rotate-90">
                  ›
                </span>
              </summary>
              <p className="mt-2 text-[13px] leading-relaxed text-neutral-500 dark:text-neutral-400">
                {d.a}
              </p>
            </details>
          ))}
        </div>
      </section>

      <div className="flex-1" />

      {/* 하단 고정 CTA */}
      <div className="sticky bottom-0 bg-gradient-to-t from-white via-white/95 to-transparent px-5 pb-6 pt-8 dark:from-neutral-900 dark:via-neutral-900/95">
        <button
          onClick={() => router.back()}
          className="h-[52px] w-full rounded-xl bg-blue-600 text-base font-bold text-white active:bg-blue-700"
        >
          확인했습니다
        </button>
      </div>
    </main>
  );
}
