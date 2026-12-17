// عدّاد — إرسال إشعارات الخادم عبر FCM (HTTP v1).
// تستدعيها Database Webhooks في Supabase. الإعداد في README.md بجانبها.
import { createClient } from "npm:@supabase/supabase-js@2";
import { buildMessages, type Lookup, type WebhookPayload } from "./messages.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

const lookup: Lookup = {
  async vehicleOwnerAndName(id) {
    const { data } = await supabase.from("vehicles")
      .select("owner_id, nickname, make, model").eq("id", id).maybeSingle();
    if (!data) return null;
    const name = (data.nickname as string)?.trim() ||
      [data.make, data.model].filter(Boolean).join(" ") || "سيارتك";
    return { ownerId: data.owner_id as string, carName: name };
  },
  async workshop(id) {
    const { data } = await supabase.from("workshops")
      .select("owner_id, shop_name").eq("id", id).maybeSingle();
    if (!data) return null;
    return { ownerId: data.owner_id as string, shopName: data.shop_name as string };
  },
};

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

let cached: { token: string; expires: number } | null = null;

/** OAuth token for FCM from the service account (signed JWT). */
async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.expires > now + 60) return cached.token;
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`),
  ));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64url(sig)}`,
    }),
  });
  if (!res.ok) throw new Error(`oauth ${res.status}: ${await res.text()}`);
  const json = await res.json();
  cached = { token: json.access_token, expires: now + (json.expires_in ?? 3600) };
  return cached.token;
}

Deno.serve(async (req) => {
  // Only the database webhook may call this function.
  if (req.headers.get("x-webhook-secret") !== Deno.env.get("WEBHOOK_SECRET")) {
    return new Response("forbidden", { status: 403 });
  }
  const payload = (await req.json()) as WebhookPayload;
  const messages = await buildMessages(payload, lookup);
  if (messages.length === 0) return Response.json({ sent: 0 });

  const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT")!) as ServiceAccount;
  const token = await accessToken(sa);
  let sent = 0;
  for (const m of messages) {
    const { data: devices } = await supabase.from("device_tokens")
      .select("token").eq("user_id", m.userId);
    for (const d of devices ?? []) {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
        {
          method: "POST",
          headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
          body: JSON.stringify({
            message: {
              token: d.token,
              notification: { title: m.title, body: m.body },
              android: { priority: "high" },
            },
          }),
        },
      );
      if (res.ok) {
        sent++;
      } else if (res.status === 404 || res.status === 400) {
        // The app was removed or the token expired: forget it.
        await supabase.from("device_tokens").delete().eq("token", d.token);
      } else {
        console.error("fcm", res.status, await res.text());
      }
    }
  }
  return Response.json({ sent });
});
