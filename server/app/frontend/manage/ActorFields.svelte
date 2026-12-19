<script>
  import { untrack } from "svelte";
  import { t } from "./lib/copy.js";
  import Field from "./ui/Field.svelte";
  import Section from "./ui/Section.svelte";

  let { fields, values, onsave } = $props();

  const drafted = () =>
    Object.fromEntries(fields.map((field) => [field.key, field.multiple ? (values[field.key] ?? []).join("\n") : (values[field.key] ?? "")]));

  let draft = $state(untrack(drafted));

  $effect(() => {
    draft = drafted();
  });

  const held = () =>
    Object.fromEntries(
      fields.map((field) => [
        field.key,
        field.multiple
          ? draft[field.key]
              .split("\n")
              .map((one) => one.trim())
              .filter(Boolean)
          : draft[field.key].trim() || null,
      ]),
    );
</script>

<Section row title={t("profile_fields.section")}>
  <div class="grid gap-3">
    {#each fields as field (field.key)}
      {#if field.multiple}
        <label class="flex flex-col gap-1.5">
          <span class="field-label">{field.name}</span>
          <textarea class="textarea textarea-sm w-full" rows="3" bind:value={draft[field.key]}></textarea>
          <span class="hint">{field.description ?? ""} {t("profile_fields.several")}</span>
        </label>
      {:else}
        <div class="flex flex-col gap-1.5">
          <Field label={field.name} bind:value={draft[field.key]} />
          {#if field.description}<span class="hint">{field.description}</span>{/if}
        </div>
      {/if}
    {/each}
  </div>

  <button type="button" class="btn btn-primary btn-sm self-start" onclick={() => onsave(held())}>{t("profile_fields.save")}</button>
</Section>
