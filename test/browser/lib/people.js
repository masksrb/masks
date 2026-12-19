export const ORIGIN = `http://localhost:${process.env.MASKS_BROWSER_PORT ?? "5560"}`;
export const SETUP_TOKEN = "browser-run-setup-token-not-for-real-use";

export const owner = {
  nickname: "owner",
  name: "Olive Owner",
  email: "owner@example.invalid",
  password: "a-long-enough-password-for-the-owner",
};

export const guest = {
  nickname: "guest",
  email: "guest@example.invalid",
  password: "a-long-enough-password-for-the-guest",
};
