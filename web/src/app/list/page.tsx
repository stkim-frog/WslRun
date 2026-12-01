import { createServiceClient } from "@/lib/supabase";
import { ListClient } from "./list-client";

// 초대장 목록은 요청 시점에 DB에서 읽는 동적 라우트
export const instant = false;

export const metadata = { title: "초대장 목록" };

export default async function ListPage() {
  const supabase = createServiceClient();

  const { data: invitations } = await supabase
    .from("invitation")
    .select(
      "id,slug,title,description,event_at,place_name,place_address,place_lat,place_lng,place_url,place_image_url,capacity,share_count,created_at",
    )
    .order("share_count", { ascending: false })
    .order("created_at", { ascending: false });

  const { data: responses } = await supabase
    .from("response")
    .select("invitation_id,status")
    .eq("status", "attend");

  const attendByInv = new Map<string, number>();
  for (const r of responses ?? []) {
    attendByInv.set(
      r.invitation_id as string,
      (attendByInv.get(r.invitation_id as string) ?? 0) + 1,
    );
  }

  const items = (invitations ?? []).map((inv) => ({
    ref: (inv.slug ?? inv.id) as string,
    id: inv.id as string,
    title: inv.title as string,
    description: inv.description as string | null,
    eventAt: inv.event_at as string,
    placeName: inv.place_name as string | null,
    placeAddress: inv.place_address as string | null,
    placeLat: inv.place_lat as number | null,
    placeLng: inv.place_lng as number | null,
    placeUrl: inv.place_url as string | null,
    imageUrl: inv.place_image_url as string | null,
    capacity: inv.capacity as number,
    shareCount: inv.share_count as number,
    attendCount: attendByInv.get(inv.id as string) ?? 0,
  }));

  return (
    <main className="mx-auto w-full max-w-md flex-1 px-2 pt-4 pb-10">
      <h1 className="text-2xl font-bold mb-1">초대장 목록</h1>
      <p className="text-sm text-neutral-500 mb-4">
        공유가 많은 순, 최신순으로 표시됩니다.
      </p>
      <ListClient items={items} />
    </main>
  );
}
