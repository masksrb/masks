<script>
  import Empty from "./Empty.svelte";

  let { columns, count, empty, rows } = $props();

  const heads = $derived(
    columns.map((column) => (typeof column === "string" ? { label: column } : column)),
  );
</script>

{#if count === 0}
  <Empty>{empty}</Empty>
{:else}
  <div class="sheet overflow-x-auto">
    <table class="table">
      <thead>
        <tr>
          {#each heads as head, index (index)}
            <svelte:element
              this={head.label ? "th" : "td"}
              class="{head.right ? 'text-right' : ''} {head.hide ? 'hidden md:table-cell' : ''}"
            >{head.label ?? ""}</svelte:element>
          {/each}
        </tr>
      </thead>
      <tbody>{@render rows()}</tbody>
    </table>
  </div>
{/if}
