export async function virtualAuthenticator(page) {
  const devtools = await page.context().newCDPSession(page);

  await devtools.send("WebAuthn.enable");

  const { authenticatorId } = await devtools.send(
    "WebAuthn.addVirtualAuthenticator",
    {
      options: {
        protocol: "ctap2",
        transport: "internal",
        hasResidentKey: true,
        hasUserVerification: true,
        isUserVerified: true,
        automaticPresenceSimulation: false,
      },
    },
  );

  const touching = (enabled) =>
    devtools.send("WebAuthn.setAutomaticPresenceSimulation", {
      authenticatorId,
      enabled,
    });

  return {
    touch: () => touching(true),
    rest: () => touching(false),
  };
}
