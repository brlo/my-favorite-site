# frozen_string_literal: true

# Загрузка локальной базы стран по IP для сводки админки (IpCountry).
# Источник — sapics/ip-location-db, база user-country: формат GeoLite2 mmdb,
# IPv4+IPv6, лицензия PDDL (можно пользоваться без аккаунта и без атрибуции).
#
# Запуск в контейнере:
#   docker exec bibleox bash -lc 'cd /app && bin/rails runner script/geo/update_country_db.rb'
#
# Файл лежит в storage/geo (в .gitignore), деплой его не трогает. Адреса меняются
# медленно, поэтому обновлять раз в месяц-два; без файла сводка показывает просто IP.

require 'net/http'
require 'digest'
require 'fileutils'

SOURCE = 'https://github.com/sapics/ip-location-db/releases/download/latest/user-country.mmdb'
CHECKSUM = 'https://github.com/sapics/ip-location-db/releases/download/checksum/user-country.mmdb.sha256'
TARGET = Rails.root.join('storage/geo/user-country.mmdb')

# Файл весит ~8 МБ; меньше мегабайта — значит скачалась заглушка или обрезанный ответ
MIN_SIZE = 1_000_000

# Скачать по HTTPS, разворачивая редиректы GitHub Releases
def download(url, limit: 5)
  raise "слишком много редиректов: #{url}" if limit <= 0

  uri = URI(url)
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                             open_timeout: 15, read_timeout: 120) do |http|
    http.get(uri.request_uri)
  end

  case response
  when Net::HTTPSuccess then response.body
  when Net::HTTPRedirection then download(URI.join(url, response['location']).to_s, limit: limit - 1)
  else abort("не удалось скачать #{url}: HTTP #{response.code}")
  end
end

body = download(SOURCE)
abort("файл подозрительно маленький: #{body.bytesize} байт") if body.bytesize < MIN_SIZE

expected = download(CHECKSUM).split.first
actual = Digest::SHA256.hexdigest(body)
abort("контрольная сумма не совпала: ожидалась #{expected}, получена #{actual}") unless expected == actual

FileUtils.mkdir_p(TARGET.dirname)
tmp = "#{TARGET}.tmp"
File.binwrite(tmp, body)
File.rename(tmp, TARGET)

puts "База обновлена: #{TARGET} (#{(body.bytesize / 1024.0 / 1024).round(1)} МБ)"
