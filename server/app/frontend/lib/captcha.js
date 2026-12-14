const scripts = new Map();

function load(src, { module = false } = {}) {
  if (!scripts.has(src)) {
    scripts.set(
      src,
      new Promise((resolve, reject) => {
        const script = document.createElement("script");
        script.src = src;
        script.async = true;
        if (module) script.type = "module";
        script.onload = () => resolve();
        script.onerror = () => {
          scripts.delete(src);
          script.remove();
          reject(new Error(`could not load ${src}`));
        };
        document.head.append(script);
      }),
    );
  }

  return scripts.get(src);
}

async function until(found) {
  for (let tries = 0; tries < 300; tries += 1) {
    const held = found();
    if (held) return held;

    await new Promise((resolve) => setTimeout(resolve, 50));
  }

  throw new Error("the captcha did not start");
}

const ready = (api) => new Promise((resolve) => api.ready(resolve));

function widget({
  src,
  global,
  waits = false,
  removes = true,
  options = () => ({}),
}) {
  return async (element, config, { language, onchange }) => {
    await load(src(language));

    const api = await until(
      () => window[global]?.[waits ? "ready" : "render"] && window[global],
    );
    if (waits) await ready(api);

    let current = null;
    const set = (value) => {
      current = value || null;
      onchange(Boolean(current));
    };

    const id = api.render(element, {
      sitekey: config.siteKey,
      callback: set,
      "expired-callback": () => set(null),
      "error-callback": () => set(null),
      ...options(language),
    });

    return {
      token: async () => current,
      reset() {
        api.reset(id);
        set(null);
      },
      destroy() {
        if (removes) api.remove?.(id);
      },
    };
  };
}

const lang = (language) => encodeURIComponent(language || "en");

async function score(_element, config, { action, onchange }) {
  await load(
    `https://www.google.com/recaptcha/api.js?render=${encodeURIComponent(config.siteKey)}`,
  );

  const api = await until(() => window.grecaptcha?.ready && window.grecaptcha);
  await ready(api);
  onchange(true);

  return {
    token: () =>
      new Promise((resolve) => {
        api.ready(() =>
          api
            .execute(config.siteKey, { action })
            .then(resolve, () => resolve(null)),
        );
      }),
    reset() {},
    destroy() {},
  };
}

async function friendly(element, config, { language, onchange }) {
  await load(
    "https://cdn.jsdelivr.net/npm/@friendlycaptcha/sdk@1.1.5/site.min.js",
    { module: true },
  );

  const api = await until(
    () => window.frcaptcha?.createWidget && window.frcaptcha,
  );
  let current = null;
  const set = (value) => {
    current = value && !value.startsWith(".") ? value : null;
    onchange(Boolean(current));
  };

  const held = api.createWidget({
    element,
    sitekey: config.siteKey,
    apiEndpoint: config.endpoint,
    startMode: "auto",
    language,
  });

  element.addEventListener("frc:widget.complete", (event) =>
    set(event.detail?.response),
  );
  element.addEventListener("frc:widget.expire", () => set(null));
  element.addEventListener("frc:widget.error", () => set(null));

  return {
    token: async () => current,
    reset() {
      held.reset();
      set(null);
    },
    destroy() {
      held.destroy();
    },
  };
}

const MTCAPTCHA = "masks-mtcaptcha";

async function mtcaptcha(element, config, { onchange }) {
  let current = null;
  const set = (value) => {
    current = value || null;
    onchange(Boolean(current));
  };

  element.id = MTCAPTCHA;

  const callbacks = {
    "verified-callback": (state) => set(state?.verifiedToken),
    "verifyexpired-callback": () => set(null),
    "error-callback": () => set(null),
  };

  if (window.mtcaptcha?.renderUI) {
    Object.assign(window.mtcaptchaConfig, callbacks);
    window.mtcaptcha.renderUI();
  } else {
    window.mtcaptchaConfig = {
      sitekey: config.siteKey,
      render: "explicit",
      renderQueue: [MTCAPTCHA],
      autoFormValidate: false,
      ...callbacks,
    };

    await Promise.all([
      load("https://service.mtcaptcha.com/mtcv1/client/mtcaptcha.min.js"),
      load("https://service2.mtcaptcha.com/mtcv1/client/mtcaptcha2.min.js"),
    ]);
  }

  return {
    token: async () =>
      current ?? window.mtcaptcha?.getVerifiedToken?.() ?? null,
    reset() {
      window.mtcaptcha?.resetUI?.();
      set(null);
    },
    destroy() {
      window.mtcaptcha?.remove?.();
    },
  };
}

async function prosopo(element, config, { language, onchange }) {
  await load("https://js.prosopo.io/js/procaptcha.bundle.js", { module: true });

  const api = await until(() => window.procaptcha?.render && window.procaptcha);
  let current = null;
  const set = (value) => {
    current = value || null;
    onchange(Boolean(current));
  };

  const id = await api.render(element, {
    siteKey: config.siteKey,
    language,
    integration: "masks",
    callback: set,
    "expired-callback": () => set(null),
    "error-callback": () => set(null),
    "failed-callback": () => set(null),
    "reset-callback": () => set(null),
  });

  return {
    token: async () => current,
    reset() {
      api.reset?.(id);
      set(null);
    },
    destroy() {
      api.remove?.(id);
    },
  };
}

const SERVICES = {
  turnstile: widget({
    src: () =>
      "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit",
    global: "turnstile",
    options: (language) => ({ theme: "auto", language: language || "auto" }),
  }),
  hcaptcha: widget({
    src: (language) =>
      `https://js.hcaptcha.com/1/api.js?render=explicit&recaptchacompat=off&hl=${lang(language)}`,
    global: "hcaptcha",
    removes: false,
  }),
  recaptcha: widget({
    src: (language) =>
      `https://www.google.com/recaptcha/api.js?render=explicit&hl=${lang(language)}`,
    global: "grecaptcha",
    waits: true,
    removes: false,
  }),
  recaptcha_score: score,
  friendly_captcha: friendly,
  friendly_captcha_eu: friendly,
  mtcaptcha,
  prosopo,
};

export function mount(element, config, options) {
  const start = SERVICES[config?.service];

  if (!start)
    return Promise.reject(new Error(`no captcha called ${config?.service}`));

  return start(element, config, options);
}
