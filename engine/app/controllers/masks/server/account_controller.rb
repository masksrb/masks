module Masks
  module Server
    class AccountController < ApplicationController
      RECENT = 20

      def index
        @actor = current_actor

        return redirect_to login_path if @actor.nil?

        @apps = Apps.held_by(@actor)
        @app_passwords = AppPassword.live.where(actor: @actor).includes(:client).newest_first.to_a
        @app_password_clients = AppPassword.offered(@actor)
        @app_password = flash[:app_password]
        @ssh_keys = @actor.ssh_keys.to_a
        @ssh_keys_offered = SshKey.offered?
        @profile_fields = ProfileField.self_service.listed.to_a
        @launchable = Apps.launchable(@actor, issuer)
        @invitations = @actor.memberships.outstanding.joins(:organization).merge(Organization.active)
                             .includes(:organization, :invited_by).order("organizations.name").to_a
        @memberships = @actor.memberships.live.to_a
        ActiveRecord::Associations::Preloader.new(records: @memberships.map(&:organization), associations: { memberships: [ :actor, :invited_by ] }).call
        @connections = Connection.live.where(actor: @actor).includes(:provider, live_delegations: :client).order(:created_at)
        @linkable = Linking.offered(@actor)
        @code_factors = CodeFactors::FACTORS.select do |factor|
          CodeFactors.held?(@actor, factor) || CodeFactors.offered?(@actor, factor)
        end
        @passkeys = Passkey.where(actor: @actor).includes(:authenticator).newest_first
        @passkey_policy = SignInPolicy.for(tenant: current_tenant)
        @devices = @actor.devices.newest_first
        @trusted = DeviceFactor.live.where(actor: @actor).pluck(:device_id).to_set
        @live = Session.live.where(device_id: @devices.map(&:id)).pluck(:device_id).to_set
        @approver = DeviceFactor.satisfied?(device: current_device, actor: @actor)
        @approving = @approver && SignInApproval.waiting.find_by(id: session[SignInApprovalsController::HELD], actor_id: @actor.id)
        @events = Event.where(actor: @actor).newest_first.includes(:device).limit(RECENT)
        @fresh = current_session.fresh?
        @authenticator = AuthenticatorApp.offered?(@actor)
        @authenticator_secret = AuthenticatorApp.setup_secret(session, @actor) if @authenticator && @fresh && !@actor.otp?
        @backup_codes = flash[:backup_codes]
        @pending_addresses = Addresses.pending(session, @actor)
        @directed = @actor.directed?
        @refusal = refusal(@actor)
      end

      def destroy
        actor = current_actor

        return redirect_to login_path if actor.nil?

        refused = refusal(actor)
        return refuse(t("account_deletion.#{refused}")) if refused

        return unless reauthenticated!("delete", t("account_deletion.again"))

        return refuse(t("account_deletion.mismatch")) unless params[:confirm].to_s.strip.casecmp?(actor.identifier.to_s)

        held = { uuid: actor.uuid, identifier: actor.identifier, reason: "account" }

        sign_out
        actor.destroy!

        Event.record!(Event::ACTOR_DELETED, by: nil, **held)

        redirect_to login_path, notice: t("account_deletion.deleted")
      end

      private

        def refusal(actor)
          return :manager if actor.last_manager?

          :provisioned if actor.directed?
        end

        def refuse(message)
          redirect_to root_path(anchor: "delete"), alert: message
        end
    end
  end
end
