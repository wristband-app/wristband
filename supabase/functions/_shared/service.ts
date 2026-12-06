// Service-role helpers shared by the cron-driven edge functions (harvest-events, artist-photos).

export function serviceKey(env: (name: string) => string | undefined): string | null {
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

export function restHeaders(key: string, extra: Record<string, string> = {}): Record<string, string> {
  const headers: Record<string, string> = { apikey: key, "Content-Type": "application/json", ...extra };
  if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;
  return headers;
}

export async function sameSecret(a: string, b: string): Promise<boolean> {
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));
  const [x, y] = await Promise.all([digest(a), digest(b)]);
  let difference = 0;
  for (let i = 0; i < x.length; i++) difference |= x[i] ^ y[i];
  return difference === 0;
}

export function publishableKey(env: (name: string) => string | undefined, request: Request): string | null {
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
