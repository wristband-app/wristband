// send-push: turns a new Activity notification into an iPhone push.
//
// Triggered by a Supabase Database Webhook on `public.notifications` INSERT (setup in
// docs/launch/push.md), which POSTs { type, table, record } with the header
// `x-webhook-secret: <PUSH_WEBHOOK_SECRET>`. JWT verification is off for this function
// (config.toml); the shared secret is the check. Reads names, events and device tokens with the
// service key. Copy matches the Activity screen (ActivityModel.swift).
//
// Secrets: PUSH_WEBHOOK_SECRET, APNS_KEY_ID, APNS_PRIVATE_KEY (.p8 contents), APNS_TEAM_ID
// (or APPLE_TEAM_ID), optional APNS_BUNDLE_ID (default com.wristband.wristband).

import { type APNsConfig, apnsConfigFromEnv, apnsRequest, isDeadToken, makeProviderToken } from "./apns.ts";

export type HandlerDeps = {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  now: () => number;
  log: (entry: Record<string, unknown>) => void;
};

type NotificationRecord = {
  id?: unknown;
  user_id?: unknown;
  actor_id?: unknown;
  kind?: unknown;
  wristband_id?: unknown;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const CALL_TIMEOUT_MS = 8000;

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

function serviceKey(env: HandlerDeps["env"]): string | null {
  const legacy = env("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  try {
    const keys = JSON.parse(env("SUPABASE_SECRET_KEYS") ?? "");
    const first = Array.isArray(keys) ? keys[0] : Object.values(keys ?? {})[0];
    return typeof first === "string" && first ? first : null;
  } catch {
    return null;
  }
}

function restHeaders(key: string): Record<string, string> {
  const headers: Record<string, string> = { apikey: key, "Content-Type": "application/json" };
  if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;
  return headers;
}

/** Constant-time compare so the secret can't be guessed byte by byte. */
function sameSecret(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export function firstName(profile: { display_name?: string | null; username?: string | null } | undefined): string {
  const display = profile?.display_name?.trim();
  if (display) return display.split(/\s+/)[0];
  return profile?.username ? `@${profile.username}` : "Someone";
}

/** Same sentences as ActivityModel.swift, with the actor's name in front. */
export function alertBody(kind: string, actor: string, showName: string | null, score: number | null): string | null {
  switch (kind) {
    case "follow":
      return `${actor} started following you`;
    case "same_show":
      return showName ? `${actor} was at ${showName} too and gave it a ${score ?? 0}` : null;
    case "first_wristband":
      return showName ? `${actor} logged their first wristband: ${showName}` : null;
    default:
      return null;
  }
}

export function makeHandler(deps: HandlerDeps): (request: Request) => Promise<Response> {
  let cachedToken: { value: string; issuedAt: number } | null = null;

  async function providerToken(config: APNsConfig): Promise<string> {
    const nowSeconds = Math.floor(deps.now() / 1000);
    // Reuse for 30 minutes: inside Apple's 20–60 minute window.
    if (cachedToken && nowSeconds - cachedToken.issuedAt < 30 * 60) return cachedToken.value;
    cachedToken = { value: await makeProviderToken(config, nowSeconds), issuedAt: nowSeconds };
    return cachedToken.value;
  }

  const timed = (url: string, init: RequestInit = {}) =>
    deps.fetch(url, { ...init, signal: AbortSignal.timeout(CALL_TIMEOUT_MS) });

  return async (request) => {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
    const expected = deps.env("PUSH_WEBHOOK_SECRET");
    const given = request.headers.get("x-webhook-secret") ?? "";
    if (!expected || !sameSecret(given, expected)) return json(401, { error: "unauthorized" });

    let payload: { type?: unknown; table?: unknown; record?: NotificationRecord };
    try {
      payload = await request.json();
    } catch {
      return json(400, { error: "bad_request" });
    }
    const record = payload.record ?? {};
    if (payload.type !== "INSERT" || payload.table !== "notifications") return json(200, { sent: 0, skipped: "not_an_insert" });
    const ids = [record.id, record.user_id, record.actor_id];
    if (!ids.every((v) => typeof v === "string" && UUID.test(v)) || typeof record.kind !== "string") {
      return json(400, { error: "bad_record" });
    }
    if (record.wristband_id != null && !(typeof record.wristband_id === "string" && UUID.test(record.wristband_id))) {
      return json(400, { error: "bad_record" });
    }
    const recipient = record.user_id as string;
    const actor = record.actor_id as string;

    const apns = apnsConfigFromEnv(deps.env);
    const baseURL = deps.env("SUPABASE_URL");
    const key = serviceKey(deps.env);
    if (!apns || !baseURL || !key) {
      deps.log({ fn: "send-push", ok: false, reason: "not_configured" });
      return json(200, { sent: 0, skipped: "not_configured" });
    }
    const rest = (path: string) => timed(`${baseURL}/rest/v1/${path}`, { headers: restHeaders(key) });

    try {
      // Blocked either way: never push (the Activity screen hides these too).
      const blocks = await (await rest(
        `blocks?select=blocker_id&or=(and(blocker_id.eq.${recipient},blocked_id.eq.${actor}),and(blocker_id.eq.${actor},blocked_id.eq.${recipient}))`,
      )).json();
      if (Array.isArray(blocks) && blocks.length > 0) return json(200, { sent: 0, skipped: "blocked" });

      const tokens = await (await rest(`push_tokens?select=token,environment&user_id=eq.${recipient}`)).json() as
        { token: string; environment: string }[];
      if (!Array.isArray(tokens) || tokens.length === 0) return json(200, { sent: 0, skipped: "no_devices" });

      const profiles = await (await rest(`profiles?select=display_name,username&id=eq.${actor}`)).json();
      let showName: string | null = null;
      let score: number | null = null;
      if (typeof record.wristband_id === "string") {
        const rows = await (await rest(`wristbands?select=score,events(name)&id=eq.${record.wristband_id}`)).json();
        showName = rows?.[0]?.events?.name ?? null;
        score = typeof rows?.[0]?.score === "number" ? rows[0].score : null;
      }
      const body = alertBody(record.kind as string, firstName(profiles?.[0]), showName, score);
      if (!body) return json(200, { sent: 0, skipped: "unknown_kind" });

      const token = await providerToken(apns);
      let sent = 0;
      for (const device of tokens) {
        const { url, init } = apnsRequest(apns, token, device.token, device.environment, {
          body,
          kind: record.kind as string,
          notificationID: record.id as string,
        });
        const response = await timed(url, init);
        if (response.ok) {
          sent++;
          await response.body?.cancel();
          continue;
        }
        const reason = (await response.json().catch(() => ({})))?.reason as string | undefined;
        deps.log({ fn: "send-push", step: "apns", ok: false, status: response.status, reason });
        if (isDeadToken(response.status, reason)) {
          const removed = await timed(`${baseURL}/rest/v1/push_tokens?token=eq.${device.token}`, {
            method: "DELETE",
            headers: restHeaders(key),
          });
          await removed.body?.cancel();
        }
      }
      deps.log({ fn: "send-push", ok: true, kind: record.kind, devices: tokens.length, sent });
      return json(200, { sent });
    } catch (error) {
      deps.log({ fn: "send-push", ok: false, error: String(error) });
      return json(500, { error: "send_failed" });
    }
  };
}
