"use client";

import { useRouter } from "next/navigation";

// [안심모바일초대장] 개인정보 보호 및 저작권 안내 — 사용자 제공 문구 (2026-12)
const INTRO =
  "안녕하세요, [안심모바일초대장]입니다. 소중한 날을 기념하는 초대장을 안심하고 제작하고 공유하실 수 있도록, 본 서비스가 사용자의 개인정보와 사진 데이터를 어떻게 안전하게 보호하고 처리하는지 안내해 드립니다.";

const SECTIONS: { title: string; lines: string[] }[] = [
  {
    title: "1. 개인정보 수집 및 이용 안내",
    lines: [
      "본 앱은 불필요한 개인정보를 요구하지 않는 개인정보 최소화 원칙을 준수합니다.",
      "• 수집하지 않는 정보: 전화번호, 이메일 주소, 집 주소 등 민감한 연락처 정보는 일절 수집하거나 저장하지 않습니다.",
      "• 선택적 수집 항목: 초대장 본문 표시를 위해 사용자가 직접 입력한 이름(또는 닉네임) 및 행사 관련 텍스트만 처리됩니다.",
      "• 이용 목적: 오직 사용자가 생성한 모바일 초대장을 화면에 구성하고 수신자에게 전달하는 용도로만 사용되며, 마케팅이나 제3자 제공 목적으로 활용되지 않습니다.",
    ],
  },
  {
    title: "2. 사진 보안 및 종단간 암호화(E2EE) 정책",
    lines: [
      "사용자가 초대장에 등록하는 모든 사진은 최고 수준의 보안 기술로 보호됩니다.",
      "• 종단간 암호화(End-to-End Encryption) 적용: 사용자가 업로드한 사진은 기기에서 암호화되어 서버에 전송 및 저장됩니다.",
      "• 열람 권한 제한: 암호화된 사진은 초대장 링크(복호화 키)를 전달받은 수신자만 열람할 수 있으며, 서비스 운영자 및 서버 관리자조차 원본 사진의 내용을 열람하거나 복호화할 수 없습니다.",
      "• 데이터 삭제 권한: 사용자는 언제든지 앱 내에서 본인이 생성한 초대장과 암호화된 사진 데이터를 영구 삭제할 수 있습니다.",
    ],
  },
  {
    title: "3. 앱 삭제 및 기기 변경 시 권한관리 안내",
    lines: [
      "• 암호화 키는 기기 로컬에만 보관됩니다.",
      "• 앱을 삭제하거나 기기를 변경하면 권한이 소멸될 수 있으니 소중한 초대장은 키 백업 또는 복구기능을 이용해주세요.",
    ],
  },
  {
    title: "4. 사진 저작권 및 무단 도용 방지(워터마크) 안내",
    lines: [
      "사용자가 업로드한 모든 콘텐츠의 권리는 전적으로 사용자 본인에게 있습니다.",
      "• 저작권 귀속: 앱에 등록된 모든 사진과 문구의 저작권 및 초상권은 해당 콘텐츠를 등록한 사용자(원저작자)에게 귀속됩니다. 본 서비스는 초대장 제작 및 공유를 위한 기술적 처리 권한 외에 어떠한 저작권도 소유하지 않습니다.",
      "• 워터마크(Watermark) 자동 적용: 사진의 무단 캡처, 불법 복제 및 외부 유출을 예방하기 위해 앱 내 뷰어 및 카카오톡 공유 시 표시되는 이미지에는 고유 워터마크가 자동으로 삽입됩니다.",
      "• 타인의 권리 존중 의무: 사용자는 본인이 저작권을 보유했거나 적법한 사용 허락을 받은 사진만 등록해야 합니다. 타인의 초상권이나 저작권을 침해하는 사진을 무단으로 등록하여 발생하는 모든 법적 책임은 등록한 사용자 본인에게 있습니다.",
    ],
  },
  {
    title: "5. 카카오톡 연동 및 외부 공유 안내",
    lines: [
      "• 초대장을 카카오톡으로 공유할 경우, 메신저 미리보기(썸네일) 제공을 위해 워터마크가 적용된 이미지가 카카오 서버를 통해 일시적으로 캐싱될 수 있습니다.",
      "• 초대장 링크를 전달받은 제3자가 화면을 캡처하거나 재공유하는 행위는 기술적으로 완전히 차단하기 어려우므로, 신뢰할 수 있는 지인에게만 초대장 링크를 공유해 주시기 바랍니다.",
    ],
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
          [안심모바일초대장] 개인정보 보호 및 저작권 안내
        </h1>
      </header>

      <div className="flex-1 px-5 py-6">
        {/* 도입부 */}
        <div className="rounded-2xl bg-neutral-50 p-5 dark:bg-neutral-800">
          <p className="text-[13px] leading-[1.65] text-neutral-600 dark:text-neutral-300">
            {INTRO}
          </p>
        </div>

        {/* 섹션 1~5 */}
        {SECTIONS.map((s) => (
          <section key={s.title} className="mt-6">
            <h2 className="text-[15px] font-bold leading-snug text-neutral-900 dark:text-neutral-100">
              {s.title}
            </h2>
            <div className="mt-2 space-y-1.5">
              {s.lines.map((line, i) => (
                <p
                  key={i}
                  className="text-[13px] leading-[1.6] text-neutral-600 dark:text-neutral-300"
                >
                  {line}
                </p>
              ))}
            </div>
          </section>
        ))}

        {/* 시행일/문의처 */}
        <div className="mt-8 border-t border-neutral-200 pt-4 dark:border-neutral-700">
          <p className="text-xs leading-relaxed text-neutral-500 dark:text-neutral-400">
            시행일: 2026년 [12]월 [1]일
            <br />
            문의처:{" "}
            <a
              href="https://www.wslrun.duckdns.org"
              className="underline underline-offset-2"
            >
              https://www.wslrun.duckdns.org
            </a>
          </p>
        </div>
      </div>
    </main>
  );
}
