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

import { restHeaders, sameSecret, serviceKey } from "../_shared/service.ts";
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

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export function firstName(profile: { display_name?: string | null; username?: string | null } | undefined): string {
  const display = profile?.display_name?.trim();
  if (display) return display.split(/\s+/)[0];
  return profile?.username ? `@${profile.username}` : "Someone";
}

/** Same sentences as ActivityModel.swift, with the actor's name in front. */
export function alertBody(kind: string, actor: string, showName: string | null, score: number | null, answered = false): string | null {
  switch (kind) {
    case "follow":
      return `${actor} started following you`;
    case "same_show":
      return showName ? `${actor} was at ${showName} too${score === null ? "" : ` and gave it a ${score}`}` : null;
    case "first_wristband":
      return showName ? `${actor} logged their first wristband: ${showName}` : null;
    case "show_invite":
      return showName
        ? `${actor} invited you as going to ${showName} with them${answered ? "" : ". Post your wristband too"}`
        : null;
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
    if (!expected || !(await sameSecret(given, expected))) return json(401, { error: "unauthorized" });

    let payload: { type?: unknown; table?: unknown; record?: NotificationRecord };
    try {
      payload = await request.json();
    } catch {
      return json(400, { error: "bad_request" });
    }
    if (!isObject(payload)) return json(400, { error: "bad_request" });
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
    async function rows(path: string): Promise<Record<string, unknown>[]> {
      const response = await timed(`${baseURL}/rest/v1/${path}`, { headers: restHeaders(key!) });
      if (!response.ok) {
        await response.body?.cancel();
        throw new Error(`PostgREST returned ${response.status}`);
      }
      const data: unknown = await response.json();
      if (!Array.isArray(data) || !data.every(isObject)) throw new Error("Invalid PostgREST rows");
      return data;
    }

    try {
      const blocks = await rows(
        `blocks?select=blocker_id&or=(and(blocker_id.eq.${recipient},blocked_id.eq.${actor}),and(blocker_id.eq.${actor},blocked_id.eq.${recipient}))`,
      );
      if (!blocks.every((row) => typeof row.blocker_id === "string")) throw new Error("Invalid block");
      if (blocks.length) return json(200, { sent: 0, skipped: "blocked" });

      const tokens = (await rows(`push_tokens?select=token,environment&user_id=eq.${recipient}`)).map(({ token, environment }) => {
        if (typeof token !== "string" || (environment !== "sandbox" && environment !== "production")) throw new Error("Invalid device");
        return { token, environment };
      });
      if (!tokens.length) return json(200, { sent: 0, skipped: "no_devices" });

      const [profile] = await rows(`profiles?select=display_name,username&id=eq.${actor}`);
      const nullableString = (value: unknown): value is string | null => value === null || typeof value === "string";
      let actorName = "Someone";
      if (profile) {
        const { display_name, username } = profile;
        if (!nullableString(display_name) || !nullableString(username)) throw new Error("Invalid profile");
        actorName = firstName({ display_name, username });
      }
      let showName: string | null = null;
      let score: number | null = null;
      if (typeof record.wristband_id === "string") {
        const [wristband] = await rows(`wristbands?select=score,events(name)&id=eq.${record.wristband_id}`);
        if (wristband) {
          const { events, score: rating } = wristband;
          if (rating !== null && typeof rating !== "number") throw new Error("Invalid score");
          score = rating;
          if (events !== null) {
            if (!isObject(events) || typeof events.name !== "string") throw new Error("Invalid event");
            showName = events.name;
          }
        }
      }
      let answered = false;
      if (record.kind === "show_invite") {
        // Already accepted when it is sent means they collected the show before being invited.
        const [invite] = await rows(
          `wristband_companions?select=accepted_at&wristband_id=eq.${record.wristband_id}&companion_id=eq.${recipient}`,
        );
        if (!invite) return json(200, { sent: 0, skipped: "withdrawn" });
        if (!nullableString(invite.accepted_at)) throw new Error("Invalid invite");
        answered = invite.accepted_at !== null;
      }
      const body = alertBody(record.kind as string, actorName, showName, score, answered);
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
