import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  type AppleConfig,
  base64url,
  clientSecretClaims,
  makeClientSecret,
  pemToPkcs8,
  revokeAppleToken,
} from "./apple.ts";

async function makePair() {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  let binary = "";
  for (const byte of der) binary += String.fromCharCode(byte);
  const lines = btoa(binary).match(/.{1,64}/g)!.join("\n");
  const pem = `-----BEGIN PRIVATE KEY-----\n${lines}\n-----END PRIVATE KEY-----\n`;
  return { pair, der, pem };
}

const baseConfig = (pem: string): AppleConfig => ({
  teamID: "TEAM123456",
  keyID: "KEY1234567",
  clientID: "com.wristband.wristband",
  privateKeyPEM: pem,
});

Deno.test("base64url has no padding and uses - and _", () => {
  assertEquals(base64url(new Uint8Array([251, 255, 254])), "-__-");
  assertEquals(base64url("a"), "YQ");
});

Deno.test("pemToPkcs8 handles real newlines, literal \\n and CRLF", async () => {
  const { der, pem } = await makePair();
  assertEquals(pemToPkcs8(pem), der);
  assertEquals(pemToPkcs8(pem.replaceAll("\n", "\\n")), der);
  assertEquals(pemToPkcs8(pem.replaceAll("\n", "\r\n")), der);
});

Deno.test("claims shape", () => {
  const claims = clientSecretClaims(baseConfig(""), 1000);
  assertEquals(claims, {
    iss: "TEAM123456",
    iat: 1000,
    exp: 1300,
    aud: "https://appleid.apple.com",
    sub: "com.wristband.wristband",
  });
});

Deno.test("client secret verifies with the public key", async () => {
  const { pair, pem } = await makePair();
  const secret = await makeClientSecret(baseConfig(pem), 1000);
  const [header, payload, signature] = secret.split(".");
  const decode = (part: string) => Uint8Array.from(atob(part.replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0));
  assertEquals(JSON.parse(new TextDecoder().decode(decode(header))), { alg: "ES256", kid: "KEY1234567" });
  assertEquals(JSON.parse(new TextDecoder().decode(decode(payload))).exp, 1300);
  const valid = await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    pair.publicKey,
    decode(signature),
    new TextEncoder().encode(`${header}.${payload}`),
  );
  assert(valid);
});

type Call = { url: string; form: URLSearchParams };
function fakeFetch(responses: Array<Response | Error>) {
  const calls: Call[] = [];
  const fetchFn = ((input: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: String(input), form: new URLSearchParams(String(init?.body)) });
    const next = responses.shift()!;
    return next instanceof Error ? Promise.reject(next) : Promise.resolve(next);
  }) as typeof fetch;
  return { calls, fetchFn };
}
const jsonResponse = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.test("happy path revokes the refresh token", async () => {
  const { pem } = await makePair();
  const { calls, fetchFn } = fakeFetch([
    jsonResponse(200, { refresh_token: "R", access_token: "A" }),
    new Response("", { status: 200 }),
  ]);
  const result = await revokeAppleToken({ code: "C", config: baseConfig(pem), fetch: fetchFn, nowSeconds: 1000 });
  assertEquals(result, { revoked: true, reason: "revoked" });
  assertEquals(calls.map((c) => c.url), ["https://appleid.apple.com/auth/token", "https://appleid.apple.com/auth/revoke"]);
  assertEquals(calls[0].form.get("grant_type"), "authorization_code");
  assertEquals(calls[0].form.get("code"), "C");
  assertEquals(calls[0].form.get("client_id"), "com.wristband.wristband");
  assertEquals(calls[1].form.get("token"), "R");
  assertEquals(calls[1].form.get("token_type_hint"), "refresh_token");
});

Deno.test("token failure skips the revoke", async () => {
  const { pem } = await makePair();
  const { calls, fetchFn } = fakeFetch([jsonResponse(400, { error: "invalid_grant" })]);
  const result = await revokeAppleToken({ code: "C", config: baseConfig(pem), fetch: fetchFn, nowSeconds: 1000 });
  assertEquals(result, { revoked: false, reason: "token_failed", status: 400, appleError: "invalid_grant" });
  assertEquals(calls.length, 1);
});

Deno.test("revoke failure is reported", async () => {
  const { pem } = await makePair();
  const { fetchFn } = fakeFetch([jsonResponse(200, { refresh_token: "R" }), new Response("", { status: 500 })]);
  const result = await revokeAppleToken({ code: "C", config: baseConfig(pem), fetch: fetchFn, nowSeconds: 1000 });
  assertEquals(result, { revoked: false, reason: "revoke_failed", status: 500 });
});

Deno.test("a thrown fetch gives network", async () => {
  const { pem } = await makePair();
  const { fetchFn } = fakeFetch([new Error("offline")]);
  const result = await revokeAppleToken({ code: "C", config: baseConfig(pem), fetch: fetchFn, nowSeconds: 1000 });
  assertEquals(result.reason, "network");
});

Deno.test("no code or no config makes no calls", async () => {
  const { pem } = await makePair();
  const { calls, fetchFn } = fakeFetch([]);
  assertEquals((await revokeAppleToken({ code: null, config: baseConfig(pem), fetch: fetchFn, nowSeconds: 1 })).reason, "no_code");
  assertEquals((await revokeAppleToken({ code: "C", config: null, fetch: fetchFn, nowSeconds: 1 })).reason, "missing_config");
  assertEquals(calls.length, 0);
});

Deno.test("a bad key gives bad_key without calls", async () => {
  const { calls, fetchFn } = fakeFetch([]);
  const result = await revokeAppleToken({ code: "C", config: baseConfig("not a key"), fetch: fetchFn, nowSeconds: 1 });
  assertEquals(result.reason, "bad_key");
  assertEquals(calls.length, 0);
});

Deno.test("only an access token uses the access_token hint", async () => {
  const { pem } = await makePair();
  const { calls, fetchFn } = fakeFetch([jsonResponse(200, { access_token: "A" }), new Response("", { status: 200 })]);
  await revokeAppleToken({ code: "C", config: baseConfig(pem), fetch: fetchFn, nowSeconds: 1000 });
  assertEquals(calls[1].form.get("token"), "A");
  assertEquals(calls[1].form.get("token_type_hint"), "access_token");
});
