require "active_support/core_ext/integer/time"

settings = YAML.safe_load(
  ::File.read(
    "config/settings.yml"
  ),
  aliases: true
)[Rails.env]

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.cache_classes = true

  # Eager load code on boot. This eager loads most of Rails and
  # your application in memory, allowing both threaded web servers
  # and those relying on copy on write to perform better.
  # Rake tasks automatically ignore this option for performance.
  config.eager_load = true

  # Full error reports are disabled and caching is turned on.
  config.consider_all_requests_local       = false
  config.action_controller.perform_caching = true

  # Ensures that a master key has been made available in either ENV["RAILS_MASTER_KEY"]
  # or in config/master.key. This key is used to decrypt credentials (and other encrypted files).
  # config.require_master_key = true

  # Disable serving static files from the `/public` folder by default since
  # Apache or NGINX already handles this.
  config.public_file_server.enabled = ENV["RAILS_SERVE_STATIC_FILES"].present?

  # Compress CSS using a preprocessor.
  config.assets.css_compressor = nil
  # config.assets.css_compressor = :sass
  # config.assets.js_compressor = :uglifier
  # config.assets.js_compressor = :terser

  # Do not fallback to assets pipeline if a precompiled asset is missed.
  config.assets.compile = false
  config.public_file_server.enabled = false

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  config.asset_host = "res.bibleox.com"
  # config.action_controller.asset_host = "res.bibleox.com"

  # Specifies the header that your server uses for sending files.
  # config.action_dispatch.x_sendfile_header = "X-Sendfile" # for Apache
  # config.action_dispatch.x_sendfile_header = "X-Accel-Redirect" # for NGINX

  # # Store uploaded files on the local file system (see config/storage.yml for options).
  # config.active_storage.service = :local

  # Mount Action Cable outside main process or domain.
  # config.action_cable.mount_path = nil
  # config.action_cable.url = "wss://example.com/cable"
  #
  # Мобильное приложение Capacitor живёт на https://localhost; через шлюз
  # и по IP приходят собственные Origin. Сам чат из приложения пускается
  # только по тикету (ApplicationCable::Connection), но handshake ActionCable
  # должен пропустить эти Origin.
  config.action_cable.allowed_request_origins = [
    'https://localhost',
    'capacitor://localhost',
    'https://bibleox.com',
    'https://in.bibleox.com',
    'https://5.253.30.241',
    'https://cdn.bibleox.com'
  ]

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  # config.force_ssl = true

  # Include generic and useful information about system operation, but avoid logging too much
  # information to avoid inadvertent exposure of personally identifiable information (PII).
  config.log_level = :info

  # Prepend all log lines with the following tags.
  config.log_tags = [ :request_id ]

  # Use a different cache store in production.
  # config.cache_store = :mem_cache_store
  config.cache_store = :redis_cache_store, {
    url: settings['redis']['rails_cache_url'],
    # connect_timeout: 2.0,
    # read_timeout: 2.0,
    # write_timeout: 2.0,

    # namespace: 'rails_cache',        # изолируем кэш Rails от твоих данных
    compress: true,                  # сжимаем большие значения
    compress_threshold: 1.kilobyte,
    expires_in: 1.day,               # TTL по умолчанию
    # pool_size: 5,
    # pool_timeout: 2
  }

  # Use a real queuing backend for Active Job (and separate queues per environment).
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = {
    database: { writing: :queue, reading: :queue }
  }
  # config.active_job.queue_name_prefix = "bibleox_production"

  config.action_mailer.perform_caching = false

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false
  #
  # https://godocs.unisender.ru/smtp-api
  # config.action_mailer.delivery_method = :smtp
  # config.action_mailer.smtp_settings = {
  #   address:   'smtp.go2.unisender.ru', # Адрес их SMTP сервера
  #   port:      465,
  #   user_name: settings.dig('email', 'username'), # Ваш логин
  #   password:  settings.dig('email', 'key'), # Ваш пароль/API ключ
  #   authentication: :plain,
  #   ssl: true,
  #   tls: false
  # }

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  # config.i18n.fallbacks = true

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Use default logging formatter so that PID and timestamp are not suppressed.
  config.log_formatter = ::Logger::Formatter.new

  # Use a different logger for distributed setups.
  # require "syslog/logger"
  # config.logger = ActiveSupport::TaggedLogging.new(Syslog::Logger.new "app-name")

  # # if ENV["RAILS_LOG_TO_STDOUT"].present?
  #   logger           = ActiveSupport::Logger.new(STDOUT)
  #   logger.formatter = config.log_formatter
  #   config.logger    = ActiveSupport::TaggedLogging.new(logger)
  # # end

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false
end
