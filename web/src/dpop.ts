import { encode, random } from "./pkce.js";

export interface DpopKey {
  privateKey: CryptoKey;
  jwk: JsonWebKey;
}

export async function createDpopKey(): Promise<DpopKey> {
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-384" },
    false,
    ["sign", "verify"],
  );
  const exported = await crypto.subtle.exportKey("jwk", pair.publicKey);

  return {
    privateKey: pair.privateKey,
    jwk: { kty: exported.kty, crv: exported.crv, x: exported.x, y: exported.y },
  };
}

const text = (value: unknown) =>
  encode(new TextEncoder().encode(JSON.stringify(value)).buffer as ArrayBuffer);

export async function dpopProof(
  key: DpopKey,
  method: string,
  url: string,
  accessToken?: string,
): Promise<string> {
  const target = new URL(url);
  const older = key.jwk.crv === "P-256";
  const header = {
    typ: "dpop+jwt",
    alg: older ? "ES256" : "ES384",
    jwk: key.jwk,
  };
  const payload: Record<string, unknown> = {
    jti: random(32),
    htm: method.toUpperCase(),
    htu: `${target.origin}${target.pathname}`,
    iat: Math.floor(Date.now() / 1000),
  };

  if (accessToken) {
    payload.ath = encode(
      await crypto.subtle.digest(
        "SHA-256",
        new TextEncoder().encode(accessToken),
      ),
    );
  }

  const signing = `${text(header)}.${text(payload)}`;
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: older ? "SHA-256" : "SHA-384" },
    key.privateKey,
    new TextEncoder().encode(signing),
  );

  return `${signing}.${encode(signature)}`;
}

const DATABASE = "masks";
const SHELF = "keys";
const HELD = "dpop";

let database: Promise<IDBDatabase> | undefined;

function opened(): Promise<IDBDatabase> {
  database ??= new Promise<IDBDatabase>((resolve, reject) => {
    const request = indexedDB.open(DATABASE, 1);

    request.onupgradeneeded = () => request.result.createObjectStore(SHELF);
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  }).catch((failure) => {
    database = undefined;
    throw failure;
  });

  return database;
}

function answered<T>(request: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

export async function heldDpopKey(): Promise<DpopKey> {
  try {
    const shelf = await opened();
    const found = (await answered(
      shelf.transaction(SHELF).objectStore(SHELF).get(HELD),
    )) as DpopKey | undefined;

    if (found) return found;

    const made = await createDpopKey();

    await answered(
      shelf.transaction(SHELF, "readwrite").objectStore(SHELF).put(made, HELD),
    );

    return made;
  } catch {
    return createDpopKey();
  }
}

export async function forgetDpopKey(): Promise<void> {
  try {
    const shelf = await opened();

    await answered(
      shelf.transaction(SHELF, "readwrite").objectStore(SHELF).delete(HELD),
    );
  } catch {}
}
