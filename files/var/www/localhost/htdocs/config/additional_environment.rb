# Use the Inline adapter for Active Job so that /admin/info does not warn
# about the default (dev/test) queue adapter in production.
#
# Jobs run synchronously within the request. Mail is delivered to the local
# MTA (postfix, localhost:25), so the blocking impact is minimal. A persistent
# queue (e.g. Sidekiq + Redis) can be adopted later if needed.
config.active_job.queue_adapter = :inline
