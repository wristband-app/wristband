// Apple client secret (ES256 via WebCrypto) and the best-effort token revoke (TN3194).
// Pure helpers: no Deno.env reads, fetch is injected. Never log or return tokens.

export type AppleConfig = {
  teamID: string;
  keyID: string;
  clientID: string;
  privateKeyPEM: string;
};

export type RevokeResult = {
  revoked: boolean;
  reason: string;
  status?: number;
  appleError?: string;
};

const APPLE_AUDIENCE = "https://appleid.apple.com";
const TOKEN_URL = "https://appleid.apple.com/auth/token";
const REVOKE_URL = "https://appleid.apple.com/auth/revoke";
const CALL_TIMEOUT_MS = 8000;

export function appleConfigFromEnv(
  env: (name: string) => string | undefined,
): AppleConfig | null {
  const teamID = env("APPLE_TEAM_ID");
  const keyID = env("APPLE_KEY_ID");
  const clientID = env("APPLE_CLIENT_ID");
  const privateKeyPEM = env("APPLE_PRIVATE_KEY");
  if (!teamID || !keyID || !clientID || !privateKeyPEM) return null;
  return { teamID, keyID, clientID, privateKeyPEM };
}

export function base64url(bytes: Uint8Array | string): string {
  const data = typeof bytes === "string" ? new TextEncoder().encode(bytes) : bytes;
  let binary = "";
  for (const byte of data) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

export function pemToPkcs8(pem: string): Uint8Array<ArrayBuffer> {
  const body = pem
    .replaceAll("\\n", "\n")
    .replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(body);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

export function clientSecretClaims(config: AppleConfig, nowSeconds: number) {
  return {
    iss: config.teamID,
    iat: nowSeconds,
    exp: nowSeconds + 300,
    aud: APPLE_AUDIENCE,
    sub: config.clientID,
  };
}

export async function makeClientSecret(config: AppleConfig, nowSeconds: number): Promise<string> {
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToPkcs8(config.privateKeyPEM),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const header = base64url(JSON.stringify({ alg: "ES256", kid: config.keyID }));
  const payload = base64url(JSON.stringify(clientSecretClaims(config, nowSeconds)));
  const signingInput = `${header}.${payload}`;
  // WebCrypto returns r||s (64 bytes), which is already the JWS ES256 format.
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(signingInput),
  );
  return `${signingInput}.${base64url(new Uint8Array(signature))}`;
}

export function tokenForm(clientID: string, secret: string, code: string): URLSearchParams {
  return new URLSearchParams({
    client_id: clientID,
    client_secret: secret,
    code,
    grant_type: "authorization_code",
  });
}

export function revokeForm(
  clientID: string,
  secret: string,
  token: string,
  hint: string,
): URLSearchParams {
  return new URLSearchParams({
    client_id: clientID,
    client_secret: secret,
    token,
    token_type_hint: hint,
  });
}

function postForm(fetchFn: typeof fetch, url: string, form: URLSearchParams): Promise<Response> {
  return fetchFn(url, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form,
    signal: AbortSignal.timeout(CALL_TIMEOUT_MS),
  });
}

/** Never throws. Returns why the revoke did or didn't happen. */
export async function revokeAppleToken(args: {
  code: string | null;
  config: AppleConfig | null;
  fetch: typeof fetch;
  nowSeconds: number;
}): Promise<RevokeResult> {
  const { code, config, fetch: fetchFn, nowSeconds } = args;
  if (!code) return { revoked: false, reason: "no_code" };
  if (!config) return { revoked: false, reason: "missing_config" };

  let secret: string;
  try {
    secret = await makeClientSecret(config, nowSeconds);
  } catch {
    return { revoked: false, reason: "bad_key" };
  }

  try {
    const tokenResponse = await postForm(fetchFn, TOKEN_URL, tokenForm(config.clientID, secret, code));
    const tokenBody = await tokenResponse.json().catch(() => ({}));
    if (!tokenResponse.ok) {
      return {
        revoked: false,
        reason: "token_failed",
        status: tokenResponse.status,
        appleError: typeof tokenBody?.error === "string" ? tokenBody.error : undefined,
      };
    }

    const [token, hint] = tokenBody?.refresh_token
      ? [String(tokenBody.refresh_token), "refresh_token"]
      : tokenBody?.access_token
      ? [String(tokenBody.access_token), "access_token"]
      : [null, ""];
    if (!token) return { revoked: false, reason: "no_token" };

    const revokeResponse = await postForm(
      fetchFn,
      REVOKE_URL,
      revokeForm(config.clientID, secret, token, hint),
    );
    await revokeResponse.body?.cancel();
    if (!revokeResponse.ok) {
      return { revoked: false, reason: "revoke_failed", status: revokeResponse.status };
    }
    return { revoked: true, reason: "revoked" };
  } catch {
    return { revoked: false, reason: "network" };
  }
}
