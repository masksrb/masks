import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { createServer } from "node:http";

export const APP = "Notes";

export async function startApp() {
  const server = createServer((request, response) => {
    const { pathname, searchParams } = new URL(request.url, "http://localhost");

    response.writeHead(200, { "Content-Type": "text/plain" });
    response.end(
      pathname === "/callback"
        ? `Back at ${APP} with ${[...searchParams.keys()].sort().join(", ")}`
        : "",
    );
  });

  server.listen(0, "127.0.0.1");
  await once(server, "listening");

  const callback = `http://localhost:${server.address().port}/callback`;

  return {
    callback,
    stop: () => server.close(),
    signInPath: (clientId) =>
      `/authorize?${new URLSearchParams({
        client_id: clientId,
        redirect_uri: callback,
        response_type: "code",
        scope: "openid profile email",
        prompt: "consent",
        state: randomUUID(),
        nonce: randomUUID(),
        code_challenge: "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM",
        code_challenge_method: "S256",
      })}`,
  };
}
