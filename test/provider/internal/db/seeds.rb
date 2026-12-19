Masks.seed do
  settings name: "Shop"
  policy signup: true, email: "optional"

  actor "barbara", email: "barbara@example.com", password: "shop-development", otp_secret: "JBSWY3DPEHPK3PXP"
end
