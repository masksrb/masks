<script>
  let { options, value, onchange, keepOne = false } = $props();

  function pick(key, on) {
    onchange(on ? [...value, key] : value.filter((held) => held !== key));
  }
</script>

<div class="picks">
  {#each options as [key, label] (key)}
    <label class="pick">
      <input
        type="checkbox"
        class="sr-only"
        checked={value.includes(key)}
        disabled={keepOne && value.length === 1 && value.includes(key)}
        onchange={(event) => pick(key, event.currentTarget.checked)}
      />
      <span>{label}</span>
    </label>
  {/each}
</div>
