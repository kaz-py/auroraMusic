import { HttpError } from "../http";

/**
 * Clerk publishes its signing keys as a JWKS. Keys are cached in module memory
 * and refreshed on a TTL or when an unknown `kid` appears, but never more than
 * once per minute, so a burst of forged tokens cannot hammer Clerk.
 */
interface JwkMeta {
  kid?: string;
  alg?: string;
  use?: string;
}

type SigningJwk = JsonWebKey & JwkMeta;

export interface JwksDocument {
  keys: JsonWebKey[];
}

export type JwksFetcher = (url: string) => Promise<JwksDocument>;

const CACHE_TTL_MS = 10 * 60_000;
const MIN_REFETCH_MS = 60_000;

interface CacheEntry {
  keys: Map<string, JsonWebKey>;
  fetchedAt: number;
}

const cache = new Map<string, CacheEntry>();

async function defaultFetcher(url: string): Promise<JwksDocument> {
  const response = await fetch(url, {
    headers: { Accept: "application/json" },
    signal: AbortSignal.timeout(5_000),
  });
  if (!response.ok) throw new Error("jwks_fetch_failed");
  const body = (await response.json()) as unknown;
  if (
    typeof body !== "object" ||
    body === null ||
    !Array.isArray((body as { keys?: unknown }).keys)
  ) {
    throw new Error("jwks_invalid");
  }
  return body as JwksDocument;
}

let fetcher: JwksFetcher = defaultFetcher;

export function setJwksFetcherForTests(next: JwksFetcher | null): void {
  fetcher = next ?? defaultFetcher;
}

export function resetJwksCacheForTests(): void {
  cache.clear();
  fetcher = defaultFetcher;
}

function usableKey(jwk: SigningJwk): boolean {
  return (
    jwk.kty === "RSA" &&
    typeof jwk.kid === "string" &&
    jwk.kid.length > 0 &&
    (jwk.alg === undefined || jwk.alg === "RS256") &&
    (jwk.use === undefined || jwk.use === "sig")
  );
}

function indexKeys(document: JwksDocument): Map<string, JsonWebKey> {
  const keys = new Map<string, JsonWebKey>();
  for (const raw of document.keys) {
    const jwk = raw as SigningJwk;
    if (usableKey(jwk)) keys.set(jwk.kid as string, jwk);
  }
  return keys;
}

async function load(url: string, now: number): Promise<CacheEntry> {
  let document: JwksDocument;
  try {
    document = await fetcher(url);
  } catch {
    throw new HttpError(401, "unauthorized");
  }
  const entry: CacheEntry = { keys: indexKeys(document), fetchedAt: now };
  cache.set(url, entry);
  return entry;
}

export async function getSigningKey(
  url: string,
  kid: string,
  now: number,
): Promise<JsonWebKey> {
  const cached = cache.get(url);
  if (cached && now - cached.fetchedAt < CACHE_TTL_MS) {
    const key = cached.keys.get(kid);
    if (key) return key;
    if (now - cached.fetchedAt < MIN_REFETCH_MS) {
      throw new HttpError(401, "unauthorized");
    }
  }
  const fresh = await load(url, now);
  const key = fresh.keys.get(kid);
  if (!key) throw new HttpError(401, "unauthorized");
  return key;
}
