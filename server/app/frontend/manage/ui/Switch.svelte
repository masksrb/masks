<script>
  import { t } from "../lib/copy.js";
  import Tip from "./Tip.svelte";

  let { checked = $bindable(false), label, onchange = null, disabled = false, help = null } = $props();
</script>

{#snippet control()}
  <label class="flex cursor-pointer items-center gap-2 text-sm">
    <input
      type="checkbox"
      class="toggle toggle-sm"
      bind:checked
      {disabled}
      onchange={onchange ? (event) => onchange(event.currentTarget.checked) : undefined}
    />
    {label}
  </label>
{/snippet}

{#if help}
  <span class="flex items-center gap-1.5">
    {@render control()}
    <Tip text={help} label={t("ui.about", { title: label.toLowerCase() })} />
  </span>
{:else}
  {@render control()}
{/if}
