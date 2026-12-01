require 'test_helper'

class IpCountryTest < ActiveSupport::TestCase
  # Заглушка читателя базы: отдаёт запись в формате GeoLite2 по таблице IP => код
  class FakeReader
    def initialize(countries = {})
      @countries = countries
    end

    def get(ip)
      code = @countries[ip]
      code ? { 'country' => { 'iso_code' => code } } : nil
    end
  end

  teardown { ::IpCountry.reset! }

  test 'возвращает ISO-код страны из базы' do
    stubbing(::IpCountry, :reader, FakeReader.new('77.88.55.66' => 'RU')) do
      assert_equal 'RU', ::IpCountry.country_for('77.88.55.66')
      assert_nil ::IpCountry.country_for('10.0.0.1')
      assert_nil ::IpCountry.country_for('')
      assert_nil ::IpCountry.country_for(nil)
    end
  end

  test 'битая база не роняет страницу' do
    broken = Object.new
    def broken.get(_ip) = raise('битая база')

    stubbing(::IpCountry, :reader, broken) do
      assert_nil ::IpCountry.country_for('77.88.55.66')
    end
  end

  test 'без файла базы страна не определяется' do
    ::IpCountry.reset!

    stubbing(::IpCountry, :db_path, Rails.root.join('tmp/nonexistent-country.mmdb')) do
      assert_nil ::IpCountry.country_for('77.88.55.66')
    end
  end
end
