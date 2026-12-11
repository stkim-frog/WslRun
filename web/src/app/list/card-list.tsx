"use client";

import { useEffect, useState } from "react";
import {
  getCardRegistry,
  removeCardRegistryEntry,
  setCardRegistryHidden,
  type CardRegistryEntry,
} from "@/lib/card-registry";
import { cardKindEmoji, cardKindLabel, type CardRecord } from "@/lib/cards";

// 카드 탭 — 기기 로컬 card_registry 기반 "만든 카드/받은 카드" 목록.
// 각 slug를 /api/cards/[slug]에서 조회해 최신 카드 정보를 표시.
export function CardListSection() {
  const [registry, setRegistry] = useState<CardRegistryEntry[]>([]);
  const [cards, setCards] = useState<Record<string, CardRecord>>({});
  const [loading, setLoading] = useState(true);
  const [listTab, setListTab] = useState<"made" | "received">("made");
  const [showHidden, setShowHidden] = useState(false);

  useEffect(() => {
    let cancelled = false;
    const load = async () => {
      const entries = getCardRegistry();
      setRegistry(entries);
      const found: Record<string, CardRecord> = {};
      await Promise.all(
        entries.map(async (e) => {
          try {
            const res = await fetch(`/api/cards/${encodeURIComponent(e.ref)}`);
            const data = (await res.json()) as {
              ok?: boolean;
              card?: CardRecord;
            };
            if (data.ok && data.card) found[e.ref] = data.card;
          } catch {
            // 개별 조회 실패는 무시
          }
        }),
      );
      if (cancelled) return;
      // 서버에서 사라진 카드(삭제됨)는 레지스트리에서 정리
      const keep = entries.filter((e) => found[e.ref]);
      if (keep.length !== entries.length) {
        window.localStorage.setItem(
          "wslrun_card_registry",
          JSON.stringify(keep),
        );
        setRegistry(keep);
      }
      setCards(found);
      setLoading(false);
    };
    void load();
    return () => {
      cancelled = true;
    };
  }, []);

  function hide(ref: string) {
    setCardRegistryHidden(ref, true);
    setRegistry((prev) =>
      prev.map((e) => (e.ref === ref ? { ...e, hidden: true } : e)),
    );
  }

  function restore(ref: string) {
    setCardRegistryHidden(ref, false);
    setRegistry((prev) =>
      prev.map((e) => (e.ref === ref ? { ...e, hidden: undefined } : e)),
    );
  }

  function purge(ref: string) {
    removeCardRegistryEntry(ref);
    setRegistry((prev) => prev.filter((e) => e.ref !== ref));
    setCards((prev) => {
      const next = { ...prev };
      delete next[ref];
      return next;
    });
  }

  const isHidden = (ref: string) =>
    registry.find((e) => e.ref === ref)?.hidden === true;

  const madeCount = registry.filter((e) => e.role === "made").length;
  const receivedCount = registry.length - madeCount;
  const wantMade = listTab === "made";
  const tabEntries = registry.filter(
    (e) => (e.role === "made") === wantMade && cards[e.ref],
  );
  const visibleEntries = tabEntries.filter((e) => !isHidden(e.ref));
  const hiddenEntries = tabEntries.filter((e) => isHidden(e.ref));

  if (loading) {
    return (
      <p className="rounded-lg border border-dashed border-neutral-300 p-6 text-center text-sm text-neutral-500 dark:border-neutral-700">
        불러오는 중...
      </p>
    );
  }

  return (
    <div>
      {/* 만든 카드 / 받은 카드 역할 탭 */}
      <div className="mb-3 flex gap-2">
        {(
          [
            ["made", "만든 카드", madeCount],
            ["received", "받은 카드", receivedCount],
          ] as const
        ).map(([tab, label, count]) => (
          <button
            key={tab}
            onClick={() => setListTab(tab)}
            className={`flex-1 rounded-lg border px-2 py-1.5 text-[11px] font-bold ${
              listTab === tab
                ? "border-rose-300 bg-rose-50 text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300"
                : "border-neutral-200 bg-white text-neutral-400 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-500"
            }`}
          >
            {label} {count}
          </button>
        ))}
      </div>

      {visibleEntries.length === 0 ? (
        <p className="rounded-lg border border-dashed border-neutral-300 p-6 text-center text-sm text-neutral-500 dark:border-neutral-700">
          {hiddenEntries.length > 0
            ? "표시 중인 카드가 없습니다. 아래 '숨긴 카드'에서 복원하세요."
            : listTab === "made"
              ? "만든 카드가 없습니다. 한줄카드장에서 카드를 만들면 여기에 표시됩니다."
              : "받은 카드가 없습니다. 카드 링크를 열면 여기에 자동으로 저장됩니다."}
        </p>
      ) : (
        <ul className="space-y-3">
          {visibleEntries.map((e) => {
            const card = cards[e.ref]!;
            const when = new Date(card.created).toLocaleString("ko-KR", {
              month: "long",
              day: "numeric",
              hour: "numeric",
              minute: "2-digit",
            });
            return (
              <li
                key={e.ref}
                className="rounded-lg border border-neutral-200 dark:border-neutral-700"
              >
                <a
                  href={`/c/${encodeURIComponent(e.ref)}`}
                  className="flex items-center gap-3 p-2.5 active:bg-neutral-50 dark:active:bg-neutral-800"
                >
                  {card.image_url ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img
                      src={card.image_url}
                      alt=""
                      className="h-14 w-14 shrink-0 rounded-md object-cover"
                    />
                  ) : (
                    <div className="flex h-14 w-14 shrink-0 items-center justify-center rounded-md bg-rose-100 text-xl dark:bg-rose-950/50">
                      {cardKindEmoji(card.kind)}
                    </div>
                  )}
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-sm font-bold">
                      {cardKindEmoji(card.kind)} {cardKindLabel(card.kind)} 카드
                    </p>
                    <p className="truncate text-xs text-neutral-500">
                      {when}
                      {e.role === "made" ? " · 내가 만듦" : " · 받음"}
                      {card.share_count > 0 && ` · 공유 ${card.share_count}`}
                    </p>
                    <p className="mt-0.5 truncate text-xs text-neutral-400">
                      {card.message}
                    </p>
                  </div>
                  <span className="shrink-0 text-xs text-neutral-400">›</span>
                </a>
                <div className="border-t border-neutral-100 px-2.5 py-1.5 dark:border-neutral-800">
                  <div className="flex items-center gap-3">
                    <button
                      onClick={() => purge(e.ref)}
                      className="text-xs font-medium text-neutral-400"
                    >
                      목록에서 삭제
                    </button>
                    <button
                      onClick={() => hide(e.ref)}
                      className="text-xs font-medium text-neutral-400"
                    >
                      숨기기
                    </button>
                  </div>
                </div>
              </li>
            );
          })}
        </ul>
      )}

      {/* 숨긴 카드 — 펼치면 복원 가능 */}
      {hiddenEntries.length > 0 && (
        <div className="mt-3 rounded-lg border border-neutral-200 dark:border-neutral-700">
          <button
            onClick={() => setShowHidden((v) => !v)}
            className="flex w-full items-center justify-between px-3 py-2.5 text-sm font-bold text-neutral-500 dark:text-neutral-400"
          >
            숨긴 카드 {hiddenEntries.length}개
            <span className="text-xs">{showHidden ? "▴" : "▾"}</span>
          </button>
          {showHidden && (
            <ul className="divide-y divide-neutral-100 border-t border-neutral-100 dark:divide-neutral-800 dark:border-neutral-800">
              {hiddenEntries.map((e) => {
                const card = cards[e.ref]!;
                return (
                  <li
                    key={e.ref}
                    className="flex items-center gap-3 px-3 py-2.5"
                  >
                    <div className="min-w-0 flex-1">
                      <a
                        href={`/c/${encodeURIComponent(e.ref)}`}
                        className="block truncate text-sm font-bold text-neutral-700 dark:text-neutral-200"
                      >
                        {cardKindEmoji(card.kind)} {cardKindLabel(card.kind)} 카드
                      </a>
                      <p className="truncate text-xs text-neutral-400">
                        {card.message}
                      </p>
                    </div>
                    <button
                      onClick={() => restore(e.ref)}
                      className="shrink-0 rounded-md border border-neutral-300 px-3 py-1.5 text-xs font-bold text-neutral-600 dark:border-neutral-600 dark:text-neutral-300"
                    >
                      다시 표시
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      )}
    </div>
  );
}
