"use client";

// 사진/일러스트 없이 초대장을 만들 때 확인 팝업 —
// 카카오톡 공유 시 기본 이미지(og-default)가 함께 전송된다고 안내
export function NoImageDialog({
  open,
  onConfirm,
  onCancel,
}: {
  open: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  if (!open) return null;
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4"
      onClick={onCancel}
    >
      <div
        className="w-full max-w-xs rounded-xl bg-white p-4 shadow-xl dark:bg-neutral-900"
        onClick={(e) => e.stopPropagation()}
      >
        <p className="mb-1 text-sm font-bold text-neutral-900 dark:text-neutral-100">
          사진/일러스트 없음
        </p>
        <p className="mb-3 text-xs leading-relaxed text-neutral-500">
          사진 또는 일러스트 없이 만들면 카카오톡으로 공유할 때 기본
          이미지가 함께 전송됩니다.
        </p>
        <div className="flex flex-col gap-2">
          <button
            type="button"
            onClick={onConfirm}
            className="rounded-md bg-[#FEE500] py-2 text-sm font-bold text-[#3C1E1E]"
          >
            사진 또는 일러스트 없이 카카오톡 전송
          </button>
          <button
            type="button"
            onClick={onCancel}
            className="py-1 text-xs text-neutral-400"
          >
            취소
          </button>
        </div>
      </div>
    </div>
  );
}
