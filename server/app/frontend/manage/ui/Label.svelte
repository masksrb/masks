<script>
  import { t } from "../lib/copy.js";
  import Tip from "./Tip.svelte";

  let { text, help = null } = $props();
</script>

<span class="field-label legend-tip">
  {text}{#if help}<Tip text={help} label={t("ui.about", { title: text.toLowerCase() })} />{/if}
</span>
