module Masks
  module Server
    class Metrics
      HOUR = 1.hour

      GAUGES = {
        "masks_actors" => "Accounts in the tenant.",
        "masks_sessions_live" => "Sessions that have not ended.",
        "masks_sign_ins_last_hour" => "Sessions started in the last hour.",
        "masks_sign_ins_refused_last_hour" => "Sign-ins refused in the last hour.",
        "masks_access_tokens_last_hour" => "Access tokens issued in the last hour."
      }.freeze

      def to_s
        tenants = Tenant.active.order(:subdomain).to_a
        held = tenants.filter_map { |tenant| (counts = counted(tenant)) && [ tenant.subdomain, counts ] }

        lines = [ gauge("masks_tenants", "Tenants this server serves.", [ [ nil, tenants.size ] ]) ]
        GAUGES.each { |name, help| lines << gauge(name, help, held.map { |subdomain, counts| [ subdomain, counts.fetch(name) ] }) }
        lines.concat(jobs)
        lines << RequestMetrics.to_s

        lines.join("\n") + "\n"
      end

      private

        def counted(tenant)
          Tenancy.switch(tenant) { counts }
        rescue ActiveRecord::ActiveRecordError
          nil
        end

        def counts
          since = HOUR.ago

          {
            "masks_actors" => Actor.count,
            "masks_sessions_live" => Session.live.count,
            "masks_sign_ins_last_hour" => event_count(Event::SESSION_STARTED, since),
            "masks_sign_ins_refused_last_hour" => event_count(Event::LOGIN_REFUSED, since),
            "masks_access_tokens_last_hour" => AccessToken.where(created_at: since..).count
          }
        end

        def event_count(action, since)
          Event.where(action: action, created_at: since..).count
        end

        def jobs
          return [] unless Queue.run?

          [
            gauge("masks_jobs_failed_last_day", "Kinds of background job that failed in the last day.",
                  [ [ nil, Queue.failing_jobs.size ] ]),
            gauge("masks_jobs_waiting", "Background jobs ready to run and not yet picked up.",
                  [ [ nil, SolidQueue::ReadyExecution.count ] ])
          ]
        end

        def gauge(name, help, samples)
          rows = samples.map do |tenant, value|
            labels = tenant ? %({tenant="#{tenant.to_s.gsub(/["\\\n]/, "_")}"}) : ""
            "#{name}#{labels} #{value}"
          end

          [ "# HELP #{name} #{help}", "# TYPE #{name} gauge", *rows ].join("\n")
        end
    end
  end
end
