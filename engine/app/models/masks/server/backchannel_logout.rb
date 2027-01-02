module Masks
  module Server
    module BackchannelLogout
      class Refused < StandardError; end

      ABOVE = "".freeze

      def self.announce(session)
        origin = session.origin.presence || Current.origin.presence || session.tenant.public_origin

        return if origin.blank?

        session.relying_parties.find_each do |client|
          told(session, client).each do |organization|
            BackchannelLogoutJob.perform_later(
              client_id: client.client_id,
              subject: Subjects.for(session.actor, client),
              actor: session.actor.uuid,
              sid: session.uuid,
              origin: origin,
              organization: organization.presence,
              above: organization == ABOVE
            )
          end
        end

        SamlParticipation.claim!(session.saml_participations).each do |participation|
          SamlLogoutJob.perform_later(
            client_id: participation.client.client_id,
            name_id: participation.name_id,
            name_id_format: participation.name_id_format,
            session_index: participation.session_index,
            actor: session.actor.uuid,
            origin: origin
          )
        end
      end

      def self.told(session, client)
        return [ nil ] unless Addressing.pattern?(client.backchannel_logout_uri)

        held = Token.where(session_id: session.id, client_id: client.id)
        above = client.logout_address(above: true).present? && held.exists?(organization_id: nil)

        Organization.active.where(id: held.where.not(organization_id: nil).select(:organization_id)).pluck(:key) +
          (above ? [ ABOVE ] : [])
      end

      def self.deliver!(client, token, organization: nil, above: false)
        address = client.logout_address(organization, above: above)

        return false if address.nil?

        uri = URI.parse(address)

        response = Outbound.post(uri, { logout_token: token }, address: routable!(client, uri))

        return true if response.is_a?(Net::HTTPSuccess)

        raise Refused, "#{client.name} answered #{response.code}"
      rescue *Outbound::UNREADABLE, URI::InvalidURIError => e
        raise Refused, "#{client.name} could not be reached: #{e.class}"
      end

      def self.deliver_saml!(sign_off)
        client = sign_off.client
        uri = URI.parse(sign_off.destination)

        response = Outbound.post(uri, { SAMLRequest: sign_off.encoded }, address: routable!(client, uri))

        return true if response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPRedirection)

        raise Refused, "#{client.name} answered #{response.code}"
      rescue *Outbound::UNREADABLE, URI::InvalidURIError => e
        raise Refused, "#{client.name} could not be reached: #{e.class}"
      end

      def self.routable!(client, uri)
        return if ::Rails.env.local?

        raise Refused, "#{client.name} is not reachable over http" unless uri.is_a?(URI::HTTP)

        Outbound.vetted(uri) || raise(Refused, "#{client.name} resolves to an address this server will not call")
      end
    end
  end
end
