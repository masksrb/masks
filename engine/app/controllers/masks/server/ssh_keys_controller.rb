module Masks
  module Server
    class SshKeysController < ApplicationController
      ANCHOR = "ssh-keys".freeze

      before_action :require_actor

      def create
        return redirect_to root_path, alert: t("ssh_keys.not_offered") unless SshKey.offered?
        return unless reauthenticated!(ANCHOR, t("ssh_keys.again"))

        held = SshKey.add!(actor: current_actor, text: params[:public_key], name: params[:name])

        Event.record!(Event::SSH_KEY_ADDED, actor: current_actor, name: held.name, fingerprint: held.fingerprint)

        redirect_to root_path(anchor: ANCHOR), notice: t("ssh_keys.added", name: held.name)
      rescue SshKey::Refused => e
        redirect_to root_path(anchor: ANCHOR), alert: t("ssh_keys.refused.#{e.reason}", most: SshKey::MOST, limit: SshKey::NAME_LIMIT)
      end

      def destroy
        held = SshKey.find_by(id: params[:id].to_s[/\A\d+\z/], actor_id: current_actor.id)

        return redirect_to root_path(anchor: ANCHOR), alert: t("ssh_keys.unknown") if held.nil?

        held.destroy!

        Event.record!(Event::SSH_KEY_REMOVED, actor: current_actor, name: held.name, fingerprint: held.fingerprint)

        redirect_to root_path(anchor: ANCHOR), notice: t("ssh_keys.removed", name: held.name)
      end

      private

        def require_actor
          redirect_to login_path unless current_actor
        end
    end
  end
end
