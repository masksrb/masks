threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

if ENV["RAILS_ENV"] == "production"
  require "concurrent"

  worker_count = Integer(ENV.fetch("WEB_CONCURRENCY") { Concurrent.available_processor_count.floor.clamp(1, 4) })

  if worker_count > 1
    workers worker_count
    preload_app!

    before_fork { Masks::Server::RequestMetrics.share }
  end
end

port ENV.fetch("PORT", 3000)

plugin :tmp_restart
plugin :masks_ldap

plugin :solid_queue if Masks.to_bool(ENV["MASKS_JOBS_IN_WEB_SERVER"], default: true)

pidfile ENV["PIDFILE"] if ENV["PIDFILE"]
