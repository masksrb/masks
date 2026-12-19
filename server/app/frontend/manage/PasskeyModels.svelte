<script>
  import { t } from "./lib/copy.js";

  let { value = [], models = [], onchange } = $props();

  const SHOWN = 40;
  const id = `models-${Math.random().toString(36).slice(2, 10)}`;

  let query = $state("");
  let open = $state(false);
  let active = $state(0);

  const names = $derived(new Map(models.map((model) => [model.aaguid, model.name])));
  const needle = $derived(query.trim().toLowerCase());
  const offered = $derived(
    models.filter(
      (model) =>
        !value.includes(model.aaguid) &&
        (!needle || model.name.toLowerCase().includes(needle) || model.aaguid.includes(needle)),
    ),
  );
  const listed = $derived(offered.slice(0, SHOWN));

  $effect(() => {
    if (active >= listed.length) active = Math.max(listed.length - 1, 0);
  });

  function add(model) {
    if (!model) return;

    onchange([...value, model.aaguid]);
    query = "";
    active = 0;
  }

  function keydown(event) {
    if (event.key === "ArrowDown") {
      event.preventDefault();
      open = true;
      active = Math.min(active + 1, listed.length - 1);
    } else if (event.key === "ArrowUp") {
      event.preventDefault();
      active = Math.max(active - 1, 0);
    } else if (event.key === "Enter") {
      event.preventDefault();
      if (open) add(listed[active]);
    } else if (event.key === "Escape") {
      open = false;
    }
  }
</script>

<div class="scope-picker">
  <div class="scope-picker-field">
    <input
      class="input input-sm w-full"
      role="combobox"
      aria-expanded={open && listed.length > 0}
      aria-controls={`${id}-list`}
      aria-autocomplete="list"
      aria-activedescendant={open && listed.length ? `${id}-${active}` : undefined}
      aria-label={t("policies.form.passkeys.add_model")}
      placeholder={t("policies.form.passkeys.add_model")}
      autocapitalize="none"
      autocorrect="off"
      spellcheck="false"
      bind:value={query}
      oninput={() => {
        open = true;
        active = 0;
      }}
      onfocus={() => (open = true)}
      onblur={() => (open = false)}
      onkeydown={keydown}
    />

    {#if open && listed.length}
      <ul class="scope-picker-list" id={`${id}-list`} role="listbox" aria-label={t("policies.form.passkeys.models")}>
        {#each listed as model, index (model.aaguid)}
          <li
            id={`${id}-${index}`}
            role="option"
            aria-selected={index === active}
            class="scope-picker-option"
            class:scope-picker-active={index === active}
            onmousedown={(event) => {
              event.preventDefault();
              add(model);
            }}
            onmousemove={() => (active = index)}
          >
            <span>{model.name}</span>
            {#if model.compromise}
              <span class="text-xs text-error">{t("policies.form.passkeys.reported")}</span>
            {/if}
          </li>
        {/each}

        {#if offered.length > SHOWN}
          <li class="scope-picker-more" role="presentation">
            {t("scopes_editor.more", { count: offered.length - SHOWN })}
          </li>
        {/if}
      </ul>
    {/if}
  </div>

  {#if value.length}
    <ul class="scope-picker-held" aria-label={t("policies.form.passkeys.models")}>
      {#each value as aaguid (aaguid)}
        <li class="badge badge-neutral badge-soft text-xs">
          {names.get(aaguid) ?? aaguid}
          <button
            type="button"
            class="scope-picker-remove"
            aria-label={t("policies.form.passkeys.remove_model", { model: names.get(aaguid) ?? aaguid })}
            onclick={() => onchange(value.filter((held) => held !== aaguid))}
          >×</button>
        </li>
      {/each}
    </ul>
  {:else}
    <p class="hint">{t("policies.form.passkeys.every_model")}</p>
  {/if}
</div>
