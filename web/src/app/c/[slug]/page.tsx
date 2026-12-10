import { connection } from "next/server";
import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { createServiceClient } from "@/lib/supabase";
import { cardKindEmoji, cardKindLabel, getCard } from "@/lib/cards";
import { CardShare } from "./card-share";

export const instant = false;

export async function generateMetadata({
  params,
}: {
  params: Promise<{ slug: string }>;
}): Promise<Metadata> {
  await connection();
  const { slug: rawSlug } = await params;
  const slug = decodeURIComponent(rawSlug);
  const card = await getCard(createServiceClient(), slug);
  if (!card) return { title: "Gather 카드" };
  const title = `${card.recipient ? `${card.recipient}님께 ` : ""}${cardKindLabel(card.kind)} 카드`;
  return {
    title,
    description: card.message.slice(0, 80),
    openGraph: card.image_url ? { images: [card.image_url] } : undefined,
  };
}

// 인사 카드 뷰 — /c/<slug>. RSVP 없는 단일 메시지 카드.
export default async function CardPage({
  params,
}: {
  params: Promise<{ slug: string }>;
}) {
  await connection();
  const { slug: rawSlug } = await params;
  const slug = decodeURIComponent(rawSlug);
  const card = await getCard(createServiceClient(), slug);
  if (!card) notFound();

  const shareBase = (process.env.NEXT_PUBLIC_SITE_URL ?? "").replace(/\/$/, "");
  const shareUrl = `${shareBase}/c/${encodeURIComponent(card.slug)}`;
  const year = new Date(card.created).getFullYear();

  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col bg-[#F7F7F9] px-5 pt-6 pb-10">
      {/* 카드 본체 */}
      <div className="overflow-hidden rounded-3xl border border-neutral-200 bg-white shadow-sm">
        {card.image_url && (
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src={card.image_url}
            alt={cardKindLabel(card.kind)}
            className="aspect-[4/3] w-full object-cover"
          />
        )}
        <div className="px-6 py-6">
          <div className="mb-3 flex items-center gap-2">
            <span className="rounded-full bg-rose-50 px-3 py-1 text-xs font-extrabold text-rose-500">
              {cardKindEmoji(card.kind)} {cardKindLabel(card.kind)}
            </span>
          </div>
          {card.recipient && (
            <p className="mb-1 text-sm font-bold text-neutral-500">
              To. {card.recipient}
            </p>
          )}
          <p className="whitespace-pre-wrap text-[15px] leading-relaxed text-neutral-800">
            {card.message}
          </p>
          {card.sender && (
            <p className="mt-4 text-right text-sm font-bold text-neutral-500">
              From. {card.sender}
            </p>
          )}
        </div>
      </div>

      <CardShare card={card} shareUrl={shareUrl} />

      <p className="mt-8 text-center text-[11px] text-neutral-400">
        Gather로 만든 인사 카드 · {year}
      </p>
    </main>
  );
}
