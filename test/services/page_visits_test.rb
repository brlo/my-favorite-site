require 'test_helper'

class PageVisitsTest < ActiveSupport::TestCase
  CHROME = Browser.new('Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36')
  # UA флота из логов: один и тот же стринг с сотен IP (см. ReaderQuality)
  FLEET_UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/154.0.0.0 Safari/537.36'
  GPTBOT = Browser.new('Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; GPTBot/1.4; +https://openai.com/gptbot)')

  setup do
    @day = Date.today.to_s
    clean_stats
  end

  teardown { clean_stats }

  test 'запрос человека попадает в строку «Люди», пишется язык и IP' do
    PageVisits.day_visit(browser: CHROME, ip: '10.0.0.1', lang: :ru)

    assert_equal '1', week_visits['Люди']
    assert_equal '0', week_visits['Подозрительные']
    assert_equal '0', week_visits['Поисковые боты']
    assert_equal '1', week_visits['Уникальные IP']
    assert_equal({ 'ru' => 1 }, PageVisits.day_langs(@day))
    assert_equal [['10.0.0.1', 1]], PageVisits.day_top_ips(@day)
  end

  test 'недельные счётчики для графиков отдаются числами по каждому дню' do
    PageVisits.day_visit(browser: CHROME, ip: '10.0.0.1', lang: :ru)

    counts = PageVisits.week_visits_counts

    assert_equal 7, counts['Люди'].size
    assert_equal 1, counts['Люди'].last
    assert_equal 1, counts['Уникальные IP'].last
    assert_equal 0, counts['Подозрительные'].last
    assert_equal 0, counts['Поисковые боты'].last
  end

  test 'дневные ключи топ IP и уникальных IP получают TTL, а не копятся вечно' do
    PageVisits.day_visit(browser: CHROME, ip: '10.0.0.8', lang: :ru)

    %w[zips uip].each do |prefix|
      ttl = ::RedisConnectionPool.ttl("#{prefix}#{@day}")
      assert_operator ttl, :>, 0, "#{prefix}: у ключа нет TTL"
      assert_operator ttl, :<=, PageVisits::TTL
    end
  end

  test 'day_count возвращает просмотры людей за сегодня, ничего не увеличивая' do
    assert_equal '0', PageVisits.day_count

    PageVisits.day_visit(browser: CHROME, ip: '10.0.0.1', lang: :ru)
    assert_equal '1', PageVisits.day_count

    # повторное чтение не двигает счётчики
    PageVisits.day_count
    assert_equal '1', week_visits['Люди']
  end

  test 'запрос бота попадает в строку ботов и в топ ботов с именем' do
    PageVisits.day_visit(browser: GPTBOT, ip: '10.0.0.9', lang: :ru)

    assert_equal '0', week_visits['Люди']
    assert_equal '1', week_visits['Поисковые боты']
    assert_equal({ 'ChatGPT' => 1 }, PageVisits.day_bots(@day))
    # боты не попадают ни в уникальные IP, ни в топ IP
    assert_equal '0', week_visits['Уникальные IP']
    assert_empty PageVisits.day_top_ips(@day)
  end

  test 'IP, превысивший дневной порог, уходит в «Подозрительные»' do
    limit = PageVisits::SUSPICIOUS_DAY_LIMIT
    (limit + 1).times { PageVisits.day_visit(browser: CHROME, ip: '10.0.0.2', lang: :ru) }

    assert_equal limit.to_s, week_visits['Люди']
    assert_equal '1', week_visits['Подозрительные']
    # уникальных адресов один, как ни крути счётчик запросов
    assert_equal '1', week_visits['Уникальные IP']
    # все не-боты видны в топ IP, включая подозрительных
    assert_equal [['10.0.0.2', limit + 1]], PageVisits.day_top_ips(@day)
  end

  test 'уникальные IP считаются по людям' do
    3.times { |i| PageVisits.day_visit(browser: CHROME, ip: "10.0.1.#{i}", lang: :en) }

    assert_equal '3', week_visits['Люди']
    assert_equal '3', week_visits['Уникальные IP']
    assert_equal({ 'en' => 3 }, PageVisits.day_langs(@day))
  end

  test 'маячок со статьёй двигает счётчик статьи и дневную статистику, бот — только ботов' do
    PageVisits.beacon_visit(page_id: 42, browser: CHROME, ip: '10.0.2.1', lang: :ru)
    PageVisits.beacon_visit(page_id: 42, browser: CHROME, ip: '10.0.2.2', lang: :ru)
    # повтор с того же IP в течение 12 часов не защитается
    PageVisits.beacon_visit(page_id: 42, browser: CHROME, ip: '10.0.2.1', lang: :ru)
    # бот счётчик статьи не двигает, в дневной статистике помечается ботом
    PageVisits.beacon_visit(page_id: 42, browser: GPTBOT, ip: '10.0.2.3', lang: :ru)

    assert_equal '2', PageVisits.page_count(42)
    assert_equal({ '42' => 2 }, PageVisits.day_top_pages(@day))
    assert_equal '3', week_visits['Люди']
    assert_equal '1', week_visits['Поисковые боты']
  end

  test 'маячок без статьи (page_id = 0) трогает только дневную статистику' do
    PageVisits.beacon_visit(page_id: 0, browser: CHROME, ip: '10.0.2.1', lang: :ru)

    assert_equal '1', week_visits['Люди']
    assert_empty PageVisits.day_top_pages(@day)
  end

  test 'токен маячка привязан к id страницы' do
    token = PageVisits.visit_token(42)

    assert PageVisits.valid_visit_token?(42, token)
    assert_not PageVisits.valid_visit_token?(43, token)
    assert_not PageVisits.valid_visit_token?(42, 'forged')
    assert_not PageVisits.valid_visit_token?(42, nil)
  end

  test 'отметка чтения считает уникальных читателей по IP и страницам' do
    PageVisits.touch_reading(42, ip: '10.0.3.1')
    PageVisits.touch_reading(42, ip: '10.0.3.1') # тот же читатель — не второй
    PageVisits.touch_reading(42, ip: '10.0.3.2')
    PageVisits.touch_reading(43, ip: '10.0.3.1')

    reading = PageVisits.reading_now

    assert_equal 2, reading.total_readers
    assert_equal [[42, 2], [43, 1]], reading.pages
    assert_equal 2, PageVisits.readers_count(42)
    assert_equal 1, PageVisits.readers_count(43)
  end

  test 'страны посетителей за день считаются по уникальным IP' do
    pool = ::RedisConnectionPool
    %w[10.0.9.1 10.0.9.2 10.0.9.3 10.0.9.4].each { |ip| pool.zincrby("zips#{@day}", 1, ip) }
    pool.expire("zips#{@day}", 3600)
    countries = { '10.0.9.1' => 'RU', '10.0.9.2' => 'RU', '10.0.9.3' => 'CN', '10.0.9.4' => nil }

    stubbing(::IpCountry, :country_for, ->(ip) { countries[ip] }) do
      # приватный адрес без страны в таблицу не попадает
      assert_equal [['RU', 2], ['CN', 1]], PageVisits.day_countries(@day)
    end
  end

  test 'старые отметки чтения не попадают в «Читают сейчас»' do
    old = Time.now.to_f - PageVisits::READING_WINDOW - 5
    ::RedisConnectionPool.zadd(PageVisits::READING_KEY, old, '42:old')

    assert_empty PageVisits.reading_now.pages
  end

  test 'маячок статьи отмечает чтение, а бот — нет' do
    PageVisits.beacon_visit(page_id: 42, browser: CHROME, ip: '10.0.3.3', lang: :ru)
    assert_equal [[42, 1]], PageVisits.reading_now.pages

    PageVisits.beacon_visit(page_id: 43, browser: GPTBOT, ip: '10.0.3.4', lang: :ru)
    assert_equal 1, PageVisits.reading_now.total_readers
  end

  test 'чтение книг Библии считается без главы' do
    beat('gen', '10.0.4.1')
    beat('gen', '10.0.4.2')
    beat('in', '10.0.4.1')

    reading = PageVisits.reading_now

    assert_equal 2, reading.total_readers
    assert_equal [['ru', 'gen', 2], ['ru', 'in', 1]], reading.bibles
    assert_empty reading.pages
  end

  test 'страны читающих собираются по странице и книге, не больше трёх' do
    countries = {
      '10.0.7.1' => 'RU', '10.0.7.2' => 'RU', '10.0.7.3' => 'DE',
      '10.0.7.4' => 'US', '10.0.7.5' => 'FR',
    }
    stubbing(::IpCountry, :country_for, ->(ip) { countries[ip] }) do
      countries.each_key { |ip| PageVisits.touch_reading(42, ip: ip) }
      beat('gen', '10.0.7.2', 'ru')
    end

    reading = PageVisits.reading_now

    assert_equal 5, reading.total_readers
    # RU — двое читателей, остальные по одному; показываем только три страны
    assert_equal ['RU', 'DE', 'FR'], reading.countries[[:page, 42]]
    assert_equal ['RU'], reading.countries[[:bible, 'ru', 'gen']]
  end

  test 'heartbeat главы считает читателей перевода с защитой от повторов' do
    beat('gen', '10.0.5.1', 'eng-nkjv')
    # тот же читатель в другой книге того же перевода — не второй
    beat('in', '10.0.5.1', 'eng-nkjv')
    beat('gen', '10.0.5.2', 'eng-nkjv')
    # другой перевод того же читателя считается отдельно
    beat('gen', '10.0.5.1', 'ru')

    assert_equal '2', PageVisits.bible_translation_count('eng-nkjv')
    assert_equal '1', PageVisits.bible_translation_count('ru')
    assert_equal({ 'eng-nkjv' => 2, 'ru' => 1 }, PageVisits.day_top_bibles(@day))
    assert_equal 2, PageVisits.bible_visits['eng-nkjv']
  end

  test 'неизвестная книга не двигает счётчик читателей перевода' do
    PageVisits.touch_bible_reading('nope', ip: '10.0.5.3', content_lang: 'eng-nkjv')

    assert_equal '0', PageVisits.bible_translation_count('eng-nkjv')
    assert_empty PageVisits.day_top_bibles(@day)
  end

  test 'язык перевода сохраняется в отметке чтения книги' do
    beat('gen', '10.0.4.10', 'eng-nkjv')
    beat('gen', '10.0.4.11', 'ru')

    assert_equal [['eng-nkjv', 'gen', 1], ['ru', 'gen', 1]], PageVisits.reading_now.bibles
  end

  test 'неизвестный язык перевода заменяется основным для интерфейса' do
    beat('gen', '10.0.4.12', 'nope')

    assert_equal [['ru', 'gen', 1]], PageVisits.reading_now.bibles
  end

  test 'один читатель статьи и Библии считается в общем счётчике один раз' do
    PageVisits.touch_reading(42, ip: '10.0.4.3')
    beat('gen', '10.0.4.3')

    reading = PageVisits.reading_now

    assert_equal 1, reading.total_readers
    assert_equal [[42, 1]], reading.pages
    assert_equal [['ru', 'gen', 1]], reading.bibles
  end

  test 'несуществующая книга Библии не попадает в «Читают сейчас»' do
    PageVisits.touch_bible_reading('nope', ip: '10.0.4.4')

    assert_empty PageVisits.reading_now.bibles
    assert_equal 0, PageVisits.reading_now.total_readers
  end

  test 'leave снимает отметку чтения книги' do
    beat('gen', '10.0.4.5')
    assert_equal [['ru', 'gen', 1]], PageVisits.reading_now.bibles

    PageVisits.clear_bible_reading('gen', ip: '10.0.4.5')
    assert_empty PageVisits.reading_now.bibles
  end

  test 'week_dates отдаёт семь дней включительно по сегодня' do
    dates = PageVisits.week_dates

    assert_equal 7, dates.size
    assert_equal 6.days.ago.to_date, dates.first
    assert_equal Date.today, dates.last
  end

  test 'week_bible_visits раскладывает читателей переводов по дням недели' do
    beat('gen', '10.0.6.1', 'eng-nkjv')
    beat('gen', '10.0.6.2', 'eng-nkjv')
    beat('gen', '10.0.6.3', 'ru')
    ::RedisConnectionPool.hincrby("btop#{Date.yesterday}", 'ru', 4)

    week = PageVisits.week_bible_visits

    assert_equal ::BIB_LANG_TO_LOCALE.keys.size, week.size
    assert_equal [0, 0, 0, 0, 0, 0, 2], week['eng-nkjv']
    assert_equal [0, 0, 0, 0, 0, 4, 1], week['ru']
    assert_equal 7, week['jp-ni'].size
  end

  test 'один heartbeat не делает читателем: робот открывает главу и уходит' do
    PageVisits.touch_bible_reading('gen', ip: '10.0.8.1', content_lang: 'eng-nkjv')

    assert_equal '0', PageVisits.bible_translation_count('eng-nkjv')
    assert_empty PageVisits.day_top_bibles(@day)
    assert_empty PageVisits.reading_now.bibles
  end

  test 'второй heartbeat той же страницы делает читателем' do
    PageVisits.touch_bible_reading('gen', ip: '10.0.8.2', content_lang: 'eng-nkjv')
    PageVisits.touch_bible_reading('gen', ip: '10.0.8.2', content_lang: 'eng-nkjv')

    assert_equal '1', PageVisits.bible_translation_count('eng-nkjv')
    assert_equal [['eng-nkjv', 'gen', 1]], PageVisits.reading_now.bibles
    assert_empty PageVisits.day_farm_bibles(@day)
  end

  test 'флот с одним UA на десятки IP не считается людьми' do
    mark_fleet_ua(FLEET_UA, '10.1.0')
    assert ReaderQuality.farm_ua?(FLEET_UA)

    PageVisits.beacon_visit(page_id: 0, browser: Browser.new(FLEET_UA), ip: '10.1.1.1', lang: :zh)

    assert_equal '0', week_visits['Люди']
    assert_equal '0', week_visits['Уникальные IP']
    # просмотр ушёл в отдельный счётчик автоматики
    assert_equal '1', week_visits['Автоматика']
    assert_empty PageVisits.day_top_ips(@day)
  end

  test 'читатель-автоматика не двигает счётчик переводов и виден отдельно' do
    mark_fleet_ua(FLEET_UA, '10.1.2')

    beat('gen', '10.1.3.1', 'jp-box', ua: FLEET_UA)

    assert_equal '0', PageVisits.bible_translation_count('jp-box')
    assert_empty PageVisits.day_top_bibles(@day)
    assert_empty PageVisits.reading_now.bibles
    assert_equal({ 'jp-box' => 1 }, PageVisits.day_farm_bibles(@day))
    assert_equal 1, PageVisits.day_farm_count(@day)
  end

  private

  # Два heartbeat'а страницы главы: с этого начинается читатель (см.
  # PageVisits::BIBLE_SESSION_BEATS), один сигнал только открывает сессию.
  def beat(book, ip, content_lang = nil, ua: nil)
    2.times do
      PageVisits.touch_bible_reading(book, ip: ip, content_lang: content_lang, ua: ua)
    end
  end

  # помечает UA как флот: UA пришёл с UA_FARM_IPS разных адресов
  def mark_fleet_ua(ua, prefix)
    (1..ReaderQuality::UA_FARM_IPS).each do |i|
      ReaderQuality.register_ua(ua, ip: "#{prefix}.#{i}")
    end
  end

  # значения строк сегодняшнего дня, ключи строками:
  # { 'Люди' => '5', 'Уникальные IP' => '5', ... }
  def week_visits
    PageVisits.week_visits
      .transform_keys(&:to_s)
      .transform_values { |by_day| by_day[@day] }
  end

  # стирает ключи статистики за сегодня, чтобы тесты не влияли друг на друга
  def clean_stats
    keys = %w[vis o-vis s-vis b-vis uip bots zips langs top].map { |name| "#{name}#{@day}" }
    keys << "ipvis#{@day}:10.0.0.1" << "ipvis#{@day}:10.0.0.2" << "ipvis#{@day}:10.0.0.9"
    keys << "vis:42" << "vis:42=10.0.2.1" << "vis:42=10.0.2.2" << "vis:42=10.0.2.3"
    keys << ::PageVisits::READING_KEY
    keys.concat(bible_stat_keys)
    keys.concat(automation_keys)
    (0..2).each { |i| keys << "ipvis#{@day}:10.0.1.#{i}" }
    (1..3).each { |i| keys << "ipvis#{@day}:10.0.2.#{i}" }
    ::RedisConnectionPool.del(keys)
  end

  # счётчики переводов и метки «уже учтён»: их заводят все тесты с heartbeat'ом главы
  def bible_stat_keys
    ::RedisConnectionPool.pool.with do |redis|
      redis.keys('vis:b:*') + redis.keys('bvis:*') + redis.keys('bs:*') +
        redis.keys("#{::PageVisits::BIBLE_VISITS_DAY_PREFIX}#{@day}") +
        redis.keys("#{::PageVisits::BIBLE_VISITS_DAY_PREFIX}#{Date.yesterday}")
    end
  end

  # ключи автоматики и «паспорта UA» из ReaderQuality
  def automation_keys
    ::RedisConnectionPool.pool.with do |redis|
      redis.keys("brs:*") + redis.keys("uaf*") + redis.keys("f-vis*") +
        redis.keys("fb-vis*") + redis.keys("fbtop*") + redis.keys("flangs*")
    end
  end
end
