"use client";

import {
  forwardRef,
  useCallback,
  useEffect,
  useImperativeHandle,
  useRef,
  useState,
} from "react";
import {
  IMGKEY_PENDING,
  imgKeyStorageKey,
  processPlaceImage,
} from "@/lib/e2ee";

const MAX_DIM = 1600;
const MAX_OUTPUT_BYTES = 3 * 1024 * 1024; // Vercel 4.5MB 본문 제한 여유분
const MAX_SUBMIT_BYTES = 4 * 1024 * 1024; // 이 이상이면 제출 자체를 차단
const INPUT_BYTES = 15 * 1024 * 1024;
const TITLE_REPROCESS_DEBOUNCE_MS = 600;

// 선택한 이미지를 E2EE로 처리 — 워터마크(모임 이름) 합성 → AES-GCM 암호화 →
// 미리보기(공개 버킷) + 암호문(private 버킷) 업로드 → hidden 필드로 URL 전달.
// 모임 이름 변경 시 디바운스 후 재처리(이전 업로드 객체는 삭제).
// 처리 실패 시 기존 경로(리사이즈 File → 서버 워터마크 업로드)로 폴백.
// 압축 후에도 MAX_SUBMIT_BYTES 초과 시 팝업 경고 + 폼 제출 차단.
export interface ImageFieldHandle {
  // 외부 소스(Pixabay 등) File 주입 — public 경로 강제(E2EE 우회), 리사이즈+워터마크는 동일
  injectPublicFile: (file: File) => Promise<void>;
}

export const ImageField = forwardRef<ImageFieldHandle, {
  className?: string;
  id?: string;
  // 수정/관리자 화면처럼 초대장 ref를 아는 경우 — 키를 pending 대신 해당 ref에 바로 저장
  keyStorageRef?: string;
  // 폼에 title 필드가 없는 경우(관리자 사진 단독 변경) 워터마크용 모임 이름
  title?: string;
  // 이미지 경로 — private(기본): E2EE+픽셀화 미리보기 / public: 서버 워터마크 공개 업로드
  mode?: "private" | "public";
  // 선택된 파일명 변경 알림 (만들기 위저드 확인 단계용)
  onFileChange?: (name: string | null) => void;
  // 로컬 미리보기 object URL 변경 알림 (만들기 위저드 확인 단계 이미지 표시용)
  onPreviewUrlChange?: (url: string | null) => void;
}>(function ImageField({
  className,
  id = "image",
  keyStorageRef,
  title,
  mode = "private",
  onFileChange,
  onPreviewUrlChange,
}, ref) {
  const inputRef = useRef<HTMLInputElement>(null);
  const urlRef = useRef<HTMLInputElement>(null);
  const encRef = useRef<HTMLInputElement>(null);
  const blockedRef = useRef(false);
  const fileRef = useRef<File | null>(null);
  const uploadedPathsRef = useRef<{ preview: string | null; enc: string | null }>({
    preview: null,
    enc: null,
  });
  const titleTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const modeRef = useRef(mode);
  const [notice, setNotice] = useState<string | null>(null);
  // 선택된 파일명 표시 — private 모드는 처리 후 input.value를 비우므로 별도 state로 유지
  const [fileName, setFileName] = useState<string | null>(null);
  // 로컬 미리보기 — object URL (언마운트/재선택 시 revoke)
  const [previewUrl, setPreviewUrl] = useState<string | null>(null);
  const previewUrlRef = useRef<string | null>(null);

  function setPreview(url: string | null) {
    if (previewUrlRef.current) URL.revokeObjectURL(previewUrlRef.current);
    previewUrlRef.current = url;
    setPreviewUrl(url);
    onPreviewUrlChange?.(url);
  }

  useEffect(() => {
    return () => {
      if (previewUrlRef.current) URL.revokeObjectURL(previewUrlRef.current);
    };
  }, []);

  useEffect(() => {
    const form = inputRef.current?.form;
    if (!form) return;

    const onSubmit = (e: Event) => {
      if (blockedRef.current) {
        e.preventDefault();
        window.alert(
          "사진 처리 중입니다. 잠시 후 다시 시도해주세요.",
        );
      }
    };
    form.addEventListener("submit", onSubmit);
    return () => form.removeEventListener("submit", onSubmit);
  }, []);

  function setBlocked(blocked: boolean) {
    blockedRef.current = blocked;
    const btn = inputRef.current?.form?.querySelector<HTMLButtonElement>(
      'button[type="submit"]',
    );
    if (btn) btn.disabled = blocked;
  }

  const clearHidden = useCallback(() => {
    if (urlRef.current) urlRef.current.value = "";
    if (encRef.current) encRef.current.value = "";
  }, []);

  const getTitle = useCallback((): string => {
    if (title != null) return title;
    const el = inputRef.current?.form?.elements.namedItem("title");
    return el instanceof HTMLInputElement ? el.value : "";
  }, [title]);

  // 이전 E2EE 업로드 객체 정리 (재처리/재선택 시 고아 파일 방지)
  const removeUploaded = useCallback(async () => {
    const { preview, enc } = uploadedPathsRef.current;
    uploadedPathsRef.current = { preview: null, enc: null };
    const keys = [preview, enc].filter((k): k is string => !!k);
    if (keys.length === 0) return;
    await fetch("/api/image-upload", {
      method: "DELETE",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ keys }),
    }).catch(() => {});
  }, []);

  // AI 이미지 생성 등 외부에서 파일 선택을 초기화 요청 시 처리
  useEffect(() => {
    const input = inputRef.current;
    if (!input) return;
    const onClear = () => {
      fileRef.current = null;
      setFileName(null);
      setPreview(null);
      onFileChange?.(null);
      setBlocked(false);
      clearHidden();
      void removeUploaded();
      input.value = "";
    };
    input.addEventListener("wslrun:clear-image", onClear);
    return () => input.removeEventListener("wslrun:clear-image", onClear);
  }, [clearHidden, removeUploaded, onFileChange]);

  // E2EE 처리 + 업로드. 성공 시 true, 실패 시 false (호출부에서 폴백 처리)
  const runE2ee = useCallback(
    async (file: File): Promise<boolean> => {
      await removeUploaded();
      try {
        const processed = await processPlaceImage(file, getTitle());

        const previewRes = await fetch("/api/image-upload", {
          method: "POST",
          headers: {
            "Content-Type": "image/jpeg",
            "x-upload-kind": "preview",
          },
          body: processed.previewBlob,
        });
        const previewData = (await previewRes.json()) as {
          ok?: boolean;
          url?: string;
          path?: string;
        };
        if (!previewRes.ok || !previewData.ok || !previewData.url || !previewData.path) {
          throw new Error("preview upload failed");
        }

        const encRes = await fetch("/api/image-upload", {
          method: "POST",
          headers: {
            "Content-Type": "application/octet-stream",
            "x-upload-kind": "enc",
          },
          body: processed.encBytes,
        });
        const encData = (await encRes.json()) as {
          ok?: boolean;
          path?: string;
        };
        if (!encRes.ok || !encData.ok || !encData.path) {
          await fetch("/api/image-upload", {
            method: "DELETE",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ keys: [previewData.path] }),
          }).catch(() => {});
          throw new Error("enc upload failed");
        }

        uploadedPathsRef.current = { preview: previewData.path, enc: encData.path };
        if (urlRef.current) urlRef.current.value = previewData.url;
        if (encRef.current) encRef.current.value = encData.path;
        if (keyStorageRef) {
          window.localStorage.setItem(
            imgKeyStorageKey(keyStorageRef),
            processed.keyB64,
          );
        } else {
          window.localStorage.setItem(IMGKEY_PENDING, processed.keyB64);
        }
        return true;
      } catch {
        clearHidden();
        return false;
      }
    },
    [clearHidden, getTitle, keyStorageRef, removeUploaded],
  );

  // 모임 이름 변경 → 워터마크가 제목을 포함하므로 선택된 사진 재처리
  useEffect(() => {
    const form = inputRef.current?.form;
    const titleInput = form?.elements.namedItem("title");
    if (!(titleInput instanceof HTMLInputElement)) return;

    const onInput = () => {
      if (titleTimerRef.current) clearTimeout(titleTimerRef.current);
      titleTimerRef.current = setTimeout(() => {
        const file = fileRef.current;
        if (file) void runE2ee(file);
      }, TITLE_REPROCESS_DEBOUNCE_MS);
    };
    titleInput.addEventListener("input", onInput);
    return () => {
      titleInput.removeEventListener("input", onInput);
      if (titleTimerRef.current) clearTimeout(titleTimerRef.current);
    };
  }, [runE2ee]);

  // Public 경로 공통 처리 — 리사이즈 → 파일 input 주입 → 용량 안내
  // (processFile의 public 분기와 injectPublicFile이 공유)
  const applyPublicPath = useCallback(async (file: File) => {
    try {
      const resized = await resize(file);
      const dt = new DataTransfer();
      dt.items.add(resized);
      const input = inputRef.current;
      if (input) input.files = dt.files;
      const before = Math.round(file.size / 1024);
      const after = Math.round(resized.size / 1024);

      if (resized.size > MAX_SUBMIT_BYTES) {
        setBlocked(true);
        setNotice(`압축 후에도 ${after}KB — 너무 큽니다`);
        window.alert(
          "사진을 압축해도 용량이 너무 큽니다.\n더 작은 사진을 선택해주세요.",
        );
      } else {
        setBlocked(false);
        setNotice(
          resized.size < file.size
            ? `업로드 용량: ${before}KB → ${after}KB (자동 압축됨)`
            : `업로드 용량: ${after}KB`,
        );
      }
    } catch {
      // 리사이즈 실패 — 원본이 작으면 서버에서 처리, 크면 차단
      if (file.size > MAX_SUBMIT_BYTES) {
        setBlocked(true);
        setNotice("이미지 자동 압축에 실패했고 원본이 너무 큽니다");
        window.alert(
          "사진 자동 압축에 실패했고 파일이 너무 큽니다.\n다른 사진을 선택해주세요.",
        );
      } else {
        setBlocked(false);
        setNotice("이미지 자동 압축에 실패해 원본으로 업로드됩니다.");
      }
    }
  }, []);

  // 선택 파일 처리 — private: E2EE+픽셀화 미리보기 / public: 리사이즈 File(서버 워터마크)
  const processFile = useCallback(
    async (file: File) => {
      setNotice(null);
      clearHidden();
      await removeUploaded();

      if (!file.type.startsWith("image/")) {
        setNotice("이미지 파일만 첨부할 수 있습니다.");
        setBlocked(false);
        return;
      }
      if (file.size > INPUT_BYTES) {
        setBlocked(true);
        setNotice("이미지 파일은 15MB 이하여야 합니다.");
        window.alert("사진 파일이 너무 큽니다 (15MB 초과).\n더 작은 사진을 선택해주세요.");
        setBlocked(false);
        return;
      }

      // Private 경로 — 암호화+업로드 성공 시 파일 input은 비워 서버에 원본이 전송되지 않음
      if (modeRef.current === "private") {
        setBlocked(true);
        setNotice("사진을 암호화하고 있습니다...");
        if (await runE2ee(file)) {
          const input = inputRef.current;
          if (input) input.value = "";
          setBlocked(false);
          setNotice("사진이 암호화되어 안전하게 저장됩니다.");
          return;
        }
      }

      // Public 경로(또는 E2EE 실패 폴백) — 리사이즈 File → 서버 워터마크 공개 업로드
      await applyPublicPath(file);
    },
    [applyPublicPath, clearHidden, removeUploaded, runE2ee],
  );

  // 외부 소스 이미지 주입 — E2EE 없이 public 경로로 처리.
  // 기존 선택(E2EE 업로드 포함)은 제거하고 새 파일로 교체한다.
  useImperativeHandle(ref, () => ({
    injectPublicFile: async (file: File) => {
      setNotice(null);
      clearHidden();
      await removeUploaded();
      fileRef.current = file;
      setFileName(file.name);
      setPreview(file ? URL.createObjectURL(file) : null);
      onFileChange?.(file.name);
      await applyPublicPath(file);
    },
  }), [applyPublicPath, clearHidden, onFileChange, removeUploaded]);

  // 모드 전환 — ref 갱신 + 선택된 사진이 있으면 새 경로로 재처리
  useEffect(() => {
    modeRef.current = mode;
    const file = fileRef.current;
    if (file) void processFile(file);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- mode 변경 시에만 재처리
  }, [mode]);

  async function handleChange(e: React.ChangeEvent<HTMLInputElement>) {
    const input = e.target;
    const file = input.files?.[0];
    fileRef.current = file ?? null;
    setFileName(file?.name ?? null);
    setPreview(file ? URL.createObjectURL(file) : null);
    onFileChange?.(file?.name ?? null);
    if (!file) {
      setBlocked(false);
      return;
    }
    await processFile(file);
  }

  return (
    <div>
      {/* 네이티브 input은 숨기고 커스텀 '파일 선택' 버튼 + 파일명 표시
          (private 모드는 처리 후 input.value를 비워 네이티브 표기가
          '선택된 파일 없음'으로 돌아가는 문제 대응) */}
      <label
        htmlFor={id}
        className={`${className ?? ""} inline-flex w-full cursor-pointer items-center justify-center rounded-md border border-neutral-300 bg-white px-3 py-2 text-sm font-medium text-neutral-700 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-200`}
      >
        파일 선택
      </label>
      <input
        ref={inputRef}
        id={id}
        name="image"
        type="file"
        accept="image/*"
        onChange={handleChange}
        className="hidden"
      />
      {fileName && (
        <p className="mt-1 truncate text-xs text-neutral-600 dark:text-neutral-400">
          업로드된 파일: {fileName}
        </p>
      )}
      {previewUrl && (
        // eslint-disable-next-line @next/next/no-img-element -- 로컬 object URL 미리보기
        <img
          src={previewUrl}
          alt="선택한 사진 미리보기"
          className="mt-2 h-44 w-full rounded-md border border-neutral-200 object-cover dark:border-neutral-700"
        />
      )}
      <input ref={urlRef} type="hidden" name="place_image_url" />
      <input ref={encRef} type="hidden" name="place_image_enc_path" />
      {notice && (
        <p className="mt-1 text-xs text-neutral-500">{notice}</p>
      )}
    </div>
  );
});

async function resize(file: File): Promise<File> {
  const bitmap = await createImageBitmap(file, {
    imageOrientation: "from-image",
  });

  const base = file.name.replace(/\.[^.]+$/, "") || "place";
  // 품질/해상도를 단계적으로 낮춰 출력이 ~3MB 이하가 되도록 함
  const steps: Array<[number, number]> = [
    [MAX_DIM, 0.85],
    [MAX_DIM, 0.7],
    [1200, 0.7],
    [1000, 0.6],
  ];

  let last: File | null = null;
  for (const [dim, quality] of steps) {
    const blob = await drawJpeg(bitmap, dim, quality);
    if (!blob) continue;
    last = new File([blob], `${base}.jpg`, { type: "image/jpeg" });
    if (last.size <= MAX_OUTPUT_BYTES) break;
  }
  bitmap.close();
  if (!last) throw new Error("toBlob failed");
  return last;
}

function drawJpeg(
  bitmap: ImageBitmap,
  maxDim: number,
  quality: number,
): Promise<Blob | null> {
  const scale = Math.min(1, maxDim / Math.max(bitmap.width, bitmap.height));
  const w = Math.max(1, Math.round(bitmap.width * scale));
  const h = Math.max(1, Math.round(bitmap.height * scale));

  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) return Promise.resolve(null);
  ctx.drawImage(bitmap, 0, 0, w, h);

  return new Promise((resolve) =>
    canvas.toBlob(resolve, "image/jpeg", quality),
  );
}
