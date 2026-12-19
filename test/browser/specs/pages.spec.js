import { expect, test } from "@playwright/test";
import { Album } from "../lib/album.js";
import { APP, startApp } from "../lib/app.js";
import { virtualAuthenticator } from "../lib/passkeys.js";
import { guest, owner, SETUP_TOKEN } from "../lib/people.js";
import { freshCode } from "../lib/totp.js";

test.describe.configure({ mode: "serial" });

const SCREENS = [
  ["overview", ""],
  ["people", "/actors"],
  ["organizations", "/organizations"],
  ["apps", "/clients"],
  ["settings", "/settings"],
  ["policies", "/policies"],
  ["providers", "/providers"],
  ["directory", "/directory"],
  ["messages", "/messages"],
  ["activity", "/activity"],
  ["streams", "/activity/streams"],
];

const album = new Album();

let managing;
let visiting;
let secret;
let invitation;
let clientId;
let app;
let authenticator;

test.beforeAll(async ({ browser }) => {
  managing = await (await browser.newContext()).newPage();
  visiting = await (await browser.newContext()).newPage();

  authenticator = await virtualAuthenticator(visiting);
  app = await startApp();
});

test.afterAll(async () => {
  await managing?.context().close();
  await visiting?.context().close();
  app?.stop();
});

test("the first manager sets masks up with a password and an authenticator app", async () => {
  const page = managing;

  await page.goto("/login");
  await album.look(page, "setup");

  await page.getByRole("textbox", { name: "Setup token" }).fill(SETUP_TOKEN);
  await page.getByRole("textbox", { name: "Name" }).fill(owner.name);
  await page.getByRole("textbox", { name: "Email" }).fill(owner.email);
  await page.getByRole("button", { name: "Continue" }).click();

  await page.getByRole("radio", { name: "A password" }).click();
  await album.look(page, "setup-credentials");
  await page.getByRole("textbox", { name: /^Password/ }).fill(owner.password);
  await page
    .getByRole("textbox", { name: "Confirm password" })
    .fill(owner.password);
  await page.getByRole("button", { name: "Create the manager" }).click();

  await page.getByRole("button", { name: "Authenticator app" }).waitFor();
  await album.look(page, "protect");
  await page.getByRole("button", { name: "Authenticator app" }).click();
  await album.look(page, "protect-app");

  const link = page.getByRole("link", {
    name: "Open in your authenticator app",
  });
  secret = new URL(await link.getAttribute("href")).searchParams.get("secret");

  await page
    .getByRole("textbox", { name: "Six-digit code" })
    .fill(await freshCode(secret));
  await page.getByRole("button", { name: "Turn it on" }).click();

  await page.getByRole("checkbox", { name: "I saved my backup codes" }).check();
  await album.look(page, "protect-on");
  await page.getByRole("button", { name: "Continue" }).click();

  await page
    .getByRole("textbox", { name: "This server is called" })
    .fill("Acme");
  await album.look(page, "setup-configure");
  await page.getByRole("button", { name: "Finish setting up" }).click();

  await expect(page.getByRole("button", { name: "Sign out" })).toBeVisible();
  await album.look(page, "account");
});

test("the manager signs out, and signs in with a password and a code", async () => {
  const page = managing;

  await page.getByRole("button", { name: "Sign out" }).click();
  await page.goto("/login");
  await album.look(page, "identify");
  await page
    .getByRole("textbox", { name: "Email or nickname" })
    .fill(owner.nickname);
  await page.getByRole("button", { name: "Continue" }).click();

  const password = page.getByRole("textbox", { name: "Password" });

  await password.fill("not-the-password-at-all");
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(
    page.getByText("That email or nickname and password do not match."),
  ).toBeVisible();
  await album.look(page, "first-factor-refused");

  await password.fill(owner.password);
  await page.getByRole("button", { name: "Continue" }).click();

  const code = page.getByRole("textbox", { name: "Six-digit code" });

  await code.waitFor();
  await album.look(page, "second-factor");
  await code.fill(await freshCode(secret));

  await expect(page.getByRole("button", { name: "Sign out" })).toBeVisible();
});

test("the manager connects the console and opens each of its screens", async () => {
  const page = managing;

  await page.goto("/manage");

  await expect(page.getByRole("link", { name: "Settings" })).toBeVisible({
    timeout: 20_000,
  });

  for (const [name, path] of SCREENS) {
    await page.goto(`/manage${path}`);
    await expect(page.getByRole("heading").first()).toBeVisible();
    await album.look(page, `manage-${name}`, { whole: false });
  }
});

test("the manager adds an app and invites a person", async () => {
  const page = managing;

  await page.goto("/manage/clients");
  await page.getByRole("button", { name: "Add client" }).click();
  await page
    .getByRole("button", { name: "Signs actors in", exact: true })
    .click();
  await page.getByRole("textbox", { name: "Name" }).fill(APP);
  await page.getByRole("textbox", { name: "Redirect URIs" }).fill(app.callback);

  const scopes = page.getByRole("combobox", { name: "Add a scope" });

  for (const scope of ["openid", "profile", "email"]) {
    await scopes.fill(scope);
    await scopes.press("Enter");
    await page.getByRole("button", { name: `Remove ${scope}` }).waitFor();
  }

  await scopes.blur();

  await album.look(page, "manage-add-app", { whole: false });
  await page.getByRole("button", { name: "Add the client" }).click();

  const opened = page.getByRole("link", { name: "Open" });

  clientId = (await opened.getAttribute("href")).split("/").at(-1);
  await opened.click();
  await expect(
    page.getByRole("heading", { level: 1, name: APP }),
  ).toBeVisible();
  await album.look(page, "manage-app", { whole: false });

  await page.goto("/manage/actors");
  await page.getByRole("button", { name: "Add actor" }).click();
  await page.getByRole("textbox", { name: "Nickname" }).fill(guest.nickname);
  await page.getByRole("textbox", { name: "Email" }).fill(guest.email);
  await album.look(page, "manage-add-person", { whole: false });
  await page.getByRole("button", { name: "Send the invitation" }).click();

  invitation = await page
    .getByText(/^http:\/\/localhost:\d+\/\S+$/)
    .textContent();

  await page.getByRole("link", { name: guest.nickname, exact: true }).click();
  await expect(
    page.getByRole("heading", { level: 1, name: guest.nickname }),
  ).toBeVisible();
  await album.look(page, "manage-person", { whole: false });
});

test("the invited person sets a password and adds a passkey", async () => {
  const page = visiting;

  await page.goto(invitation.trim());
  await album.look(page, "accept-invitation");
  await page.getByRole("textbox", { name: /^Password/ }).fill(guest.password);
  await page.getByRole("button", { name: "Continue" }).click();

  await page.getByText("Passkeys", { exact: true }).click();
  await album.look(page, "account-passkeys");
  await page
    .getByRole("textbox", { name: "What is this device called?" })
    .fill("Laptop");
  await authenticator.touch();
  await page.getByRole("button", { name: "Set this up" }).click();
  await expect(page.getByText("1 set up")).toBeVisible();

  await authenticator.rest();
  await page.getByRole("button", { name: "Sign out" }).click();
  await expect(
    page.getByRole("heading", { name: "Sign in", exact: true }),
  ).toBeVisible();
});

test("a passkey confirms a password, and signs in on its own", async () => {
  const page = visiting;

  await page
    .getByRole("textbox", { name: "Email or nickname" })
    .fill(guest.nickname);
  await page.getByRole("button", { name: "Continue" }).click();
  await page.getByRole("textbox", { name: "Password" }).fill(guest.password);
  await page.getByRole("button", { name: "Continue" }).click();
  await page.getByRole("button", { name: "Use a passkey" }).waitFor();
  await album.look(page, "second-factor-passkey");
  await authenticator.touch();
  await page.getByRole("button", { name: "Use a passkey" }).click();
  await expect(page.getByRole("button", { name: "Sign out" })).toBeVisible();

  const verified = page.waitForResponse((response) =>
    response.request().postData()?.includes("passkey:verify"),
  );
  await page.getByRole("button", { name: "Sign out" }).click();
  await verified;
  await expect(page.getByRole("button", { name: "Sign out" })).toBeVisible();
});

test("an app asks for consent, and gets a code or a refusal", async () => {
  const page = visiting;

  await page.goto(app.signInPath(clientId));
  await page.getByRole("button", { name: "Not now" }).click();
  await expect(page.getByText(`Back at ${APP} with error,`)).toBeVisible();

  await page.goto(app.signInPath(clientId));
  await page.getByRole("button", { name: "Details" }).click();
  await album.look(page, "consent");
  await page.getByRole("button", { name: "Allow" }).click();
  await expect(page.getByText(`Back at ${APP} with code,`)).toBeVisible();
});

test("every screen matches its outline and breaks no axe-core rule", () => {
  for (const [name, text] of album.outlines) {
    expect.soft(text, `the outline of ${name}`).toMatchSnapshot(`${name}.txt`);
  }

  expect.soft(album.broken).toEqual([]);
});
