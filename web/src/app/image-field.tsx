"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { getBrowserSupabase } from "@/lib/browser-supabase";
import {
  ENC_BUCKET,
  IMGKEY_PENDING,
  PUBLIC_BUCKET,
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
export function ImageField({
  className,
  id = "image",
  keyStorageRef,
  title,
}: {
  className?: string;
  id?: string;
  // 수정/관리자 화면처럼 초대장 ref를 아는 경우 — 키를 pending 대신 해당 ref에 바로 저장
  keyStorageRef?: string;
  // 폼에 title 필드가 없는 경우(관리자 사진 단독 변경) 워터마크용 모임 이름
  title?: string;
}) {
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
  const [notice, setNotice] = useState<string | null>(null);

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
    const supabase = getBrowserSupabase();
    const jobs: Promise<unknown>[] = [];
    if (preview) {
      jobs.push(supabase.storage.from(PUBLIC_BUCKET).remove([preview]));
    }
    if (enc) {
      jobs.push(supabase.storage.from(ENC_BUCKET).remove([enc]));
    }
    await Promise.allSettled(jobs);
  }, []);

  // E2EE 처리 + 업로드. 성공 시 true, 실패 시 false (호출부에서 폴백 처리)
  const runE2ee = useCallback(
    async (file: File): Promise<boolean> => {
      await removeUploaded();
      try {
        const processed = await processPlaceImage(file, getTitle());
        const supabase = getBrowserSupabase();

        const previewPath = `prev-${crypto.randomUUID()}.jpg`;
        const { error: previewErr } = await supabase.storage
          .from(PUBLIC_BUCKET)
          .upload(previewPath, processed.previewBlob, {
            contentType: "image/jpeg",
            upsert: false,
          });
        if (previewErr) throw previewErr;
        const previewUrl = supabase.storage
          .from(PUBLIC_BUCKET)
          .getPublicUrl(previewPath).data.publicUrl;

        const encPath = `enc-${crypto.randomUUID()}.bin`;
        const { error: encErr } = await supabase.storage
          .from(ENC_BUCKET)
          .upload(encPath, processed.encBytes, {
            contentType: "application/octet-stream",
            upsert: false,
          });
        if (encErr) {
          await supabase.storage.from(PUBLIC_BUCKET).remove([previewPath]);
          throw encErr;
        }

        uploadedPathsRef.current = { preview: previewPath, enc: encPath };
        if (urlRef.current) urlRef.current.value = previewUrl;
        if (encRef.current) encRef.current.value = encPath;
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

  async function handleChange(e: React.ChangeEvent<HTMLInputElement>) {
    const input = e.target;
    const file = input.files?.[0];
    setNotice(null);
    clearHidden();
    fileRef.current = file ?? null;
    await removeUploaded();

    if (!file) {
      setBlocked(false);
      return;
    }

    if (!file.type.startsWith("image/")) {
      setNotice("이미지 파일만 첨부할 수 있습니다.");
      input.value = "";
      fileRef.current = null;
      setBlocked(false);
      return;
    }
    if (file.size > INPUT_BYTES) {
      setBlocked(true);
      setNotice("이미지 파일은 15MB 이하여야 합니다.");
      window.alert("사진 파일이 너무 큽니다 (15MB 초과).\n더 작은 사진을 선택해주세요.");
      input.value = "";
      fileRef.current = null;
      return;
    }

    // E2EE 경로 — 암호화+업로드 성공 시 파일 input은 비워 서버에 원본이 전송되지 않음
    setBlocked(true);
    setNotice("사진을 암호화하고 있습니다...");
    if (await runE2ee(file)) {
      input.value = "";
      setBlocked(false);
      setNotice("사진이 암호화되어 안전하게 저장됩니다.");
      return;
    }

    // 폴백 — 리사이즈 File 경로 (서버에서 워터마크 후 공개 저장)
    try {
      const resized = await resize(file);
      const dt = new DataTransfer();
      dt.items.add(resized);
      input.files = dt.files;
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
  }

  return (
    <div>
      <input
        ref={inputRef}
        id={id}
        name="image"
        type="file"
        accept="image/*"
        onChange={handleChange}
        className={className}
      />
      <input ref={urlRef} type="hidden" name="place_image_url" />
      <input ref={encRef} type="hidden" name="place_image_enc_path" />
      {notice && (
        <p className="mt-1 text-xs text-neutral-500">{notice}</p>
      )}
    </div>
  );
}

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
