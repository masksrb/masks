<script>
  import { t } from "./lib/copy.js";
  import { createFeedback } from "./lib/feedback.svelte.js";
  import Field from "./ui/Field.svelte";
  import Notices from "./ui/Notices.svelte";
  import Section from "./ui/Section.svelte";
  import Select from "./ui/Select.svelte";

  let { api, onchange = null } = $props();

  const QUERY = `
    query CaptchaSettings {
      tenant { captcha { service label siteKey secretHeld } }
      captchaServices { service label siteKeyLabel secretLabel signupUrl }
    }
  `;

  const feedback = createFeedback();

  let data = $state(null);
  let service = $state("");
  let siteKey = $state("");
  let secret = $state("");
  let busy = $state(false);

  const held = $derived(data?.tenant.captcha ?? null);
  const chosen = $derived(data?.captchaServices.find((one) => one.service === service) ?? null);
  const switching = $derived(held?.service !== service);
  const complete = $derived(Boolean(chosen && siteKey.trim() && (secret.trim() || (!switching && held?.secretHeld))));

  async function load() {
    const answer = await feedback.attempt(() => api.query(QUERY));

    if (!answer) return;

    data = answer;
    service = answer.tenant.captcha?.service ?? "";
    siteKey = answer.tenant.captcha?.siteKey ?? "";
    secret = "";
  }

  load();

  async function change(variables, notice) {
    busy = true;

    const done = await feedback.attempt(
      () =>
        api.query(
          `mutation UpdateCaptcha($service: String, $siteKey: String, $secret: String) {
            updateCaptcha(service: $service, siteKey: $siteKey, secret: $secret) { tenant { name } }
          }`,
          variables,
        ),
      notice,
    );

    busy = false;

    if (done) {
      await load();
      onchange?.();
    }
  }

  function save() {
    if (complete && !busy) change({ service, siteKey, secret }, t("settings.captcha.saved"));
  }

  function remove() {
    if (confirm(t("settings.captcha.remove_confirm"))) change({ service: "" }, t("settings.captcha.removed"));
  }
</script>

<Notices feedback={feedback.state} />

{#if data}
  <Section row title={t("settings.captcha.title")} help={t("settings.captcha.help")}>
    <Select
      label={t("settings.captcha.service")}
      value={service}
      options={[["", t("settings.captcha.none")], ...data.captchaServices.map((one) => [one.service, one.label])]}
      onchange={(picked) => {
        service = picked;
        secret = "";
      }}
    />

    {#if chosen}
      <a class="link text-sm" href={chosen.signupUrl} target="_blank" rel="noopener noreferrer">
        {t("settings.captcha.get_keys", { service: chosen.label })}
      </a>

      <Field
        label={chosen.siteKeyLabel}
        bind:value={siteKey}
        autocomplete="off"
        autocapitalize="none"
        spellcheck="false"
      />

      <Field
        label={chosen.secretLabel}
        type="password"
        bind:value={secret}
        autocomplete="off"
        autocapitalize="none"
        spellcheck="false"
        placeholder={held?.secretHeld && !switching ? t("settings.captcha.unchanged") : ""}
      />

    {/if}

    <div class="flex gap-2">
      {#if chosen}
        <button type="button" class="btn btn-primary btn-sm" disabled={busy || !complete} onclick={save}>
          {t("settings.captcha.save")}
        </button>
      {/if}
      {#if held}
        <button type="button" class="btn btn-ghost btn-sm" disabled={busy} onclick={remove}>
          {t("settings.captcha.remove")}
        </button>
      {/if}
    </div>
  </Section>
{/if}
