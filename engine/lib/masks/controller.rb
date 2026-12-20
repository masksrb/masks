module Masks
  module Controller
    extend ActiveSupport::Concern

    included do
      helper_method :masks_actor if respond_to?(:helper_method)
      around_action :within_masks_tenant if respond_to?(:around_action)
    end

    class_methods do
      def mask(*actions, except: nil)
        before_action(-> { require_masks_actor! }, **{ only: actions.flatten.presence, except: except }.compact)
      end
    end

    def masks_actor
      return @masks_actor if defined?(@masks_actor)

      @masks_actor = request.env.fetch(Routes::ACTOR) { Server.actor_for(request) }
    end

    def masks_token
      request.env[Routes::TOKEN]
    end

    def masks_scope?(*scopes)
      wanted = Server::Scopes.list(scopes.flatten)

      if (token = masks_token)
        Server::Scopes.covers?(token.scopes, wanted)
      elsif (actor = masks_actor)
        wanted.all? { |scope| actor.holds?(scope) }
      else
        false
      end
    end

    def require_masks_actor!
      return if masks_actor
      return render(plain: Routes::SIGN_IN_FIRST, status: :unauthorized) unless Routes.page_request?(request) && Routes.sign_in_here?(request)

      redirect_to masks_server.login_path(return_to: request.fullpath)
    end

    def within_masks_tenant
      tenant = masks_tenant

      return yield if tenant.nil?

      Server::Tenancy.switch(tenant) do
        Server::Current.actor = masks_actor
        yield
      end
    end

    def masks_tenant
      actor = masks_actor if request.env.key?(Routes::ACTOR) || request.cookie_jar.key?("masks_session")

      actor&.tenant || Server::Tenant.resolve(request.host)
    end
  end
end
