<script>
  let { checked = $bindable(false), label, onchange = null, disabled = false } = $props();
</script>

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
