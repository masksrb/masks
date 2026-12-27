Masks.seed do
  settings name: "Shop"
  policy signup: true, email: "optional"
  policy "api", accepts: %w[token]
  policy "either", accepts: %w[session token]
  policy "vault", second_factor_required: true, session_lifetime: 1.hour.to_i

  actor "barbara", email: "barbara@example.com", password: "shop-development", otp_secret: "JBSWY3DPEHPK3PXP"
end
