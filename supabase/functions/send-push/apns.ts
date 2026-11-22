// APNs provider token (ES256 JWT via WebCrypto) and request building. Pure: fetch is injected
// by the handler. Same signing approach as delete-account/apple.ts. Never log tokens or keys.

export type APNsConfig = {
  teamID: string;
  keyID: string;
  privateKeyPEM: string;
  bundleID: string;
};

export function apnsConfigFromEnv(env: (name: string) => string | undefined): APNsConfig | null {
  const teamID = env("APNS_TEAM_ID") ?? env("APPLE_TEAM_ID");
  const keyID = env("APNS_KEY_ID");
  const privateKeyPEM = env("APNS_PRIVATE_KEY");
  const bundleID = env("APNS_BUNDLE_ID") ?? "com.wristband.wristband";
  if (!teamID || !keyID || !privateKeyPEM) return null;
  return { teamID, keyID, privateKeyPEM, bundleID };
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

/** Provider token: valid for up to an hour; Apple rejects refreshing more than every 20 minutes. */
export async function makeProviderToken(config: APNsConfig, nowSeconds: number): Promise<string> {
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToPkcs8(config.privateKeyPEM),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const header = base64url(JSON.stringify({ alg: "ES256", kid: config.keyID }));
  const payload = base64url(JSON.stringify({ iss: config.teamID, iat: nowSeconds }));
  const signingInput = `${header}.${payload}`;
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(signingInput),
  );
  return `${signingInput}.${base64url(new Uint8Array(signature))}`;
}

export function apnsHost(environment: string): string {
  return environment === "production" ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com";
}

export type Alert = { body: string; kind: string; notificationID: string };

export function apnsRequest(
  config: APNsConfig,
  providerToken: string,
  deviceToken: string,
  environment: string,
  alert: Alert,
): { url: string; init: RequestInit } {
  return {
    url: `${apnsHost(environment)}/3/device/${deviceToken}`,
    init: {
      method: "POST",
      headers: {
        authorization: `bearer ${providerToken}`,
        "apns-topic": config.bundleID,
        "apns-push-type": "alert",
        "apns-priority": "10",
        "apns-collapse-id": alert.notificationID.slice(0, 64),
        "content-type": "application/json",
      },
      body: JSON.stringify({
        aps: { alert: { body: alert.body }, sound: "default", "thread-id": "activity" },
        kind: alert.kind,
        notification_id: alert.notificationID,
      }),
    },
  };
}

/** APNs reasons meaning the token will never work again: drop it. */
export function isDeadToken(status: number, reason: string | undefined): boolean {
  return status === 410 || reason === "BadDeviceToken" || reason === "Unregistered" ||
    reason === "DeviceTokenNotForTopic";
}
