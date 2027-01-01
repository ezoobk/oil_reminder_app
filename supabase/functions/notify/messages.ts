// What to send, and to whom, for a database change. Pure: no network.

export type WebhookPayload = {
  type: "INSERT" | "UPDATE" | "DELETE";
  table: string;
  schema: string;
  record: Record<string, unknown> | null;
  old_record: Record<string, unknown> | null;
};

/** Looks up what the message needs; the function passes a database version. */
export type Lookup = {
  vehicleOwnerAndName(vehicleId: string): Promise<{ ownerId: string; carName: string } | null>;
  workshop(workshopId: string): Promise<{ ownerId: string; shopName: string } | null>;
};

export type Outgoing = { userId: string; title: string; body: string };

export async function buildMessages(p: WebhookPayload, db: Lookup): Promise<Outgoing[]> {
  const r = p.record ?? {};
  const old = p.old_record ?? {};

  // A workshop scanned a car linked to another one: ask the owner.
  if (p.table === "workshop_links" && p.type === "INSERT" && r.status === "pending") {
    const car = await db.vehicleOwnerAndName(String(r.vehicle_id));
    const ws = await db.workshop(String(r.workshop_id));
    if (!car || !ws) return [];
    return [{
      userId: car.ownerId,
      title: "طلب ربط سيارتك بورشة",
      body: `«${ws.shopName}» تطلب ربط ${car.carName} بها. افتح «عدّاد» للموافقة أو الرفض.`,
    }];
  }

  // The admin activated a workshop that was waiting.
  if (
    p.table === "workshops" && p.type === "UPDATE" &&
    r.status === "active" && old.status !== "active"
  ) {
    const ws = await db.workshop(String(r.id));
    if (!ws) return [];
    return [{
      userId: ws.ownerId,
      title: "تم تفعيل ورشتك",
      body: `أصبح حساب «${ws.shopName}» نشطاً. تستطيع الآن تسجيل تغييرات الزيت لزبائنك.`,
    }];
  }

  return [];
}
