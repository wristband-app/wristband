import { assert, assertEquals } from "jsr:@std/assert@1";
import { alertBody, firstName, makeHandler } from "./handler.ts";
import { base64url, isDeadToken } from "./apns.ts";

const BASE = "https://proj.supabase.co";
const ME = "11111111-1111-4111-8111-111111111111";
const ACTOR = "22222222-2222-4222-8222-222222222222";
const NOTE = "33333333-3333-4333-8333-333333333333";
const WB = "44444444-4444-4444-8444-444444444444";
const TOKEN_A = "a".repeat(64);
const TOKEN_B = "b".repeat(64);

async function makeKey() {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  let binary = "";
  for (const byte of der) binary += String.fromCharCode(byte);
  return { pem: `-----BEGIN PRIVATE KEY-----\n${btoa(binary)}\n-----END PRIVATE KEY-----`, publicKey: pair.publicKey };
}

async function setup(options: {
  lookup?: { table: string; status: number; body: unknown };
  blocked?: boolean;
  invite?: Record<string, unknown>[];
  tokens?: { token: string; environment: string }[];
  apnsStatus?: (token: string) => { status: number; reason?: string };
  env?: Record<string, string | undefined>;
} = {}) {
  const { pem, publicKey } = await makeKey();
  const values: Record<string, string | undefined> = {
    SUPABASE_URL: BASE,
    SUPABASE_SERVICE_ROLE_KEY: "eyJservice",
    PUSH_WEBHOOK_SECRET: "hook-secret",
    APNS_KEY_ID: "KEYID12345",
    APNS_TEAM_ID: "TEAM123456",
    APNS_PRIVATE_KEY: pem,
    ...options.env,
  };
  const calls: Array<{ url: string; init?: RequestInit }> = [];
  const logs: Record<string, unknown>[] = [];
  const fetchFn = ((input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    calls.push({ url, init });
    const respond = (status: number, body?: unknown) =>
      Promise.resolve(new Response(body === undefined ? null : JSON.stringify(body), { status }));
    if (options.lookup && url.startsWith(`${BASE}/rest/v1/${options.lookup.table}?`)) {
      return respond(options.lookup.status, options.lookup.body);
    }
    if (url.startsWith(`${BASE}/rest/v1/blocks`)) return respond(200, options.blocked ? [{ blocker_id: ME }] : []);
    if (url.startsWith(`${BASE}/rest/v1/push_tokens?select`)) {
      return respond(200, options.tokens ?? [{ token: TOKEN_A, environment: "sandbox" }]);
    }
    if (url.startsWith(`${BASE}/rest/v1/push_tokens?token`)) return respond(204);
    if (url.startsWith(`${BASE}/rest/v1/profiles`)) return respond(200, [{ display_name: "Maya Chen", username: "maya" }]);
    if (url.startsWith(`${BASE}/rest/v1/wristbands`)) return respond(200, [{ score: 9, events: { name: "Night Fever" } }]);
    if (url.startsWith(`${BASE}/rest/v1/wristband_companions`)) return respond(200, options.invite ?? [{ accepted_at: null }]);
    if (url.includes("push.apple.com/3/device/")) {
      const token = url.split("/").pop()!;
      const { status, reason } = options.apnsStatus?.(token) ?? { status: 200 };
      return respond(status, reason ? { reason } : undefined);
    }
    return respond(404);
  }) as typeof fetch;
  const handler = makeHandler({ env: (n) => values[n], fetch: fetchFn, now: () => 1_700_000_000_000, log: (e) => logs.push(e) });
  return { handler, calls, logs, publicKey };
}

function hook(record: Record<string, unknown>, secret = "hook-secret"): Request {
  return new Request("https://fn/send-push", {
    method: "POST",
    headers: { "x-webhook-secret": secret, "Content-Type": "application/json" },
    body: JSON.stringify({ type: "INSERT", table: "notifications", schema: "public", record, old_record: null }),
  });
}

const sameShow = { id: NOTE, user_id: ME, actor_id: ACTOR, kind: "same_show", wristband_id: WB };

Deno.test("same_show leaves out a missing rating but keeps a real 0", () => {
  assertEquals(alertBody("same_show", "Maya", "Night Fever", null), "Maya was at Night Fever too");
  assertEquals(alertBody("same_show", "Maya", "Night Fever", 0), "Maya was at Night Fever too and gave it a 0");
});

Deno.test("same_show sends the Activity sentence to every device, signed for APNs", async () => {
  const { handler, calls, publicKey } = await setup({
    tokens: [{ token: TOKEN_A, environment: "sandbox" }, { token: TOKEN_B, environment: "production" }],
  });
  const response = await handler(hook(sameShow));
  assertEquals(await response.json(), { sent: 2 });

  const pushes = calls.filter((c) => c.url.includes("/3/device/"));
  assertEquals(pushes.map((c) => new URL(c.url).host), ["api.sandbox.push.apple.com", "api.push.apple.com"]);
  const headers = pushes[0].init?.headers as Record<string, string>;
  assertEquals(headers["apns-topic"], "com.wristband.wristband");
  assertEquals(headers["apns-push-type"], "alert");
  const body = JSON.parse(String(pushes[0].init?.body));
  assertEquals(body.aps.alert.body, "Maya was at Night Fever too and gave it a 9");
  assertEquals(body.kind, "same_show");

  // The provider token is a valid ES256 JWT for our team and key.
  const [h, p, s] = headers.authorization.replace("bearer ", "").split(".");
  assertEquals(JSON.parse(atob(h.replaceAll("-", "+").replaceAll("_", "/"))), { alg: "ES256", kid: "KEYID12345" });
  assertEquals(JSON.parse(atob(p.replaceAll("-", "+").replaceAll("_", "/"))).iss, "TEAM123456");
  const sig = Uint8Array.from(atob(s.replaceAll("-", "+").replaceAll("_", "/") + "=="), (c) => c.charCodeAt(0));
  assert(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, sig, new TextEncoder().encode(`${h}.${p}`)));
});

Deno.test("dead tokens are removed, live ones still get the push", async () => {
  const { handler, calls } = await setup({
    tokens: [{ token: TOKEN_A, environment: "sandbox" }, { token: TOKEN_B, environment: "sandbox" }],
    apnsStatus: (t) => t === TOKEN_A ? { status: 410, reason: "Unregistered" } : { status: 200 },
  });
  assertEquals(await (await handler(hook(sameShow))).json(), { sent: 1 });
  const deletes = calls.filter((c) => c.init?.method === "DELETE");
  assertEquals(deletes.map((c) => c.url), [`${BASE}/rest/v1/push_tokens?token=eq.${TOKEN_A}`]);
});

Deno.test("blocked pairs and accounts without devices get nothing", async () => {
  const blocked = await setup({ blocked: true });
  assertEquals(await (await blocked.handler(hook(sameShow))).json(), { sent: 0, skipped: "blocked" });
  assert(!blocked.calls.some((c) => c.url.includes("/3/device/")));
  const none = await setup({ tokens: [] });
  assertEquals(await (await none.handler(hook(sameShow))).json(), { sent: 0, skipped: "no_devices" });
});

Deno.test("follow needs no wristband lookup", async () => {
  const { handler, calls } = await setup();
  const response = await handler(hook({ id: NOTE, user_id: ME, actor_id: ACTOR, kind: "follow", wristband_id: null }));
  assertEquals(await response.json(), { sent: 1 });
  assert(!calls.some((c) => c.url.includes("/rest/v1/wristbands")));
  const push = calls.find((c) => c.url.includes("/3/device/"))!;
  assertEquals(JSON.parse(String(push.init?.body)).aps.alert.body, "Maya started following you");
});

Deno.test("show_invite asks for a wristband unless they have one, and a withdrawn invite sends nothing", async () => {
  const invite = { ...sameShow, kind: "show_invite" };
  const sentBody = async (rows?: Record<string, unknown>[]) => {
    const { handler, calls } = await setup({ invite: rows });
    await handler(hook(invite));
    const push = calls.find((c) => c.url.includes("/3/device/"));
    return push && JSON.parse(String(push.init?.body)).aps.alert.body;
  };
  assertEquals(await sentBody(), "Maya invited you as going to Night Fever with them. Post your wristband too");
  assertEquals(await sentBody([{ accepted_at: "2027-01-01T00:00:00Z" }]), "Maya invited you as going to Night Fever with them");
  assertEquals(await sentBody([]), undefined);
});

Deno.test("rejects wrong secret, bad records and other events; missing APNs config is a no-op", async () => {
  const { handler } = await setup();
  assertEquals((await handler(hook(sameShow, "nope"))).status, 401);
  assertEquals((await handler(hook({ ...sameShow, user_id: "not-a-uuid" }))).status, 400);
  assertEquals((await handler(new Request("https://fn", { method: "GET" }))).status, 405);
  const update = new Request("https://fn", {
    method: "POST",
    headers: { "x-webhook-secret": "hook-secret" },
    body: JSON.stringify({ type: "UPDATE", table: "notifications", record: sameShow }),
  });
  assertEquals((await (await handler(update)).json()).skipped, "not_an_insert");
  const unconfigured = await setup({ env: { APNS_PRIVATE_KEY: undefined } });
  assertEquals(await (await unconfigured.handler(hook(sameShow))).json(), { sent: 0, skipped: "not_configured" });
  const noSecret = await setup({ env: { PUSH_WEBHOOK_SECRET: undefined } });
  assertEquals((await noSecret.handler(hook(sameShow))).status, 401);
});

Deno.test("copy helpers", () => {
  assertEquals(firstName({ display_name: "  Maya Chen ", username: "maya" }), "Maya");
  assertEquals(firstName({ display_name: null, username: "dev" }), "@dev");
  assertEquals(firstName(undefined), "Someone");
  assertEquals(alertBody("first_wristband", "Sam", "Late Set", null), "Sam logged their first wristband: Late Set");
  assertEquals(alertBody("same_show", "Sam", null, 3), null);
  assertEquals(alertBody("mystery", "Sam", "x", 1), null);
  assert(isDeadToken(400, "BadDeviceToken") && !isDeadToken(429, "TooManyRequests"));
  assertEquals(base64url("hi?"), "aGk_");
});

Deno.test("lookup failures stop before the next lookup or push", async () => {
  for (const table of ["blocks", "push_tokens", "profiles", "wristbands"]) {
    for (const [status, body] of [[503, []], [200, {}], [200, [{}]]] as const) {
      const { handler, calls } = await setup({ lookup: { table, status, body } });
      assertEquals((await handler(hook(sameShow))).status, 500);
      assert(calls.at(-1)?.url.startsWith(`${BASE}/rest/v1/${table}?`));
    }
  }
});

Deno.test("non-object webhook payloads are bad requests", async () => {
  const { handler, calls } = await setup();
  for (const payload of [null, false, 1, "text", []]) {
    const request = new Request("https://fn", {
      method: "POST", headers: { "x-webhook-secret": "hook-secret" }, body: JSON.stringify(payload),
    });
    assertEquals((await handler(request)).status, 400);
  }
  assertEquals(calls.length, 0);
});
