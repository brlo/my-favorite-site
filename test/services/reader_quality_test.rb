require 'test_helper'

class ReaderQualityTest < ActiveSupport::TestCase
  CHROME = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36'
  FLEET_UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/154.0.0.0 Safari/537.36'
  PAGE = 'https://bibleox.com/ru/jp-box/gen/1'

  setup { clean_keys }
  teardown { clean_keys }

  test 'UA с десятков разных IP помечается флотом' do
    (1...ReaderQuality::UA_FARM_IPS).each { |i| ReaderQuality.register_ua(FLEET_UA, ip: "10.2.0.#{i}") }
    assert_not ReaderQuality.farm_ua?(FLEET_UA), 'порог ещё не набран'

    assert ReaderQuality.register_ua(FLEET_UA, ip: '10.2.0.200')
    assert ReaderQuality.farm_ua?(FLEET_UA)
  end

  test 'повтор того же IP не приближает UA к порогу' do
    ReaderQuality::UA_FARM_IPS.times { ReaderQuality.register_ua(FLEET_UA, ip: '10.2.1.1') }

    assert_not ReaderQuality.farm_ua?(FLEET_UA)
  end

  test 'первый сигнал без истории похож на человека' do
    assert_equal 0, ReaderQuality.score(ip: '10.2.2.1', referer: PAGE)
    assert_not ReaderQuality.farm?(ip: '10.2.2.1', ua: CHROME, referer: PAGE)
  end

  test 'смена языка интерфейса даёт баллы за автоматику' do
    ReaderQuality.score(ip: '10.2.3.1', referer: 'https://bibleox.com/ru/jp-box/gen/1')
    points = ReaderQuality.score(ip: '10.2.3.1', referer: 'https://bibleox.com/zh-Hans/jp-box/gen/1')

    assert_equal ReaderQuality::WEIGHTS[:locale_switch], points
  end

  test 'прыжок между переводами и книгами даёт баллы' do
    ReaderQuality.score(ip: '10.2.4.1', referer: 'https://bibleox.com/ru/jp-box/gen/1')
    points = ReaderQuality.score(ip: '10.2.4.1', referer: 'https://bibleox.com/ru/jp-ni/in/3')

    assert_equal ReaderQuality::WEIGHTS[:translation_jump] + ReaderQuality::WEIGHTS[:book_jump], points
  end

  test 'чтение той же книги того же перевода баллов не даёт' do
    ReaderQuality.score(ip: '10.2.5.1', referer: 'https://bibleox.com/ru/jp-box/ps/1')
    points = ReaderQuality.score(ip: '10.2.5.1', referer: 'https://bibleox.com/ru/jp-box/ps/2')

    assert_equal 0, points
  end

  test 'паспорт флота вместе со сменой локали — уже автоматика' do
    (1..ReaderQuality::UA_FARM_IPS).each { |i| ReaderQuality.register_ua(FLEET_UA, ip: "10.2.6.#{i}") }

    ReaderQuality.score(ip: '10.2.7.1', referer: 'https://bibleox.com/ru/jp-box/gen/1')
    assert ReaderQuality.farm?(ip: '10.2.7.1', ua: FLEET_UA, referer: 'https://bibleox.com/zh-Hans/jp-box/gen/1')
  end

  test 'человек с одной локалью и одной книгой автоматикой не считается' do
    ReaderQuality.score(ip: '10.2.8.1', referer: 'https://bibleox.com/ru/jp-box/ps/1')
    points = ReaderQuality.score(ip: '10.2.8.1', referer: 'https://bibleox.com/ru/jp-box/ps/2')

    assert_equal 0, points
    assert_not ReaderQuality.farm?(ip: '10.2.8.1', ua: CHROME, referer: 'https://bibleox.com/ru/jp-box/ps/3')
  end

  test 'пустой UA ботом не помечается' do
    assert_not ReaderQuality.register_ua('', ip: '10.2.9.1')
    assert_not ReaderQuality.farm_ua?('')
    assert_equal 0, ReaderQuality.score(ip: '', referer: nil)
  end

  private

  def clean_keys
    keys = ::RedisConnectionPool.pool.with do |redis|
      redis.keys('brs:*') + redis.keys('uaf*')
    end
    ::RedisConnectionPool.del(keys)
  end
end
