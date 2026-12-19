module Masks
  module Server
    class ProfilesController < ApplicationController
      before_action :require_actor

      def update
        return refuse(t("profiles.directed")) if current_actor.directed?
        return refuse(t("profiles.login_name")) if !kept_nickname? && current_actor.login_name_kept?
        return unless kept_nickname? || reauthenticated!("profile", t("profiles.again"))

        current_actor.assign_attributes(profile)
        current_actor.fill_profile(fields) if fields.any?
        changed = current_actor.changed - %w[profile_values] + changed_fields

        return refuse(t("profiles.invalid", errors: current_actor.errors.full_messages.to_sentence)) unless current_actor.save

        Event.record!(Event::ACTOR_UPDATED, actor: current_actor, changed: changed) if changed.any?

        redirect_to root_path(anchor: "profile"), notice: t("profiles.updated")
      end

      private

        def profile
          params.permit(:name, :nickname).to_h.transform_values { |value| value.strip.presence }
        end

        def fields
          @fields ||= begin
            given = params[:fields].respond_to?(:permit!) ? params[:fields].to_unsafe_h : {}

            ProfileField.self_service.where(key: given.keys).to_h do |field|
              value = given[field.key].to_s

              [ field.key, field.multiple? ? value.split(/[\r\n]+/) : value ]
            end
          end
        end

        def changed_fields
          before = current_actor.profile_values_in_database || {}

          fields.keys.reject { |key| before[key] == current_actor.profile_values[key] }
        end

        def kept_nickname?
          !profile.key?("nickname") || profile["nickname"] == current_actor.nickname
        end

        def require_actor
          redirect_to login_path unless current_actor
        end

        def refuse(message)
          redirect_to root_path(anchor: "profile"), alert: message
        end
    end
  end
end
