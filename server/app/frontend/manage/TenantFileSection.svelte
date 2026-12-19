<script>
  import { t } from "./lib/copy.js";
  import { createFeedback } from "./lib/feedback.svelte.js";
  import Notices from "./ui/Notices.svelte";
  import Section from "./ui/Section.svelte";
  import Switch from "./ui/Switch.svelte";

  let { api, onimported = null } = $props();

  const RESULT = `result { changes { section key added settings } missing { where name } messages }`;
  const EXPORT = `mutation ExportTenant($secrets: Boolean!) { exportTenant(secrets: $secrets) { url } }`;
  const PREVIEW = `mutation PreviewTenantImport($file: Upload!) { previewTenantImport(file: $file) { ${RESULT} } }`;
  const IMPORT = `mutation ImportTenant($file: Upload!) { importTenant(file: $file) { ${RESULT} } }`;

  const feedback = createFeedback();

  let secrets = $state(false);
  let busy = $state(false);
  let file = $state.raw(null);
  let result = $state.raw(null);
  let applied = $state(false);

  const empty = $derived(result && !result.changes.length && !result.messages.length && !result.missing.length);

  async function ask(query, variables) {
    busy = true;

    const answer = await feedback.attempt(() => api.query(query, variables));

    busy = false;

    return answer;
  }

  async function save() {
    const answer = await ask(EXPORT, { secrets });

    if (answer) location.assign(answer.exportTenant.url);
  }

  async function choose(event) {
    const input = event.currentTarget;
    const chosen = input.files[0];

    input.value = "";
    forget();

    if (!chosen) return;

    const answer = await ask(PREVIEW, { file: chosen });

    if (answer) {
      file = chosen;
      result = answer.previewTenantImport.result;
    }
  }

  async function apply() {
    const answer = await ask(IMPORT, { file });

    if (!answer) return;

    result = answer.importTenant.result;
    applied = true;
    feedback.say(t("tenant_file.imported", { name: file.name }));
    onimported?.();
  }

  function forget() {
    file = null;
    result = null;
    applied = false;
    feedback.clear();
  }
</script>

<Section row title={t("tenant_file.title")} help={t("tenant_file.help")}>
  <Notices feedback={feedback.state} />

  <div class="flex flex-wrap items-center gap-3">
    <button type="button" class="btn btn-sm" disabled={busy} onclick={save}>{t("tenant_file.export")}</button>
    <Switch bind:checked={secrets} label={t("tenant_file.secrets")} disabled={busy} />
  </div>

  {#if secrets}
    <p class="alert alert-warning alert-soft text-sm">{t("tenant_file.holds")}</p>
  {:else}
    <p class="hint">{t("tenant_file.plain")}</p>
  {/if}
  <p class="hint">{t("tenant_file.leaves_out")}</p>

  <label class="btn btn-sm self-start" class:btn-disabled={busy}>
    {busy ? t("tenant_file.reading") : t("tenant_file.file")}
    <input type="file" class="sr-only" accept=".yml,.yaml" disabled={busy} onchange={choose} />
  </label>

  {#if result}
    <div class="flex flex-col gap-3">
      <h3 class="text-sm font-medium">{t("tenant_file.preview", { name: file.name })}</h3>

      {#if empty}
        <p class="hint">{t("tenant_file.nothing")}</p>
      {/if}

      {#if result.changes.length}
        <ul class="compact-list">
          {#each result.changes as change (`${change.section} ${change.key}`)}
            <li class="flex-wrap">
              <code class="min-w-0 font-mono text-sm break-all">
                {change.key ? `${change.section}.${change.key}` : t("tenant_file.tenant")}
              </code>
              {#if change.added}
                <span class="badge badge-success badge-soft badge-sm">{t("tenant_file.added")}</span>
              {:else}
                <span class="hint break-words">{change.settings.join(", ")}</span>
              {/if}
            </li>
          {/each}
        </ul>
      {/if}

      {#if result.missing.length}
        <div>
          <h4 class="text-sm font-medium">{t("tenant_file.missing")}</h4>
          <p class="hint">{t("tenant_file.missing_help")}</p>
          <ul class="compact-list">
            {#each result.missing as held (`${held.where} ${held.name}`)}
              <li><span class="text-sm">{held.where}</span> <code class="font-mono text-xs">{held.name}</code></li>
            {/each}
          </ul>
        </div>
      {/if}

      {#if result.messages.length}
        <div>
          <h4 class="text-sm font-medium">{t("tenant_file.says")}</h4>
          <ul class="compact-list">
            {#each result.messages as message, at (at)}
              <li class="text-sm break-all">{message}</li>
            {/each}
          </ul>
        </div>
      {/if}

      {#if !applied && !empty}
        <div class="flex gap-2">
          <button type="button" class="btn btn-sm btn-primary" disabled={busy} onclick={apply}>{t("tenant_file.apply")}</button>
          <button type="button" class="btn btn-sm btn-ghost" disabled={busy} onclick={forget}>{t("tenant_file.cancel")}</button>
        </div>
      {/if}
    </div>
  {/if}
</Section>
