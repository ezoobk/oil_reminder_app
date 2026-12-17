import { assertEquals } from "jsr:@std/assert@1";
import { buildMessages, type Lookup } from "./messages.ts";

const db: Lookup = {
  vehicleOwnerAndName: async () => ({ ownerId: "owner-1", carName: "كورولا" }),
  workshop: async () => ({ ownerId: "shop-owner", shopName: "مركز النخبة" }),
};

Deno.test("a pending link notifies the car owner", async () => {
  const m = await buildMessages({
    type: "INSERT", table: "workshop_links", schema: "public",
    record: { vehicle_id: "v", workshop_id: "w", status: "pending" }, old_record: null,
  }, db);
  assertEquals(m.length, 1);
  assertEquals(m[0].userId, "owner-1");
  assertEquals(m[0].body.includes("«مركز النخبة»"), true);
});

Deno.test("an active first link sends nothing", async () => {
  const m = await buildMessages({
    type: "INSERT", table: "workshop_links", schema: "public",
    record: { vehicle_id: "v", workshop_id: "w", status: "active" }, old_record: null,
  }, db);
  assertEquals(m.length, 0);
});

Deno.test("activating a workshop notifies its owner, once", async () => {
  const activate = await buildMessages({
    type: "UPDATE", table: "workshops", schema: "public",
    record: { id: "w", status: "active" }, old_record: { id: "w", status: "pending" },
  }, db);
  assertEquals(activate.map((x) => x.userId), ["shop-owner"]);
  const edit = await buildMessages({
    type: "UPDATE", table: "workshops", schema: "public",
    record: { id: "w", status: "active" }, old_record: { id: "w", status: "active" },
  }, db);
  assertEquals(edit.length, 0);
});
