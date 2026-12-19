<script>
import Action from "../shared/Action.svelte";
import Head from "../shared/Head.svelte";
import Identified from "../shared/Identified.svelte";
import PasskeyButton from "../shared/PasskeyButton.svelte";
import { available } from "../lib/passkey.js";

let { login } = $props();

let code = $state("");
let remember = $state(false);
let useApp = $state(false);

const methods = $derived(login.auth.secondFactors ?? { otp: true });
const codeFactors = $derived(login.auth.codeFactors ?? {});
const sendable = $derived(Object.keys(codeFactors).length > 0);
const approval = $derived(login.auth.approval);
const approving = $derived(approval?.state === "waiting");
const sent = $derived(useApp ? null : login.auth.codeSent);
const valid = $derived(code.replace(/\D/g, "").length === 6);
const passkeyReady = $derived(
  Boolean(methods.passkey && login.auth.passkey?.offered) && available(),
);
const asking = $derived(Boolean(sent) || methods.otp);
const stuck = $derived(
  !asking &&
    !passkeyReady &&
    !login.backupCodes &&
    !methods.trustedDevice &&
    !sendable,
);
const recovery = $derived(login.auth.recovery ?? {});
const why = $derived.by(() => {
  if (login.auth.codesWithheld?.includes("email")) return "stuck_inbox";
  if (methods.passkeyRefused) return "stuck_passkey_refused";
  if (!methods.passkey) return "stuck_nothing";

  return globalThis.isSecureContext ? "stuck_unsupported" : "stuck_insecure";
});

function submit() {
  if (!valid || login.loading) return;

  const entered = code;
  code = "";

  login.submit(sent ? "code:verify" : "otp", { code: entered, remember });
}

function onsubmit(event) {
  event.preventDefault();
  submit();
}

function send(factor) {
  useApp = false;
  login.submit("code:send", { factor });
}

$effect(() => {
  if (valid) submit();
});

$effect(() => {
  if (!approving) return;

  const held = remember;
  let timer;
  let stopped = false;

  const check = async () => {
    if (!document.hidden) await login.poll("approval:check", { remember: held });
    if (!stopped) timer = setTimeout(check, 2000);
  };

  timer = setTimeout(check, 2000);

  return () => {
    stopped = true;
    clearTimeout(timer);
  };
});
</script>

{#snippet help()}
  {#if recovery.requested}
    <p class="aside" role="status">{login.t("recovery_requested")}</p>
  {:else}
    <Action
      {login}
      plain
      label={login.t(stuck ? "recovery_ask" : "recovery_request")}
      onclick={() => login.submit("recovery:request", {})}
    />
  {/if}
{/snippet}

{#snippet trust()}
  {#if login.rememberable}
    <label class="check">
      <input type="checkbox" bind:checked={remember} />
      <span>{login.t("trust", { duration: login.auth.trustFor })}</span>
    </label>
  {/if}
{/snippet}

{#if stuck}
  <Head {login} tone="bad" title={login.t("halted")} lede={login.t(why)} />

  <Identified {login} />

  {@render help()}

  <Action
    {login}
    quiet
    label={login.t("start_over")}
    working={login.t("working")}
    busy={login.loading}
    onclick={() => login.startOver()}
  />
{:else}
  <Head
    {login}
    title={login.t(asking ? "title" : "title_passkey")}
    lede={sent ? login.t("sent_to", { to: sent.to }) : null}
  />

  <Identified {login} />

  {#if asking}
    <form {onsubmit} class="flow" aria-busy={login.loading || undefined}>
      <label class="field">
        <span class="field-label">{login.t("code")}</span>
        <!-- svelte-ignore a11y_autofocus -->
        <input
          type="text"
          name="code"
          class="control control-code"
          inputmode="numeric"
          pattern="[0-9 ]*"
          autocomplete="one-time-code"
          maxlength="7"
          spellcheck="false"
          autofocus
          bind:value={code}
        />
      </label>

      {@render trust()}

      <Action
        {login}
        type="submit"
        ready={valid}
        busy={login.loading}
        label={login.t("continue")}
        working={login.t("checking")}
      />
    </form>
  {/if}

  {#if passkeyReady}
    {#if !asking}
      {@render trust()}
    {/if}

    <PasskeyButton {login} params={{ remember }} />
  {/if}

  {#if !asking && !passkeyReady && (approving || sendable)}
    {@render trust()}
  {/if}

  {#if approving}
    <div class="slab flow-tight" aria-live="polite">
      <span class="aside-mono approval-code">{approval.code}</span>
      <span class="field-hint">{login.t("approval_code")}</span>
      <span class="aside">{login.t("approval_waiting")}</span>
    </div>
  {:else if methods.trustedDevice}
    {#if approval?.state === "expired"}
      <p class="aside aside-bad" role="alert">{login.t("approval_expired")}</p>
    {/if}

    <Action
      {login}
      plain
      label={approval ? login.t("approval_again") : login.t("use_trusted_device")}
      onclick={() => login.submit("approval:request", {})}
    />
  {/if}

  {#each Object.entries(codeFactors) as [factor, to] (factor)}
    {#if sent?.factor === factor}
      {#if sent.resendable}
        <Action {login} plain label={login.t("send_again")} onclick={() => send(factor)} />
      {/if}
    {:else}
      <Action
        {login}
        plain
        label={login.t(`send_${factor}`, { to })}
        onclick={() => send(factor)}
      />
    {/if}
  {/each}

  {#if sent && methods.otp}
    <Action {login} plain label={login.t("use_app")} onclick={() => (useApp = true)} />
  {/if}

  {#if login.backupCodes}
    <Action
      {login}
      plain
      label={login.t("use_backup_code")}
      onclick={() => login.submit("use-backup-code", {})}
    />
  {/if}

  {@render help()}
{/if}
