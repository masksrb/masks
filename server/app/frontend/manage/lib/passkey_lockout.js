import { t } from "./copy.js";

export const LOCKOUT = `
  query Lockout(
    $policy: ID, $organization: ID, $everyone: Boolean, $firstFactors: [String!],
    $passkeyAttestation: Boolean, $passkeyModels: [String!], $refuseCompromisedPasskeys: Boolean
  ) {
    passkeyLockout(
      policy: $policy, organization: $organization, everyone: $everyone, firstFactors: $firstFactors,
      passkeyAttestation: $passkeyAttestation, passkeyModels: $passkeyModels,
      refuseCompromisedPasskeys: $refuseCompromisedPasskeys
    ) { refused lockedOut managersLockedOut everyManager }
  }
`;

export async function acceptsLockout(api, variables) {
  if (!variables.policy) return true;

  const { passkeyLockout } = await api.query(LOCKOUT, variables);

  return (
    passkeyLockout.lockedOut === 0 ||
    confirm(
      t("policies.form.passkeys.confirm", { count: passkeyLockout.lockedOut }),
    )
  );
}
