module Masks
  module Server
    class PasskeysController < ApplicationController
      HELD = "passkey_registration".freeze

      before_action :require_actor
      before_action :require_fresh_sign_in, except: :update

      def create
        held = session.delete(HELD)

        return refuse(t("passkeys.expired")) if held.blank?
        return refuse(t("passkeys.crowded")) if Passkey.crowded?(current_actor)

        enrollment = RelyingParty.for.verify_registration(attestation, held)

        Passkey.register!(actor: current_actor, enrollment: enrollment, policy: policy, name: params[:name])

        redirect_to root_path, notice: t("passkeys.added")
      rescue Passkey::Refused => refusal
        refuse([ t("passkeys.refused.#{refusal.reason.tr("-", "_")}"), accepted ].compact.join(" "))
      rescue WebAuthn::Error, COSE::Error, ActiveRecord::RecordInvalid, JSON::ParserError
        refuse(t("passkeys.unusable"))
      end

      def challenge
        held = RelyingParty.for.registration_options(current_actor)

        session[HELD] = held.challenge

        render json: held.as_json
      end

      def update
        return refuse(t("passkeys.unknown")) if passkey.nil?
        return refuse(t("passkeys.unnamed", limit: Passkey::NAME_LIMIT)) unless passkey.update(name: params[:name])

        Event.record!(Event::PASSKEY_RENAMED, actor: current_actor, passkey: passkey.name)

        redirect_to root_path(anchor: "passkeys"), notice: t("passkeys.renamed")
      end

      def destroy
        return refuse(t("passkeys.unknown")) if passkey.nil?
        return refuse(t("passkeys.last_way_in")) if current_actor.last_way_in?(passkey)

        passkey.destroy!

        Event.record!(Event::PASSKEY_REMOVED, actor: current_actor, passkey: passkey.name)

        redirect_to root_path, notice: t("passkeys.removed")
      end

      private

        def passkey
          @passkey ||= Passkey.find_by(id: params[:id], actor_id: current_actor.id)
        end

        def require_actor
          redirect_to login_path unless current_actor
        end

        def require_fresh_sign_in
          return if current_session.fresh?
          return reauthenticated!("passkeys", t("passkeys.again")) unless request.format.json?

          sign_out
          render json: { "redirectTo" => login_path(return_to: root_path(anchor: "passkeys")) }, status: :unauthorized
        end

        def policy
          @policy ||= SignInPolicy.for(tenant: current_tenant)
        end

        def accepted
          names = policy.passkey_model_names

          t("passkeys.refused.accepted", models: names.to_sentence) if names.any?
        end

        def attestation
          JSON.parse(params.require(:credential))
        end

        def refuse(message)
          redirect_to root_path, alert: message
        end
    end
  end
end
