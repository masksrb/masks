<script>
import { untrack } from "svelte";
import Action from "../shared/Action.svelte";
import Head from "../shared/Head.svelte";

let { login } = $props();

const step = $derived(login.auth.step);
const fields = $derived(step.fields ?? []);

let answers = $state(
  untrack(() =>
    Object.fromEntries(
      (login.auth.step.fields ?? []).map((field) => [
        field.name,
        field.type === "checkbox" ? false : "",
      ]),
    ),
  ),
);

const given = (field) =>
  field.type === "checkbox"
    ? answers[field.name]
    : answers[field.name].trim().length > 0;

const ready = $derived(
  fields.every((field) => field.required === false || given(field)),
);

function onsubmit(event) {
  event.preventDefault();

  if (ready && !login.loading) login.submit(step.event, { ...answers });
}
</script>

<Head {login} title={login.t("title")} lede={login.t("lede")} />

<form {onsubmit} class="flow" aria-busy={login.loading || undefined}>
  {#each fields as field (field.name)}
    {#if field.type === "checkbox"}
      <label class="check">
        <input type="checkbox" name={field.name} bind:checked={answers[field.name]} />
        <span>{login.t(field.name)}</span>
      </label>
    {:else}
      <label class="field">
        <span class="field-label">{login.t(field.name)}</span>
        <input type="text" name={field.name} class="control" bind:value={answers[field.name]} />
      </label>
    {/if}
  {/each}

  <Action
    {login}
    type="submit"
    {ready}
    busy={login.loading}
    label={login.t("submit") || login.t("continue")}
    working={login.t("working")}
  />
</form>
