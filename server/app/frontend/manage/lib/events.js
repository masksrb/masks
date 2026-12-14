const NOTABLE = new Set([
  "password.changed",
  "password.reset_completed",
  "actor.scopes_changed",
  "actor.suspended",
  "provisioning_token.issued",
  "provisioning_token.revoked",
  "ldap_credential.issued",
  "ldap_credential.revoked",
  "client.secret_rotated",
  "client.logo_refused",
  "client.enrolled",
  "client.unenrolled",
  "signing_key.rotated",
  "signing_key.activated",
  "backup_code.spent",
  "connection.unlinked",
  "consent.revoked",
  "delegation.granted",
  "delegation.revoked",
]);

export function tone(event) {
  if (event.grave) return "bad";
  if (NOTABLE.has(event.action)) return "watch";

  return "plain";
}
