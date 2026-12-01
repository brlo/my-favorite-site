require "active_support/core_ext/integer/time"

Rails.application.configure do
  config.web_console.permissions = '172.23.0.0/16'
  # Settings specified here will take precedence over those in config/application.rb.
  # config.logger = Logger.new(STDOUT)
  # config.log_level = :debug

  # In the development environment your application's code is reloaded any time
  # it changes. This slows down response time but is perfect for development
  # since you don't have to restart the web server when you make code changes.
  config.cache_classes = false

  # Do not eager load code on boot.
  config.eager_load = false

  # Show full error reports.
  config.consider_all_requests_local = true
  config.action_dispatch.show_exceptions = :none

  # Enable server timing
  config.server_timing = true

  # Enable/disable caching. By default caching is disabled.
  # Run rails dev:cache to toggle caching.
  if Rails.root.join("tmp/caching-dev.txt").exist?
    config.action_controller.perform_caching = true
    config.action_controller.enable_fragment_cache_logging = true

    config.cache_store = :memory_store, { size: 64.megabytes }
    config.public_file_server.headers = {
      "Cache-Control" => "public, max-age=#{2.days.to_i}"
    }
  else
    config.action_controller.perform_caching = false

    config.cache_store = :null_store
  end

  # # Store uploaded files on the local file system (see config/storage.yml for options).
  # config.active_storage.service = :local

  # Don't care if the mailer can't send.
  config.action_mailer.raise_delivery_errors = false

  config.action_mailer.perform_caching = false

  # Print deprecation notices to the Rails logger.
  config.active_support.deprecation = :log

  # Raise exceptions for disallowed deprecations.
  config.active_support.disallowed_deprecation = :raise

  # Tell Active Support which deprecation messages to disallow.
  config.active_support.disallowed_deprecation_warnings = []

  # Raise an error on page load if there are pending migrations.
  config.active_record.migration_error = :page_load

  # Highlight code that triggered database queries in logs.
  config.active_record.verbose_query_logs = true

  # Suppress logger output for asset requests.
  config.assets.quiet = false

  # config.assets.debug = true
  # config.assets.quiet = true
  # config.assets.compile = true

  # Raises error for missing translations.
  # config.i18n.raise_on_missing_translations = true

  # Annotate rendered view with file names.
  # config.action_view.annotate_rendered_view_with_filenames = true

  # Разработка приложения в браузере: Vite проксирует /cable на Rails,
  # Origin остаётся http://localhost:5174. Сам чат пускается по тикету.
  config.action_cable.allowed_request_origins = [
    'http://localhost:5174',
    'http://127.0.0.1:5174',
    'https://localhost',
    'capacitor://localhost'
  ]

  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = {
    database: { writing: :queue, reading: :queue }
  }
end
