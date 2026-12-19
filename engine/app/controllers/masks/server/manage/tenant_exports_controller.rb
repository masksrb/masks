module Masks
  module Server
    module Manage
      class TenantExportsController < ApplicationController
        def show
          download = Declared::Download.open(params[:token], tenant: current_tenant)
          return head(:not_found) if download.nil?

          exporter = download.exporter
          return head(:forbidden) unless exporter&.owns? && current_actor&.id == exporter.id
          return if download.secrets && !reauthenticated!(nil, t("tenant_export.again"), back: manage_path(path: "settings"))

          export = Declared::Export.new(current_tenant, secrets: download.secrets)
          body = export.to_yaml

          Event.record!(Event::TENANT_EXPORTED, actor: nil, by: exporter, secrets: download.secrets)

          response.headers["Cache-Control"] = "no-store"
          response.headers["X-Content-Type-Options"] = "nosniff"
          send_data body, filename: export.filename, type: "application/yaml", disposition: "attachment"
        end
      end
    end
  end
end
