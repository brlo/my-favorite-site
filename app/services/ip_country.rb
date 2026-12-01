require 'maxmind/db'

# Страна по IP для админской сводки. Читает локальную базу в формате GeoLite2
# (storage/geo/user-country.mmdb; качается скриптом script/geo/update_country_db.rb).
# Если базы нет или адрес ей неизвестен — возвращает nil, и сводка показывает голый IP.
class IpCountry
  class << self
    # ISO-код страны ('RU') или nil
    def country_for(ip)
      address = ip.to_s
      return nil if address.blank?

      record = reader&.get(address)
      record&.dig('country', 'iso_code').presence
    rescue StandardError => e
      warn_once(e)
      nil
    end

    # Читатель базы: открывается один раз на процесс. После скачивания базы
    # на работающем сервере нужен reset! (или рестарт).
    def reader
      return @reader if defined?(@reader)

      @reader = File.exist?(db_path) ? MaxMind::DB.new(db_path.to_s) : nil
    end

    def db_path
      Rails.root.join('storage/geo/user-country.mmdb')
    end

    def reset!
      @reader = nil
      @warned = false
    end

    private

    # Ошибку базы пишем один раз: сводка запрашивает пачку IP и иначе засыплет лог
    def warn_once(error)
      return if @warned

      @warned = true
      Rails.logger.warn("IpCountry: страна по IP не определена: #{error.class}: #{error.message}")
    end
  end
end
