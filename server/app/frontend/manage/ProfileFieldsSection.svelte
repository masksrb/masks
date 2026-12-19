<script>
  import { t } from "./lib/copy.js";
  import { createFeedback } from "./lib/feedback.svelte.js";
  import Notices from "./ui/Notices.svelte";
  import Section from "./ui/Section.svelte";
  import Switch from "./ui/Switch.svelte";

  let { api } = $props();

  const feedback = createFeedback();

  let fields = $state([]);
  let name = $state("");

  const key = $derived(
    name
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, "_")
      .replace(/^[_0-9]+|_+$/g, ""),
  );

  async function load() {
    const answer = await feedback.attempt(() =>
      api.query(`query ProfileFields { profileFields { key name description multiple selfService } }`),
    );

    if (answer) fields = answer.profileFields;
  }

  load();

  async function create() {
    if (!key) return;

    const label = name.trim();
    const done = await feedback.attempt(
      () =>
        api.query(
          `mutation Create($key: String!, $name: String!) { createProfileField(key: $key, name: $name) { profileField { key } } }`,
          { key, name: label },
        ),
      t("profile_fields.added", { name: label }),
    );

    if (!done) return;

    name = "";
    await load();
  }

  async function update(field, changes) {
    await feedback.attempt(
      () =>
        api.query(
          `mutation Update($key: String!, $multiple: Boolean, $selfService: Boolean) {
            updateProfileField(key: $key, multiple: $multiple, selfService: $selfService) { profileField { key } }
          }`,
          { key: field.key, ...changes },
        ),
      t("profile_fields.updated", { name: field.name }),
    );

    await load();
  }

  async function remove(field) {
    if (!confirm(t("profile_fields.delete_confirm", { name: field.name }))) return;

    const done = await feedback.attempt(
      () => api.query(`mutation Delete($key: String!) { deleteProfileField(key: $key) { key } }`, { key: field.key }),
      t("profile_fields.deleted", { name: field.name }),
    );

    if (done) await load();
  }
</script>

<Section row title={t("profile_fields.title")} help={t("profile_fields.help")}>
  <Notices feedback={feedback.state} />

  {#if fields.length}
    <ul class="compact-list">
      {#each fields as field (field.key)}
        <li class="flex-wrap">
          <span class="min-w-0 truncate text-sm font-medium">{field.name}</span>
          <code class="hint font-mono">{field.key}</code>
          <button
            type="button"
            class="btn btn-ghost btn-xs ml-auto"
            aria-label={t("profile_fields.delete", { name: field.name })}
            onclick={() => remove(field)}
          >×</button>
          <div class="flex w-full flex-wrap gap-x-6 gap-y-2">
            <Switch
              label={t("profile_fields.multiple")}
              checked={field.multiple}
              onchange={(multiple) => update(field, { multiple })}
            />
            <Switch
              label={t("profile_fields.self_service")}
              checked={field.selfService}
              onchange={(selfService) => update(field, { selfService })}
            />
          </div>
        </li>
      {/each}
    </ul>
  {/if}

  <form
    class="join"
    onsubmit={(event) => {
      event.preventDefault();
      create();
    }}
  >
    <input
      class="input input-sm join-item w-full max-w-60"
      aria-label={t("profile_fields.new")}
      placeholder={t("profile_fields.new")}
      bind:value={name}
    />
    <button type="submit" class="btn btn-sm join-item" disabled={!key}>{t("profile_fields.add")}</button>
  </form>

  {#if key}
    <p class="hint">{t("profile_fields.key", { key })}</p>
  {/if}
</Section>
