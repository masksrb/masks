<script>
  import Label from "./Label.svelte";

  let { label = null, value, options, onchange, disabled = false, name = null, help = null, line = false } = $props();
</script>

<label class={line ? "policy-line" : "flex min-w-0 flex-col gap-1.5"}>
  {#if label}<Label text={label} {help} />{/if}

  <select
    class="select select-sm {line ? 'w-auto' : 'w-full'}"
    {value}
    {disabled}
    aria-label={label ? null : name}
    onchange={(event) => onchange(event.currentTarget.value)}
  >
    {#each options as [key, text, off = false] (key)}
      <option value={key} disabled={off}>{text}</option>
    {/each}
  </select>
</label>
