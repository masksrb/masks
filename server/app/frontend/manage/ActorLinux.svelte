<script>
  import { untrack } from "svelte";
  import { t } from "./lib/copy.js";
  import { since } from "./lib/format.js";
  import Field from "./ui/Field.svelte";
  import Section from "./ui/Section.svelte";

  let { actor, served, onsave, onremove } = $props();

  const drafted = () => ({
    uidNumber: String(actor.uidNumber ?? ""),
    gidNumber: String(actor.gidNumber ?? ""),
    homeDirectory: actor.homeDirectory ?? "",
    loginShell: actor.loginShell ?? "",
  });

  let draft = $state(untrack(drafted));

  $effect(() => {
    draft = drafted();
  });

  function save() {
    const before = drafted();
    const changes = {};

    for (const key of ["uidNumber", "gidNumber"]) {
      const held = String(draft[key] ?? "").trim();
      if (held && held !== before[key]) changes[key] = Number(held);
    }

    for (const key of ["homeDirectory", "loginShell"]) {
      if (draft[key].trim() !== before[key]) changes[key] = draft[key].trim() || null;
    }

    if (Object.keys(changes).length) onsave(changes);
  }
</script>

{#if served}
  <Section row title={t("posix.title")} lede={t("posix.lede")}>
    {#if !actor.posix}
      <p class="text-sm opacity-85">{t("posix.waiting")}</p>
    {/if}

    <div class="grid gap-3 sm:grid-cols-2">
      <Field label={t("posix.uid")} type="number" min="1000" bind:value={draft.uidNumber} />
      <Field label={t("posix.gid")} type="number" min="1000" bind:value={draft.gidNumber} />
      <Field
        label={t("posix.home")}
        bind:value={draft.homeDirectory}
        placeholder={`/home/${actor.nickname ?? ""}`}
        autocapitalize="none"
        spellcheck="false"
      />
      <Field
        label={t("posix.shell")}
        bind:value={draft.loginShell}
        placeholder="/bin/bash"
        autocapitalize="none"
        spellcheck="false"
      />
    </div>

    <button type="button" class="btn btn-sm self-start" onclick={save}>{t("posix.save")}</button>
  </Section>
{/if}

{#if served || actor.sshKeys.length}
  <Section row title={t("ssh_keys.title")}>
    {#if actor.sshKeys.length}
      <ul class="compact-list">
        {#each actor.sshKeys as key (key.id)}
          <li class="flex-wrap">
            <div class="min-w-0">
              <div class="text-sm font-medium">{key.name}</div>
              <code class="hint font-mono text-xs break-all">{key.fingerprint}</code>
              <div class="hint text-xs">{t("ssh_keys.added", { when: since(key.createdAt) })}</div>
            </div>
            <button type="button" class="btn btn-ghost btn-xs ml-auto" onclick={() => onremove(key)}>{t("ssh_keys.remove")}</button>
          </li>
        {/each}
      </ul>
    {:else}
      <p class="text-sm opacity-85">{t("ssh_keys.none")}</p>
    {/if}
  </Section>
{/if}
