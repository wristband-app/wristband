// delete-account: best-effort Apple revoke, then delete_my_account() as the caller.
// Uses only the caller's JWT. No service-role or secret key is read.

import { appleConfigFromEnv, revokeAppleToken } from "./apple.ts";

export type HandlerDeps = {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  now: () => number;
  log: (entry: Record<string, unknown>) => void;
};

const MAX_CODE_LENGTH = 2048;

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function publishableKey(env: HandlerDeps["env"], request: Request): string | null {
  const fromRequest = request.headers.get("apikey");
  if (fromRequest) return fromRequest;
  const anonKey = env("SUPABASE_ANON_KEY");
  if (anonKey) return anonKey;
  try {
    const keys = JSON.parse(env("SUPABASE_PUBLISHABLE_KEYS") ?? "");
    const first = Array.isArray(keys) ? keys[0] : Object.values(keys ?? {})[0];
    return typeof first === "string" && first ? first : null;
  } catch {
    return null;
  }
}

export function makeHandler(deps: HandlerDeps): (request: Request) => Promise<Response> {
  return async (request) => {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });

    const authorization = request.headers.get("Authorization");
    if (!authorization || !authorization.startsWith("Bearer ")) {
      return json(401, { error: "unauthorized" });
    }

    let body: unknown;
    try {
      body = await request.json();
    } catch {
      return json(400, { error: "bad_request" });
    }
    const rawCode = (body as { appleAuthorizationCode?: unknown } | null)?.appleAuthorizationCode;
    const code = typeof rawCode === "string" && rawCode.length > 0 && rawCode.length <= MAX_CODE_LENGTH
      ? rawCode
      : null;

    const apple = await revokeAppleToken({
      code,
      config: appleConfigFromEnv(deps.env),
      fetch: deps.fetch,
      nowSeconds: Math.floor(deps.now() / 1000),
    });
    deps.log({
      fn: "delete-account",
      step: "apple",
      revoked: apple.revoked,
      reason: apple.reason,
      status: apple.status,
      appleError: apple.appleError,
    });

    const apikey = publishableKey(deps.env, request);
    if (!apikey) {
      deps.log({ fn: "delete-account", step: "rpc", ok: false, reason: "missing_apikey" });
      return json(500, { deleted: false });
    }

    try {
      const rpcResponse = await deps.fetch(
        `${deps.env("SUPABASE_URL")}/rest/v1/rpc/delete_my_account`,
        {
          method: "POST",
          headers: { Authorization: authorization, apikey, "Content-Type": "application/json" },
          body: "{}",
        },
      );
      await rpcResponse.body?.cancel();
      if (!rpcResponse.ok) {
        deps.log({ fn: "delete-account", step: "rpc", ok: false, status: rpcResponse.status });
        return json(500, { deleted: false });
      }
    } catch {
      deps.log({ fn: "delete-account", step: "rpc", ok: false, reason: "network" });
      return json(500, { deleted: false });
    }

    return json(200, { deleted: true, appleRevoked: apple.revoked });
  };
}
