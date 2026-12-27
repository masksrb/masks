<script>
  import { t } from "../lib/copy.js";

  let { options, value, onchange, keepOne = false } = $props();

  function pick(key, on) {
    onchange(on ? [...value, key] : value.filter((held) => held !== key));
  }
</script>

<div class="picks">
  {#each options as [key, label] (key)}
    {@const locked = keepOne && value.length === 1 && value.includes(key)}
    <label class="pick" title={locked ? t("ui.keep_one") : null}>
      <input
        type="checkbox"
        class="sr-only"
        checked={value.includes(key)}
        disabled={locked}
        onchange={(event) => pick(key, event.currentTarget.checked)}
      />
      <span>{label}</span>
    </label>
  {/each}
</div>
