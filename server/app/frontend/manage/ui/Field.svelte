<script>
  import { t } from "../lib/copy.js";
  import Label from "./Label.svelte";
  let {
    label,
    value = $bindable(""),
    type = "text",
    onsave = null,
    save = t("ui.save"),
    help = null,
    ...rest
  } = $props();
</script>

<label class="flex flex-col gap-1.5">
  <Label text={label} {help} />

  {#if onsave}
    <div class="join">
      <input class="input input-sm join-item w-full" {type} bind:value {...rest} />
      <button type="button" class="btn btn-sm join-item" onclick={onsave}>{save}</button>
    </div>
  {:else}
    <input class="input input-sm w-full" {type} bind:value {...rest} />
  {/if}
</label>
