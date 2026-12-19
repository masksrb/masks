Masks.seed do
  actor "ada", email: "ada@example.com", password: "shop-development", scopes: "reports"
  actor "grace", email: "grace@example.com", password: "shop-development"
  actor "alan", email: "alan@example.com", password: "shop-development"

  group "staff", name: "Staff", members: %w[ada grace]

  client "back-office", name: "Back office", redirect_uris: [ "https://office.example.com/callback" ],
                        allowed_groups: [ "staff" ], consent_required: false
end
