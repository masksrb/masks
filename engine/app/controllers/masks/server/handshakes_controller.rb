module Masks
  module Server
    class HandshakesController < ApplicationController
      WAIT = 5.seconds

      rate_limit **Throttle.limits(:handshake), only: :show,
                 by: -> { [ current_tenant.id, request.remote_ip ].join(":") },
                 with: Throttle.refused(:handshake) { render plain: t("handshakes.slow_down"), status: :too_many_requests }

      before_action :require_handshake
      before_action :require_actor
      before_action :require_pairing
      before_action :require_unclaimed_namespaces
      before_action :require_wait, only: :create
      before_action :require_replace_acknowledged, only: :create

      def show
        return repair if repeat?

        @changes = Client.replacing(@existing, @handshake)
        @scopes = ResourceMetadata.describe(@handshake.resource, @handshake.scopes)
        @granting = Namespace.prefixes(@handshake.scopes) - current_actor.scope_list
        @beneath = published_beneath(Namespace.prefixes(@handshake.scopes))
        @hid = hid_for(@pending)
        @shown = shown_clock.generate(Time.current.to_f, purpose: @hid, expires_in: PendingHandshake.lifetime)
      end

      def create
        claimed = PendingHandshake.claim(hid_for(@pending))

        return refuse(t("handshakes.answered")) if claimed.nil?
        return redirect_to(@handshake.declined, allow_other_host: true) if params[:approve].blank?

        client = Client.approve!(@handshake, actor: current_actor)

        Event.record!(
          Event::CLIENT_APPROVED,
          actor: current_actor, client: client,
          name: client.name, resource: @handshake.resource
        )

        Consent.record!(
          actor: current_actor, client: client,
          scopes: @handshake.scopes, audience: [ @handshake.resource ]
        )

        Event.record!(
          Event::CONSENT_GRANTED,
          actor: current_actor, client: client,
          scopes: @handshake.scopes, audience: [ @handshake.resource ]
        )

        begin
          Namespace.claim!(@handshake, client: client, actor: current_actor)
        rescue Namespace::Taken => taken
          return refuse(taken.message)
        end

        hand_back(client, claimed)
      end

      private

        def joining_manage?
          @existing.present? && @existing.public? && @existing.approved_as?(@handshake) &&
            @handshake.resource == issuer.manage_resource && current_actor.manages?
        end

        def repeat?
          @existing.present? && @existing.public? && @existing.approved_as?(@handshake) &&
            (Namespace.prefixes(@handshake.scopes) - current_actor.scope_list).empty? &&
            Consent.covers?(
              actor: current_actor, client: @existing,
              scopes: @handshake.scopes, audience: [ @handshake.resource ]
            )
        end

        def repair(keeping: false)
          claimed = PendingHandshake.claim(hid_for(@pending))

          return refuse(t("handshakes.answered")) if claimed.nil?

          hand_back(@existing, claimed, keeping: keeping)
        end

        def hand_back(client, claimed, keeping: false)
          token = InitialAccessToken.mint!(
            actor: current_actor,
            client: client,
            parent: claimed,
            scopes: Scopes.join(@handshake.scopes),
            audience: [ @handshake.resource ],
            redirect_uri: @handshake.return_to,
            payload: ({ "keeping" => true } if keeping)
          )

          redirect_to @handshake.approved(token.secret, issuer: issuer.url), allow_other_host: true
        end

        def require_handshake
          @pending = opening || pending_handshake(params[:hid])

          return if performed?
          return refuse(t("handshakes.none_in_progress")) if @pending.nil?
          return refuse(t("handshakes.answered")) if @pending.consumed?

          @handshake = @pending.handshake
          @existing = Client.approved_for(@handshake.resource)
        end

        def opening
          return nil unless request.get? && params[:resource].present?

          handshake = Handshake.from_request(request)
          return refuse(handshake.refusal) unless handshake.usable?

          track_handshake!(handshake)
        end

        def require_replace_acknowledged
          return if params[:approve].blank? || params[:replace].present?
          return if Client.replacing(@existing, @handshake).empty?

          flash[:alert] = t("handshakes.replace_unacknowledged")
          redirect_to handshake_path(hid: params[:hid])
        end

        def require_wait
          return if params[:approve].blank? || waited?

          flash[:alert] = t("handshakes.too_soon")
          redirect_to handshake_path(hid: params[:hid])
        end

        def waited?
          shown = shown_clock.verified(params[:shown].to_s, purpose: params[:hid].to_s)

          shown.is_a?(Numeric) && Time.current.to_f - shown >= WAIT
        end

        def shown_clock
          Server.message_verifier("handshakes/shown")
        end

        def require_actor
          redirect_to login_path if current_actor.nil?
        end

        def require_pairing
          return if current_actor.owns?
          return repair(keeping: true) if joining_manage?

          unless current_actor.holds?(Scopes::HANDSHAKE)
            return refuse(t("handshakes.not_permitted"))
          end

          if @existing && @existing.approved_by_id != current_actor.id
            return refuse(t("handshakes.already_connected", resource: @handshake.resource))
          end

          withheld = current_actor.withheld(@handshake.scopes)
          return if withheld.empty?

          refuse(t("handshakes.beyond_account", scopes: Scopes.join(withheld)))
        end

        def published_beneath(prefixes)
          return {} if prefixes.empty?

          ResourceMetadata.new(@handshake.resource).descriptions.select do |scope, _|
            prefixes.any? { |prefix| scope.start_with?(prefix) && scope.length > prefix.length }
          end
        end

        def require_unclaimed_namespaces
          refusal = Namespace.refusal(@handshake)
          return if refusal.nil?

          @manage = manage_path if ::Rails.configuration.masks.manage

          refuse(refusal)
        end

        def refuse(description)
          @description = description

          render :refused, status: :bad_request
          nil
        end
    end
  end
end
