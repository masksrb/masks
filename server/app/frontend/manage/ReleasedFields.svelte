<script>
  import { untrack } from "svelte";
  import { t } from "./lib/copy.js";
  import Section from "./ui/Section.svelte";
  import Select from "./ui/Select.svelte";

  let { released = {}, fields = [], protocol, onsave } = $props();

  const HINTS = { forward: "headers", saml: "attributes" };

  const drafted = (held) => Object.entries(held).map(([name, source]) => ({ name, source }));
  const options = $derived([...fields.map((field) => [field.key, field.name]), ["groups", t("released_fields.groups")]]);

  let rows = $state(untrack(() => drafted(released)));

  $effect(() => {
    rows = drafted(released);
  });

  function add() {
    rows = [...rows, { name: "", source: options[0][0] }];
  }

  const held = () => Object.fromEntries(rows.filter((row) => row.name.trim()).map((row) => [row.name.trim(), row.source]));
</script>

<Section row title={t("released_fields.title")} lede={t("released_fields.lede")}>
  <p class="hint">{t(`released_fields.${HINTS[protocol] ?? "claims"}`)}</p>

  {#if rows.length}
    <ul class="flex flex-col gap-3">
      {#each rows as row, index (index)}
        <li class="flex flex-wrap items-end gap-2">
          <Select
            label={t("released_fields.field")}
            value={row.source}
            {options}
            onchange={(source) => (row.source = source)}
          />
          <label class="flex min-w-0 flex-col gap-1.5">
            <span class="field-label">{t("released_fields.name")}</span>
            <input
              class="input input-sm w-full font-mono text-xs"
              autocapitalize="none"
              autocorrect="off"
              spellcheck="false"
              placeholder={protocol === "forward" ? "X-Department" : "department"}
              bind:value={row.name}
            />
          </label>
          <button type="button" class="btn btn-ghost btn-sm" onclick={() => (rows = rows.filter((_, at) => at !== index))}>
            {t("released_fields.remove")}
          </button>
        </li>
      {/each}
    </ul>
  {:else}
    <p class="text-sm opacity-85">{t("released_fields.empty")}</p>
  {/if}

  <div class="flex flex-wrap gap-2">
    <button type="button" class="btn btn-sm" onclick={add}>{t("released_fields.add")}</button>
    <button type="button" class="btn btn-sm btn-primary" onclick={() => onsave(held())}>{t("released_fields.save")}</button>
  </div>
</Section>
