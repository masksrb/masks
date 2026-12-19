Masks.seed do
  actor "owner", email: "owner@example.com", password: "shop-development"

  provider "google", preset: "google", client_id: ENV["GOOGLE_CLIENT_ID"],
                     client_secret_env: "GOOGLE_CLIENT_SECRET", role: "delegate", email_domains: [ "example.com" ]
end
