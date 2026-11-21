import { assert, assertEquals } from "jsr:@std/assert@1";
import { makeHandler } from "./handler.ts";

async function makePem() {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  let binary = "";
  for (const byte of der) binary += String.fromCharCode(byte);
  const body = btoa(binary);
  return { body, pem: `-----BEGIN PRIVATE KEY-----\n${body}\n-----END PRIVATE KEY-----` };
}

const RPC_URL = "https://proj.supabase.co/rest/v1/rpc/delete_my_account";

async function setup(options: {
  apple?: "ok" | "fail" | "none";
  rpcStatus?: number;
  envOverrides?: Record<string, string | undefined>;
} = {}) {
  const { pem, body: pemBody } = await makePem();
  const values: Record<string, string | undefined> = {
    SUPABASE_URL: "https://proj.supabase.co",
    APPLE_TEAM_ID: "TEAM123456",
    APPLE_KEY_ID: "KEY1234567",
    APPLE_CLIENT_ID: "com.wristband.wristband",
    APPLE_PRIVATE_KEY: pem,
    ...options.envOverrides,
  };
  const envLookups: string[] = [];
  const fetches: Array<{ url: string; init?: RequestInit }> = [];
  const logs: string[] = [];
  const fetchFn = ((input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    fetches.push({ url, init });
    if (url === RPC_URL) return Promise.resolve(new Response(null, { status: options.rpcStatus ?? 204 }));
    if (url.endsWith("/auth/token")) {
      return Promise.resolve(
        options.apple === "fail"
          ? new Response(JSON.stringify({ error: "invalid_grant" }), { status: 400 })
          : new Response(JSON.stringify({ refresh_token: "SECRET-REFRESH", access_token: "SECRET-ACCESS" }), { status: 200 }),
      );
    }
    return Promise.resolve(new Response("", { status: 200 }));
  }) as typeof fetch;
  const handler = makeHandler({
    env: (name) => {
      envLookups.push(name);
      return values[name];
    },
    fetch: fetchFn,
    now: () => 1_000_000,
    log: (entry) => logs.push(JSON.stringify(entry)),
  });
  return { handler, fetches, logs, envLookups, pemBody };
}

const post = (body: string, headers: Record<string, string> = { Authorization: "Bearer jwt", apikey: "pub-key" }) =>
  new Request("https://fn.local/delete-account", { method: "POST", headers, body });

Deno.test("GET gives 405", async () => {
  const { handler } = await setup();
  assertEquals((await handler(new Request("https://fn.local/", { method: "GET" }))).status, 405);
});

Deno.test("missing Authorization gives 401 with no fetches", async () => {
  const { handler, fetches } = await setup();
  assertEquals((await handler(post("{}", {}))).status, 401);
  assertEquals(fetches.length, 0);
});

Deno.test("bad JSON gives 400 with no fetches", async () => {
  const { handler, fetches } = await setup();
  assertEquals((await handler(post("nope"))).status, 400);
  assertEquals(fetches.length, 0);
});

Deno.test("happy path revokes then deletes, forwarding the caller's headers", async () => {
  const { handler, fetches } = await setup();
  const response = await handler(post(JSON.stringify({ appleAuthorizationCode: "SECRET-CODE" })));
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { deleted: true, appleRevoked: true });
  const rpc = fetches.at(-1)!;
  assertEquals(rpc.url, RPC_URL);
  const headers = rpc.init!.headers as Record<string, string>;
  assertEquals(headers.Authorization, "Bearer jwt");
  assertEquals(headers.apikey, "pub-key");
});

Deno.test("an Apple failure still deletes", async () => {
  const { handler, fetches } = await setup({ apple: "fail" });
  const response = await handler(post(JSON.stringify({ appleAuthorizationCode: "C" })));
  assertEquals(await response.json(), { deleted: true, appleRevoked: false });
  assertEquals(fetches.at(-1)!.url, RPC_URL);
});

Deno.test("no code makes no Apple calls", async () => {
  const { handler, fetches } = await setup();
  const response = await handler(post("{}"));
  assertEquals(await response.json(), { deleted: true, appleRevoked: false });
  assertEquals(fetches.map((f) => f.url), [RPC_URL]);
});

Deno.test("RPC failure gives 500", async () => {
  for (const rpcStatus of [401, 500]) {
    const { handler } = await setup({ rpcStatus });
    const response = await handler(post("{}"));
    assertEquals(response.status, 500);
    assertEquals(await response.json(), { deleted: false });
  }
});

Deno.test("apikey falls back to anon key, then publishable keys", async () => {
  const noKey = { Authorization: "Bearer jwt" };
  let setupResult = await setup({ envOverrides: { SUPABASE_ANON_KEY: "anon" } });
  await setupResult.handler(post("{}", noKey));
  assertEquals((setupResult.fetches.at(-1)!.init!.headers as Record<string, string>).apikey, "anon");

  setupResult = await setup({ envOverrides: { SUPABASE_PUBLISHABLE_KEYS: '["pk1"]' } });
  await setupResult.handler(post("{}", noKey));
  assertEquals((setupResult.fetches.at(-1)!.init!.headers as Record<string, string>).apikey, "pk1");

  setupResult = await setup();
  assertEquals((await setupResult.handler(post("{}", noKey))).status, 500);
});

Deno.test("never reads service-role or secret keys", async () => {
  const { handler, envLookups } = await setup();
  await handler(post(JSON.stringify({ appleAuthorizationCode: "C" })));
  assert(!envLookups.includes("SUPABASE_SERVICE_ROLE_KEY"));
  assert(!envLookups.includes("SUPABASE_SECRET_KEYS"));
});

Deno.test("logs never contain the code, tokens or key", async () => {
  const { handler, logs, pemBody } = await setup();
  await handler(post(JSON.stringify({ appleAuthorizationCode: "SECRET-CODE" })));
  const output = logs.join("\n");
  for (const secret of ["SECRET-CODE", "SECRET-REFRESH", "SECRET-ACCESS", "jwt", pemBody.slice(0, 40)]) {
    assert(!output.includes(secret), `log leaked ${secret}`);
  }
});

Deno.test("logs stay clean on failure paths (Apple error echo, RPC failure, thrown fetch)", async () => {
  const forbidden = ["SECRET-CODE", "SECRET-REFRESH", "SECRET-ACCESS", "jwt"];
  const pem = await makePem();
  const env: Record<string, string> = {
    SUPABASE_URL: "https://proj.supabase.co",
    APPLE_TEAM_ID: "TEAM123456",
    APPLE_KEY_ID: "KEY1234567",
    APPLE_CLIENT_ID: "com.wristband.wristband",
    APPLE_PRIVATE_KEY: pem.pem,
  };
  const scenarios: Array<(url: string) => Promise<Response>> = [
    // Apple rejects and echoes secrets in the body.
    (url) =>
      Promise.resolve(
        url.endsWith("/auth/token")
          ? new Response(JSON.stringify({ error: "invalid_grant", error_description: "SECRET-CODE SECRET-REFRESH" }), { status: 400 })
          : new Response(null, { status: 500 }),
      ),
    // Network errors whose message carries secrets.
    () => Promise.reject(new Error("failed for SECRET-CODE SECRET-ACCESS Bearer jwt")),
  ];
  for (const route of scenarios) {
    const logs: string[] = [];
    const handler = makeHandler({
      env: (n) => env[n],
      fetch: ((input: string | URL | Request) => route(String(input))) as typeof fetch,
      now: () => 1_000_000,
      log: (e) => logs.push(JSON.stringify(e)),
    });
    const response = await handler(post(JSON.stringify({ appleAuthorizationCode: "SECRET-CODE" })));
    assertEquals(response.status, 500);
    const output = logs.join("\n");
    assert(output.length > 0);
    for (const secret of [...forbidden, pem.body.slice(0, 40)]) {
      assert(!output.includes(secret), `log leaked ${secret}`);
    }
  }
});
