import {
  calculateJwkThumbprint,
  exportJWK,
  generateKeyPair,
  importJWK,
  type JWK,
  type JWTPayload,
  SignJWT,
} from "jose";

const CURVES: Record<string, string> = { "P-384": "ES384", "P-256": "ES256" };

export interface PrivateJWK extends JWK {
  d: string;
}

export class Key {
  readonly thumbprint: string;
  readonly algorithm: string;
  readonly publicJWK: JWK;
  readonly #private: CryptoKey;
  readonly #jwk: PrivateJWK;

  private constructor(privateKey: CryptoKey, jwk: PrivateJWK, kid: string) {
    this.#private = privateKey;
    this.algorithm = CURVES[String(jwk.crv)] ?? "ES384";
    this.#jwk = { ...jwk, kid, alg: this.algorithm, use: "sig" };
    this.thumbprint = kid;
    this.publicJWK = Object.freeze({
      kty: jwk.kty,
      crv: jwk.crv,
      x: jwk.x,
      y: jwk.y,
      kid,
      alg: this.algorithm,
      use: "sig",
    });
  }

  static async generate(): Promise<Key> {
    const { privateKey } = await generateKeyPair("ES384", {
      extractable: true,
    });

    return Key.import((await exportJWK(privateKey)) as PrivateJWK);
  }

  static async import(jwk: JWK | string): Promise<Key> {
    const held = (typeof jwk === "string" ? JSON.parse(jwk) : jwk) as JWK;

    if (
      held.kty !== "EC" ||
      !CURVES[String(held.crv)] ||
      typeof held.d !== "string"
    ) {
      throw new Error("masks: a key is a private P-384 or P-256 key");
    }

    const privateKey = (await importJWK(
      { kty: held.kty, crv: held.crv, x: held.x, y: held.y, d: held.d },
      CURVES[String(held.crv)],
    )) as CryptoKey;
    const kid = await calculateJwkThumbprint(
      { kty: held.kty, crv: held.crv, x: held.x, y: held.y },
      "sha256",
    );

    return new Key(
      privateKey,
      { kty: held.kty, crv: held.crv, x: held.x, y: held.y, d: held.d },
      kid,
    );
  }

  toJSON(): PrivateJWK {
    return { ...this.#jwk };
  }

  jwks(): { keys: JWK[] } {
    return { keys: [{ ...this.publicJWK }] };
  }

  async sign(typ: string, claims: JWTPayload, embed: boolean): Promise<string> {
    const header = embed
      ? {
          alg: this.algorithm,
          typ,
          jwk: {
            kty: this.publicJWK.kty,
            crv: this.publicJWK.crv,
            x: this.publicJWK.x,
            y: this.publicJWK.y,
          },
        }
      : { alg: this.algorithm, typ, kid: this.thumbprint };

    return new SignJWT(claims).setProtectedHeader(header).sign(this.#private);
  }
}

export function random(size = 24): string {
  const held = crypto.getRandomValues(new Uint8Array(size));

  return base64url(held);
}

export function base64url(bytes: ArrayBuffer | Uint8Array): string {
  const held = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  let binary = "";

  for (const byte of held) binary += String.fromCharCode(byte);

  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

export function unbase64url(value: string): Uint8Array<ArrayBuffer> {
  if (!/^[A-Za-z0-9_-]*$/.test(value)) throw new Error("not base64url");

  const padded = value.replace(/-/g, "+").replace(/_/g, "/");
  const binary = atob(padded + "=".repeat((4 - (padded.length % 4)) % 4));
  const bytes = new Uint8Array(binary.length);

  for (let index = 0; index < binary.length; index++) {
    bytes[index] = binary.charCodeAt(index);
  }

  return bytes;
}

export function constantEqual(left: string, right: string): boolean {
  const a = new TextEncoder().encode(left);
  const b = new TextEncoder().encode(right);
  let differs = a.length ^ b.length;

  for (let index = 0; index < Math.max(a.length, b.length); index++) {
    differs |= (a[index] ?? 0) ^ (b[index] ?? 0);
  }

  return differs === 0 && left !== "";
}
