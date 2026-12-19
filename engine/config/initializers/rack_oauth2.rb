require "rack/oauth2"
require Masks::Server::Engine.root.join("lib/rack/oauth2/server/token/extension/token_exchange")
require Masks::Server::Engine.root.join("lib/rack/oauth2/server/token/extension/approval")
require Masks::Server::Engine.root.join("lib/rack/oauth2/server/token/extension/device_code")
