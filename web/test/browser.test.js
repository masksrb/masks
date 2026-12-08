import assert from "node:assert/strict";
import { createHash, createSign, generateKeyPairSync } from "node:crypto";
import { test } from "node:test";
import { createBrowserClient } from "../dist/browser.js";
import { hasCode, MasksError, Refused } from "../dist/index.js";
import { clientMetadata } from "../dist/metadata.js";
import { challenge, encode, random } from "../dist/pkce.js";
import { masks } from "../dist/vite.js";

const ISSUER = "https://demo.auth.test";
const KID = "test-key";
const KEY = generateKeyPairSync("rsa", { modulusLength: 2048 });

function keys(overrides = {}) {
  return {
    keys: [
      {
        ...KEY.publicKey.export({ format: "jwk" }),
        kid: KID,
        use: "sig",
        alg: "RS256",
        ...overrides,
      },
    ],
  };
}

function b64(value) {
  return Buffer.from(value).toString("base64url");
}

function mint(claims = {}, { kid = KID, alg = "RS256", typ = "JWT" } = {}) {
  const now = Math.floor(Date.now() / 1000);
  const header = b64(JSON.stringify({ alg, typ, kid }));
  const payload = b64(
    JSON.stringify({
      iss: ISSUER,
      sub: "actor-1",
      aud: "app-1",
      iat: now,
      exp: now + 3600,
      ...claims,
    }),
  );

  const signature = createSign("RSA-SHA256")
    .update(`${header}.${payload}`)
    .sign(KEY.privateKey)
    .toString("base64url");

  return `${header}.${payload}.${signature}`;
}

function memory() {
  const held = new Map();

  return {
    getItem: (key) => (held.has(key) ? held.get(key) : null),
    setItem: (key, value) => held.set(key, String(value)),
    removeItem: (key) => held.delete(key),
  };
}

function discovery(overrides = {}) {
  return {
    issuer: ISSUER,
    authorization_endpoint: `${ISSUER}/authorize`,
    token_endpoint: `${ISSUER}/token`,
    jwks_uri: `${ISSUER}/.well-known/jwks.json`,
    tenant: { uuid: "t-1", subdomain: "demo", name: "Demo" },
    ...overrides,
  };
}

function server({
  document = discovery(),
  token = {},
  status = 200,
  jwks = keys(),
} = {}) {
  const calls = [];
  const held = { token, status, jwks };

  const answer = (body, code = 200) =>
    new Response(JSON.stringify(body), {
      status: code,
      headers: { "content-type": "application/json" },
    });

  const fetch = async (url, init = {}) => {
    const target = String(url);
    calls.push({ url: target, init });

    if (target.includes("openid-configuration")) return answer(document);
    if (target.includes("jwks")) return answer(held.jwks);
    if (target.includes("/revoke")) return new Response(null, { status: 200 });

    return answer(held.token, held.status);
  };

  return { fetch, calls, held };
}

function client(options = {}) {
  const store = options.storage ?? memory();
  const upstream = options.server ?? server();

  return {
    store,
    upstream,
    subject: createBrowserClient({
      issuer: ISSUER,
      clientId: "app-1",
      redirectUri: "https://app.test/callback",
      scope: "openid profile xixo:catalog:read",
      resource: "https://app.test/mcp",
      fetch: upstream.fetch,
      storage: store,
      ...options.client,
    }),
  };
}

const GRANTED = {
  access_token: "at-1",
  refresh_token: "rt-1",
  token_type: "Bearer",
  scope: "openid profile xixo:catalog:read",
  expires_in: 3600,
};

async function landing(
  subject,
  store,
  upstream,
  { granted = {}, claims = {}, minted } = {},
) {
  await subject.authorizeUrl({ returnTo: "/" });

  const waiting = JSON.parse(store.getItem("masks:pending"));
  const token = { ...GRANTED, ...granted };

  if (minted !== null) {
    token.id_token = minted ?? mint({ nonce: waiting.nonce, ...claims });
  }

  upstream.held.token = token;

  return waiting;
}

test("the challenge is a real S256 of the verifier", async () => {
  const verifier = random();
  const expected = encode(createHash("sha256").update(verifier).digest());

  assert.equal(await challenge(verifier), expected);
});

test("a verifier is url-safe and long enough to matter", () => {
  const verifier = random();

  assert.equal(verifier.length, 64);
  assert.match(verifier, /^[A-Za-z0-9\-._~]+$/);
});

test("the authorize url carries pkce, the resource, and a stored state", async () => {
  const { subject, store } = client();

  const url = new URL(await subject.authorizeUrl({ returnTo: "/catalog" }));
  const waiting = JSON.parse(store.getItem("masks:pending"));

  assert.equal(url.origin + url.pathname, `${ISSUER}/authorize`);
  assert.equal(url.searchParams.get("response_type"), "code");
  assert.equal(url.searchParams.get("client_id"), "app-1");
  assert.equal(url.searchParams.get("code_challenge_method"), "S256");
  assert.equal(
    url.searchParams.get("scope"),
    "openid profile xixo:catalog:read",
  );
  assert.deepEqual(url.searchParams.getAll("resource"), [
    "https://app.test/mcp",
  ]);
  assert.equal(url.searchParams.get("state"), waiting.state);
  assert.equal(url.searchParams.get("nonce"), waiting.nonce);
  assert.equal(
    url.searchParams.get("code_challenge"),
    await challenge(waiting.verifier),
  );
  assert.equal(waiting.returnTo, "/catalog");
});

test("the verifier is never put in the authorize url", async () => {
  const { subject, store } = client();

  const url = await subject.authorizeUrl({ returnTo: "/" });
  const { verifier } = JSON.parse(store.getItem("masks:pending"));

  assert.ok(!url.includes(verifier));
});

test("a callback exchanges the code and returns where to go back to", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/xixo/7" });
  const waiting = JSON.parse(store.getItem("masks:pending"));
  upstream.held.token = {
    ...GRANTED,
    id_token: mint({ nonce: waiting.nonce }),
  };

  const { tokens, identity, returnTo } = await subject.callback(
    `https://app.test/callback?code=abc&state=${waiting.state}`,
  );

  assert.equal(tokens.access_token, "at-1");
  assert.equal(identity.sub, "actor-1");
  assert.equal(returnTo, "/xixo/7");
  assert.equal(subject.accessToken(), "at-1");
  assert.equal(subject.authorization(), "Bearer at-1");
  assert.equal(subject.expired(), false);

  const posted = new URLSearchParams(
    upstream.calls.findLast((c) => c.url.endsWith("/token")).init.body,
  );
  assert.equal(posted.get("grant_type"), "authorization_code");
  assert.equal(posted.get("code"), "abc");
  assert.equal(posted.get("code_verifier").length, 64);
  assert.equal(posted.get("resource"), "https://app.test/mcp");
});

test("a mismatched state is refused", async () => {
  const { subject } = client({ server: server() });

  await subject.authorizeUrl({ returnTo: "/" });

  await assert.rejects(
    () => subject.callback("https://app.test/callback?code=abc&state=forged"),
    (error) => error.code === "invalid_state",
  );
});

test("a callback with nothing in flight is refused", async () => {
  const { subject } = client();

  await assert.rejects(
    () => subject.callback("https://app.test/callback?code=abc&state=any"),
    (error) => error.code === "invalid_request",
  );
});

test("the pending record is cleared even when the callback fails", async () => {
  const { subject, store } = client();

  await subject.authorizeUrl({ returnTo: "/" });
  await subject
    .callback("https://app.test/callback?code=a&state=forged")
    .catch(() => {});

  assert.equal(store.getItem("masks:pending"), null);
  assert.equal(subject.pending(), false);
});

test("an error on the callback is surfaced as the issuer named it", async () => {
  const { subject } = client();

  await subject.authorizeUrl({ returnTo: "/" });

  await assert.rejects(
    () =>
      subject.callback(
        "https://app.test/callback?error=access_denied&error_description=declined",
      ),
    (error) =>
      error.code === "access_denied" && error.description === "declined",
  );
});

test("a discovery document naming another issuer is refused", async () => {
  const { subject } = client({
    server: server({
      document: discovery({ issuer: "https://elsewhere.test" }),
    }),
  });

  await assert.rejects(
    () => subject.discover(),
    (error) => error.code === "invalid_issuer",
  );
});

test("discovery is fetched once and held", async () => {
  const upstream = server();
  const { subject } = client({ server: upstream });

  await subject.discover();
  await subject.discover();
  await subject.authorizeUrl({ returnTo: "/" });

  const fetched = upstream.calls.filter((c) => c.url.includes(".well-known"));
  assert.equal(fetched.length, 1);
});

test("a token endpoint error becomes a MasksError", async () => {
  const { subject, store } = client({
    server: server({
      status: 400,
      token: { error: "invalid_grant", error_description: "that code expired" },
    }),
  });

  await subject.authorizeUrl({ returnTo: "/" });
  const { state } = JSON.parse(store.getItem("masks:pending"));

  await assert.rejects(
    () => subject.callback(`https://app.test/callback?code=a&state=${state}`),
    (error) =>
      error.code === "invalid_grant" &&
      error.description === "that code expired",
  );
});

test("refresh sends the refresh token and the resource", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  await subject.refresh();

  const posted = new URLSearchParams(upstream.calls.at(-1).init.body);
  assert.equal(posted.get("grant_type"), "refresh_token");
  assert.equal(posted.get("refresh_token"), "rt-1");
  assert.equal(posted.get("resource"), "https://app.test/mcp");
});

test("refresh without a token held is refused rather than sent", async () => {
  const upstream = server();
  const { subject } = client({ server: upstream });

  await assert.rejects(
    () => subject.refresh(),
    (error) => error.code === "invalid_grant",
  );
  assert.equal(upstream.calls.length, 0);
});

test("two refreshes at once send the refresh token once", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);
  upstream.held.token = {
    ...GRANTED,
    access_token: "at-2",
    refresh_token: "rt-2",
  };
  const before = upstream.calls.length;

  const [first, second] = await Promise.all([
    subject.refresh(),
    subject.refresh(),
  ]);

  assert.equal(upstream.calls.length - before, 1);
  assert.equal(first, second);
  assert.equal(subject.tokens().refresh_token, "rt-2");
});

test("a refresh that returns no refresh token keeps the one held", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);
  upstream.held.token = {
    ...GRANTED,
    access_token: "at-2",
    refresh_token: undefined,
  };

  await subject.refresh();

  assert.equal(subject.tokens().refresh_token, "rt-1");
});

test("freshAccessToken refreshes only once the token is close to expiring", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);
  upstream.held.token = {
    ...GRANTED,
    access_token: "at-2",
    refresh_token: "rt-2",
  };
  const before = upstream.calls.length;

  assert.equal(await subject.freshAccessToken(), "at-1");
  assert.equal(upstream.calls.length, before);

  assert.equal(await subject.freshAccessToken(3600), "at-2");
  assert.equal(upstream.calls.length, before + 1);
});

test("logout revokes the refresh token", async () => {
  const upstream = server({
    document: discovery({ revocation_endpoint: `${ISSUER}/revoke` }),
  });
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  await subject.logout();

  const revoked = upstream.calls.at(-1);
  assert.equal(revoked.url, `${ISSUER}/revoke`);
  const posted = new URLSearchParams(revoked.init.body);
  assert.equal(posted.get("token"), "rt-1");
  assert.equal(posted.get("token_type_hint"), "refresh_token");
  assert.equal(posted.get("client_id"), "app-1");
});

test("a refresh answered after logout does not sign the client back in", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  const pending = subject.refresh();
  await subject.logout();

  await assert.rejects(pending, (error) => error.code === "invalid_grant");
  assert.equal(subject.accessToken(), null);
});

test("logout everywhere sends the browser to the issuer's end session endpoint", async () => {
  const upstream = server({
    document: discovery({ end_session_endpoint: `${ISSUER}/logout` }),
  });
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);
  const idToken = subject.tokens().id_token;

  const assigned = [];
  globalThis.window = { location: { assign: (url) => assigned.push(url) } };

  try {
    await subject.logout({
      everywhere: true,
      postLogoutRedirectUri: "https://app.test/",
    });
  } finally {
    delete globalThis.window;
  }

  const target = new URL(assigned[0]);
  assert.equal(target.origin + target.pathname, `${ISSUER}/logout`);
  assert.equal(target.searchParams.get("client_id"), "app-1");
  assert.equal(target.searchParams.get("id_token_hint"), idToken);
  assert.equal(
    target.searchParams.get("post_logout_redirect_uri"),
    "https://app.test/",
  );
});

test("logout drops the token and anything in flight", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  subject.logout();

  assert.equal(subject.identity(), null);
  assert.equal(subject.accessToken(), null);
  assert.equal(subject.authorization(), null);
  assert.equal(subject.expired(), true);
  assert.equal(store.getItem("masks:pending"), null);
});

test("an expiring token reports expired inside the leeway", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream, {
    granted: { expires_in: 20 },
  });
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  assert.equal(subject.expired(30), true);
  assert.equal(subject.expired(0), false);
});

test("an id token carrying another request's nonce is refused", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream, {
    minted: mint({ nonce: "somebody-else" }),
  });

  await assert.rejects(
    () => subject.callback(`https://app.test/callback?code=a&state=${state}`),
    (error) => error.code === "invalid_token",
  );
  assert.equal(subject.accessToken(), null);
  assert.equal(subject.identity(), null);
});

test("an id token carrying no nonce at all is refused", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream, {
    minted: mint(),
  });

  await assert.rejects(
    () => subject.callback(`https://app.test/callback?code=a&state=${state}`),
    (error) => error.code === "invalid_token",
  );
});

test("an access token handed back as the id token is refused", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const waiting = await landing(subject, store, upstream, { minted: null });
  upstream.held.token.id_token = mint(
    { nonce: waiting.nonce },
    { typ: "at+jwt" },
  );

  await assert.rejects(
    () =>
      subject.callback(
        `https://app.test/callback?code=a&state=${waiting.state}`,
      ),
    (error) => error.code === "invalid_token",
  );
  assert.equal(subject.accessToken(), null);
});

test("a token response with no id token is refused when openid was asked for", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream, { minted: null });

  await assert.rejects(
    () => subject.callback(`https://app.test/callback?code=a&state=${state}`),
    (error) => error.code === "invalid_token",
  );
  assert.equal(subject.accessToken(), null);
});

test("an id token signed by a key the issuer does not publish is refused", async () => {
  const upstream = server({ jwks: keys({ kid: "some-other-key" }) });
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);

  await assert.rejects(
    () => subject.callback(`https://app.test/callback?code=a&state=${state}`),
    (error) => error.code === "invalid_token",
  );
});

test("a key the issuer rotated in is found past a cached key set", async () => {
  const upstream = server();
  const cached = keys({ kid: "retired-key" });
  const fetch = upstream.fetch;
  upstream.fetch = async (url, init = {}) =>
    String(url).includes("jwks") && init.cache !== "no-cache"
      ? new Response(JSON.stringify(cached), { status: 200 })
      : fetch(url, init);
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);

  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  assert.equal(subject.accessToken(), GRANTED.access_token);
});

test("an id token whose payload was edited after signing is refused", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/" });
  const waiting = JSON.parse(store.getItem("masks:pending"));
  const [header, , signature] = mint({ nonce: waiting.nonce }).split(".");
  const forged = Buffer.from(
    JSON.stringify({
      iss: ISSUER,
      sub: "somebody-else",
      aud: "app-1",
      nonce: waiting.nonce,
      exp: Math.floor(Date.now() / 1000) + 3600,
    }),
  ).toString("base64url");

  upstream.held.token = {
    ...GRANTED,
    id_token: `${header}.${forged}.${signature}`,
  };

  await assert.rejects(
    () =>
      subject.callback(
        `https://app.test/callback?code=a&state=${waiting.state}`,
      ),
    (error) => error.code === "invalid_token",
  );
});

test("an id token issued for another client is refused", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/" });
  const waiting = JSON.parse(store.getItem("masks:pending"));

  upstream.held.token = {
    ...GRANTED,
    id_token: mint({ nonce: waiting.nonce, aud: "some-other-app" }),
  };

  await assert.rejects(
    () =>
      subject.callback(
        `https://app.test/callback?code=a&state=${waiting.state}`,
      ),
    (error) => error.code === "invalid_token",
  );
});

test("an expired id token is refused", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/" });
  const waiting = JSON.parse(store.getItem("masks:pending"));

  upstream.held.token = {
    ...GRANTED,
    id_token: mint({
      nonce: waiting.nonce,
      exp: Math.floor(Date.now() / 1000) - 3600,
    }),
  };

  await assert.rejects(
    () =>
      subject.callback(
        `https://app.test/callback?code=a&state=${waiting.state}`,
      ),
    (error) => error.code === "invalid_token",
  );
});

test("a client that asks for no id token sends no nonce and checks none", async () => {
  const upstream = server();
  const { subject, store } = client({
    server: upstream,
    client: { scope: "xixo:catalog:read" },
  });

  const url = new URL(await subject.authorizeUrl({ returnTo: "/" }));
  const waiting = JSON.parse(store.getItem("masks:pending"));

  assert.equal(url.searchParams.get("nonce"), null);
  assert.equal(waiting.nonce, "");

  upstream.held.token = { ...GRANTED, scope: "xixo:catalog:read" };

  const { identity } = await subject.callback(
    `https://app.test/callback?code=a&state=${waiting.state}`,
  );

  assert.equal(identity, null);
  assert.equal(subject.accessToken(), "at-1");
});

const ACME = { id: "org-1", key: "acme", name: "Acme", role: "owner" };

test("naming an organization sends it and leaves the scope as the app set it", async () => {
  const { subject } = client({ client: { organization: "acme" } });

  const url = new URL(await subject.authorizeUrl({ returnTo: "/" }));

  assert.equal(url.searchParams.get("organization"), "acme");
  assert.equal(
    url.searchParams.get("scope"),
    "openid profile xixo:catalog:read",
  );

  const other = new URL(
    await subject.authorizeUrl({ returnTo: "/", organization: "globex" }),
  );

  assert.equal(other.searchParams.get("organization"), "globex");
});

test("with no organization named, no parameter is sent", async () => {
  const { subject } = client();

  const url = new URL(await subject.authorizeUrl({ returnTo: "/" }));

  assert.equal(url.searchParams.get("organization"), null);
  assert.equal(
    url.searchParams.get("scope"),
    "openid profile xixo:catalog:read",
  );
});

test("the organization comes from the id token", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/", organization: "acme" });
  const waiting = JSON.parse(store.getItem("masks:pending"));
  upstream.held.token = {
    ...GRANTED,
    id_token: mint({ nonce: waiting.nonce, org: ACME }),
  };

  const { identity } = await subject.callback(
    `https://app.test/callback?code=abc&state=${waiting.state}`,
  );

  assert.deepEqual(identity.org, ACME);
  assert.deepEqual(subject.organization(), ACME);
});

test("an id token naming another organization than the one asked for is refused", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/", organization: "globex" });
  const waiting = JSON.parse(store.getItem("masks:pending"));
  upstream.held.token = {
    ...GRANTED,
    id_token: mint({ nonce: waiting.nonce, org: ACME }),
  };

  await assert.rejects(
    () =>
      subject.callback(
        `https://app.test/callback?code=abc&state=${waiting.state}`,
      ),
    (error) => error.code === "invalid_token",
  );
  assert.equal(subject.organization(), null);
  assert.equal(subject.accessToken(), null);
});

test("an id token with no organization claim is fine when the app did not ask for the scope", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/", organization: "acme" });
  const waiting = JSON.parse(store.getItem("masks:pending"));
  upstream.held.token = {
    ...GRANTED,
    id_token: mint({ nonce: waiting.nonce }),
  };

  await subject.callback(
    `https://app.test/callback?code=abc&state=${waiting.state}`,
  );

  assert.equal(subject.organization(), null);
  assert.equal(subject.accessToken(), "at-1");
});

test("switching organization sends the browser to authorize naming the other one", async () => {
  const { subject } = client({ client: { organization: "acme" } });
  const assigned = [];
  const held = globalThis.window;
  globalThis.window = { location: { assign: (url) => assigned.push(url) } };

  await subject.switchOrganization("globex", { returnTo: "/" });

  globalThis.window = held;

  const url = new URL(assigned[0]);

  assert.equal(url.searchParams.get("organization"), "globex");
});

test("the organizations a token lists are known until signing out", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/" });
  const waiting = JSON.parse(store.getItem("masks:pending"));
  upstream.held.token = {
    ...GRANTED,
    id_token: mint({ nonce: waiting.nonce, org: ACME, orgs: [ACME] }),
  };

  await subject.callback(
    `https://app.test/callback?code=abc&state=${waiting.state}`,
  );

  assert.deepEqual(subject.organizations(), [ACME]);

  subject.logout();

  assert.deepEqual(subject.organizations(), []);
});

function decoded(jwt) {
  const [header, payload] = jwt
    .split(".")
    .slice(0, 2)
    .map((part) => JSON.parse(Buffer.from(part, "base64url").toString()));

  return { header, payload };
}

async function verified(jwt) {
  const { header } = decoded(jwt);
  const [h, p, signature] = jwt.split(".");
  const key = await crypto.subtle.importKey(
    "jwk",
    header.jwk,
    { name: "ECDSA", namedCurve: header.jwk.crv },
    false,
    ["verify"],
  );

  return crypto.subtle.verify(
    { name: "ECDSA", hash: header.alg === "ES384" ? "SHA-384" : "SHA-256" },
    key,
    Buffer.from(signature, "base64url"),
    new TextEncoder().encode(`${h}.${p}`),
  );
}

test("an error from the issuer arrives as its own kind", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  await subject.authorizeUrl({ returnTo: "/" });

  await assert.rejects(
    () =>
      subject.callback(
        "https://app.test/callback?error=login_required&state=x",
      ),
    (error) =>
      error instanceof Refused &&
      error instanceof MasksError &&
      error.code === "login_required",
  );

  const { state } = await landing(subject, store, upstream);
  upstream.held.token = {
    error: "invalid_grant",
    error_description: "that code expired",
  };
  upstream.held.status = 400;

  await assert.rejects(
    () => subject.callback(`https://app.test/callback?code=a&state=${state}`),
    (error) =>
      error instanceof Refused &&
      error.name === "Refused" &&
      hasCode(error, "invalid_grant"),
  );
});

test("with dpop on, every token request carries a proof made with one key", async () => {
  const upstream = server();
  const { subject, store } = client({
    server: upstream,
    client: { dpop: true },
  });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);
  await subject.refresh();

  const proofs = upstream.calls
    .filter((call) => call.url.endsWith("/token"))
    .map((call) => new Headers(call.init.headers).get("DPoP"));

  assert.equal(proofs.length, 2);
  for (const proof of proofs) {
    const { header, payload } = decoded(proof);
    assert.equal(header.typ, "dpop+jwt");
    assert.equal(header.alg, "ES384");
    assert.equal(header.jwk.crv, "P-384");
    assert.equal(header.jwk.d, undefined);
    assert.equal(payload.htm, "POST");
    assert.equal(payload.htu, `${ISSUER}/token`);
    assert.ok(await verified(proof));
  }
  assert.deepEqual(
    decoded(proofs[0]).header.jwk,
    decoded(proofs[1]).header.jwk,
  );
});

test("fetch sends the token and a proof bound to it", async () => {
  const upstream = server();
  const { subject, store } = client({
    server: upstream,
    client: { dpop: true },
  });

  const { state } = await landing(subject, store, upstream, {
    granted: { token_type: "DPoP" },
  });
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  await subject.fetch("https://api.test/things?page=2", { method: "POST" });

  const sent = new Headers(upstream.calls.at(-1).init.headers);
  assert.equal(sent.get("Authorization"), "DPoP at-1");
  const { payload } = decoded(sent.get("DPoP"));
  assert.equal(payload.htm, "POST");
  assert.equal(payload.htu, "https://api.test/things");
  assert.equal(
    payload.ath,
    Buffer.from(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode("at-1")),
    ).toString("base64url"),
  );
});

test("without dpop, fetch sends a bearer token and no proof", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  await subject.fetch("https://api.test/things");

  const sent = new Headers(upstream.calls.at(-1).init.headers);
  assert.equal(sent.get("Authorization"), "Bearer at-1");
  assert.equal(sent.get("DPoP"), null);
  assert.equal(await subject.proof("GET", "https://api.test/things"), null);
});

test("a signed-in session comes back after a reload, and logout forgets it", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  const reloaded = client({ server: upstream, storage: store }).subject;
  assert.equal(reloaded.accessToken(), "at-1");
  assert.equal(reloaded.identity().sub, "actor-1");

  await reloaded.logout();
  assert.equal(
    client({ server: upstream, storage: store }).subject.accessToken(),
    null,
  );
});

test("a refresh masks refuses forgets the stored session", async () => {
  const upstream = server();
  const { subject, store } = client({ server: upstream });

  const { state } = await landing(subject, store, upstream);
  await subject.callback(`https://app.test/callback?code=a&state=${state}`);

  upstream.held.token = { error: "invalid_grant" };
  upstream.held.status = 400;
  await assert.rejects(subject.refresh(), (error) =>
    hasCode(error, "invalid_grant"),
  );

  assert.equal(subject.accessToken(), null);
  assert.equal(store.getItem("masks:session"), null);
});

test("in a browser, the client ID and redirect URI come from the page's origin, and ready() finishes a sign-in", async () => {
  const upstream = server();
  const store = memory();
  const replaced = [];
  const before = { location: globalThis.location, history: globalThis.history };

  globalThis.location = new URL("https://catalog.test/reports?year=1");
  globalThis.window = globalThis;
  globalThis.history = {
    state: null,
    replaceState: (_state, _title, url) => replaced.push(url),
  };

  try {
    const subject = createBrowserClient({
      issuer: ISSUER,
      fetch: upstream.fetch,
      storage: store,
    });

    assert.equal(await subject.ready(), null);

    const url = new URL(await subject.authorizeUrl());
    assert.equal(
      url.searchParams.get("client_id"),
      "https://catalog.test/oauth/client.json",
    );
    assert.equal(url.searchParams.get("redirect_uri"), "https://catalog.test/");

    const waiting = JSON.parse(store.getItem("masks:pending"));
    upstream.held.token = {
      ...GRANTED,
      id_token: mint({
        nonce: waiting.nonce,
        aud: "https://catalog.test/oauth/client.json",
      }),
    };
    globalThis.location = new URL(
      `https://catalog.test/?code=a&state=${waiting.state}`,
    );

    const identity = await subject.ready();
    assert.equal(identity.sub, "actor-1");
    assert.deepEqual(replaced, ["/reports?year=1"]);
  } finally {
    globalThis.location = before.location;
    globalThis.history = before.history;
    delete globalThis.window;
  }
});

test("outside a browser, the client ID and redirect URI are required", () => {
  assert.throws(
    () => createBrowserClient({ issuer: ISSUER }),
    (error) => error instanceof MasksError && error.code === "invalid_request",
  );
});

test("the client metadata document names a public client at its own address", () => {
  assert.deepEqual(
    clientMetadata({
      origin: "https://catalog.pages.dev/anything",
      name: "Catalog",
      scope: ["openid", "profile"],
      dpop: true,
    }),
    {
      client_id: "https://catalog.pages.dev/oauth/client.json",
      client_name: "Catalog",
      client_uri: "https://catalog.pages.dev/",
      redirect_uris: ["https://catalog.pages.dev/"],
      post_logout_redirect_uris: ["https://catalog.pages.dev/"],
      grant_types: ["authorization_code", "refresh_token"],
      response_types: ["code"],
      token_endpoint_auth_method: "none",
      application_type: "web",
      scope: "openid profile",
      dpop_bound_access_tokens: true,
    },
  );
});

test("the Vite plugin serves the document in dev and writes it into the build", () => {
  const plugin = masks({ name: "Catalog" });
  let handler;
  plugin.configureServer({ middlewares: { use: (fn) => (handler = fn) } });

  const headers = {};
  let body;
  let passed = false;
  handler(
    { url: "/oauth/client.json?x=1", headers: { host: "localhost:5173" } },
    {
      setHeader: (name, value) => (headers[name] = value),
      end: (text) => (body = text),
    },
    () => {},
  );
  handler({ url: "/", headers: {} }, {}, () => (passed = true));

  assert.equal(
    JSON.parse(body).client_id,
    "http://localhost:5173/oauth/client.json",
  );
  assert.equal(headers["Content-Type"], "application/json");
  assert.equal(passed, true);

  const emitted = [];
  const context = {
    emitFile: (file) => emitted.push(file),
    error: (message) => {
      throw new Error(message);
    },
  };

  assert.throws(() => plugin.generateBundle.call(context), /MASKS_ORIGIN/);

  masks({
    name: "Catalog",
    origin: "https://catalog.pages.dev",
  }).generateBundle.call(context);
  assert.equal(emitted[0].fileName, "oauth/client.json");
  assert.equal(
    JSON.parse(emitted[0].source).client_id,
    "https://catalog.pages.dev/oauth/client.json",
  );
});

test("a P-256 proof key kept from an earlier release still signs with ES256", async () => {
  const { dpopProof } = await import("../dist/dpop.js");
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign", "verify"],
  );
  const exported = await crypto.subtle.exportKey("jwk", pair.publicKey);
  const proof = await dpopProof(
    {
      privateKey: pair.privateKey,
      jwk: { kty: "EC", crv: "P-256", x: exported.x, y: exported.y },
    },
    "POST",
    `${ISSUER}/token`,
  );

  assert.equal(decoded(proof).header.alg, "ES256");
  assert.ok(await verified(proof));
});
