require 'test_helper'

class Admin::DashboardControllerTest < ActionDispatch::IntegrationTest
  setup do
    clean_reading
    @editor = create_user(privs: { 'pages_read' => true })
    sign_in(@editor)
    @today = Date.today.to_s
    @yday = Date.yesterday.to_s
    clean_stats
  end

  teardown do
    clean_stats
    clean_reading
  end

  test 'сводка рендерится с недельной и дневной статистикой и популярными статьями' do
    page = create_page(title: 'Иконы и почитание')
    seed_stats(page.id)

    get '/admin'
    assert_response :success

    # пять недельных карточек (включая «Автоматику»), три сравнительные (боты, языки, IP)
    assert_select '.dash-stat', count: 8
    assert_match(/Подозрительные/, response.body)
    assert_match(/Уникальные IP/, response.body)

    assert_match(/Топ ботов/, response.body)
    assert_match(/ChatGPT/, response.body)
    assert_match(/Языки интерфейса/, response.body)
    assert_match(/Топ IP/, response.body)
    assert_match(/10\.9\.9\.9/, response.body)
    assert_match(/Популярные статьи/, response.body)
    assert_match(/Иконы и почитание/, response.body)
    assert_compare_row 'pages', 'Иконы и почитание', yesterday: 3, today: 0, scope: '#popular-pages'
  end

  test 'посещения за неделю показаны компактными графиками по дням' do
    ::RedisConnectionPool.set("vis#{@yday}", '4')
    ::RedisConnectionPool.expire("vis#{@yday}", 3600)
    ::RedisConnectionPool.set("vis#{@today}", '9')
    ::RedisConnectionPool.expire("vis#{@today}", 3600)
    ::RedisConnectionPool.set("s-vis#{@today}", '2')
    ::RedisConnectionPool.expire("s-vis#{@today}", 3600)

    get '/admin'
    assert_response :success

    assert_select '#week-visits .dash-visits-chart', count: 5
    assert_select '#week-visits .dash-visits-chart__bar', count: 35
    assert_select '#week-visits .dash-visits-chart__day', count: 35
    # в каждой карточке последний, сегодняшний столбик выделен
    assert_select '#week-visits .dash-visits-chart__day.is-today', count: 5

    cards = css_select('#week-visits .dash-visits-chart')
    people = cards.first
    assert_equal 'Люди', people.css('.dash-stat__title').text.strip
    # значения по дням, последние два — вчера и сегодня
    assert_equal %w[0 0 0 0 0 4 9], people.css('.dash-visits-chart__value').map { |element| element.text.strip }
    today_label = %w[вс пн вт ср чт пт сб][Date.today.wday]
    assert_equal today_label, people.css('.dash-visits-chart__day-label').last.text.strip

    suspicious = cards[2]
    assert_equal 'Подозрительные', suspicious.css('.dash-stat__title').text.strip
    assert_equal %w[0 0 0 0 0 0 2], suspicious.css('.dash-visits-chart__value').map { |element| element.text.strip }
  end

  test 'вчерашняя и сегодняшняя статистика сведена в таблицы с двумя колонками' do
    today_page = create_page(title: 'Сегодняшняя статья')
    yday_page = create_page(title: 'Вчерашняя статья')
    seed_stats(today_page.id, day: @today, bot: 'ClaudeBot', bot_hits: 2, lang: 'en',
               lang_hits: 4, ip: '10.7.7.7', top_hits: 1)
    seed_stats(yday_page.id, day: @yday, bot: 'ChatGPT', bot_hits: 5, lang: 'ru',
               lang_hits: 7, ip: '10.9.9.9', top_hits: 3)

    get '/admin'
    assert_response :success

    assert_select '#day-stats .dash-card__total',
                  text: "#{Date.yesterday.strftime('%d.%m.%Y')} · #{Date.today.strftime('%d.%m.%Y')}"
    assert_select '#day-stats .dash-stat', count: 3
    assert_select '#day-stats .dash-compare', count: 3
    assert_select '#day-stats .dash-compare thead th', text: 'Вч.', count: 3
    assert_select '#day-stats .dash-compare thead th', text: 'Сгд.', count: 3
    assert_select '#day-stats .dash-compare thead abbr[title="Вчера"]', count: 3
    assert_select '#day-stats .dash-compare thead abbr[title="Сегодня"]', count: 3

    # объединение ключей: если вчера значения не было, стоит 0
    assert_compare_row 'bots', 'ClaudeBot', yesterday: 0, today: 2
    assert_compare_row 'bots', 'ChatGPT', yesterday: 5, today: 0
    assert_compare_row 'langs', 'en', yesterday: 0, today: 4
    assert_compare_row 'langs', 'ru', yesterday: 7, today: 0
    assert_compare_row 'ips', '10.7.7.7', yesterday: 0, today: 1
    assert_compare_row 'ips', '10.9.9.9', yesterday: 1, today: 0
  end

  test 'топ IP подписан флагом и кодом страны' do
    seed_stats(create_page.id, ip: '77.88.55.66')

    stubbing(::IpCountry, :country_for, 'RU') do
      get '/admin'
      assert_response :success

      assert_select '#day-stats .dash-compare[data-kind="ips"] .dash-ip' do
        assert_select '.dash-ip__flag', text: '🇷🇺'
        assert_select '.dash-ip__code', text: 'RU'
        assert_select '.dash-ip__address', text: '77.88.55.66'
      end
      assert_compare_row 'ips', '🇷🇺 RU 77.88.55.66', yesterday: 1, today: 0
    end
  end

  test 'популярные статьи вынесены в отдельный блок с колонками вчера и сегодня' do
    yday_page = create_page(title: 'Вчерашняя популярная')
    today_page = create_page(title: 'Сегодняшняя популярная')
    seed_stats(yday_page.id, day: @yday, top_hits: 3)
    seed_stats(today_page.id, day: @today, top_hits: 2)

    get '/admin'
    assert_response :success

    assert_select '#popular-pages .dash-compare', count: 1
    assert_compare_row 'pages', 'Вчерашняя популярная', yesterday: 3, today: 0, scope: '#popular-pages'
    assert_compare_row 'pages', 'Сегодняшняя популярная', yesterday: 0, today: 2, scope: '#popular-pages'
  end

  test 'сводка показывает страны посетителей за сегодня в виде графика' do
    page = create_page
    seed_stats(page.id, day: @today, ip: '77.88.55.66', top_hits: 1)
    seed_stats(page.id, day: @today, ip: '77.88.55.67', top_hits: 1)
    seed_stats(page.id, day: @today, ip: '8.8.8.8', top_hits: 1)
    countries = { '77.88.55.66' => 'RU', '77.88.55.67' => 'RU', '8.8.8.8' => 'US' }

    stubbing(::IpCountry, :country_for, ->(ip) { countries[ip] }) do
      get '/admin'
      assert_response :success
    end

    card = css_select('#day-stats .dash-stat[data-kind="countries"]').first
    assert card, 'нет графика стран в сводке'

    rows = card.css('.dash-country-chart__row').map do |row|
      [row.css('.dash-country-chart__label').text.strip, row.css('.dash-country-chart__value').text.strip]
    end
    assert_equal [['🇷🇺 RU', '2'], ['🇺🇸 US', '1']], rows

    # длина полоски — доля от самой крупной страны
    bars = card.css('.dash-country-chart__fill').map { |bar| bar['style'] }
    assert_equal ['width: 100.0%', 'width: 50.0%'], bars
  end

  test 'если данных нет за оба дня, показывается заглушка' do
    get '/admin'
    assert_response :success

    assert_select '#day-stats .dash-card__empty', text: 'Данных за эти сутки нет.'
    assert_select '#day-stats .dash-stat', count: 0
    assert_select '#popular-pages .dash-card__empty', text: 'Данных за эти сутки нет.'
  end

  test 'у пользователей без pages_read блоки статей и статистики не выводятся' do
    delete logout_path(locale: 'ru')
    other = create_user(privs: { 'dict_read' => true })
    sign_in(other)

    get '/admin'
    assert_response :success
    assert_select '#reading-now', count: 0
    assert_select '#reactions', count: 0
    assert_select '#bible-visits', count: 0
    assert_select '#popular-pages', count: 0
    assert_no_match(/Недавно изменённые статьи/, response.body)
  end

  test 'сводка показывает последние реакции с видом, статьёй и временем' do
    page = create_page(title: 'Про сборник библейских цитат', is_published: true)
    PageReaction.create!(page: page, kind: 'like', ip_digest: 'digest-1', created_at: 2.hours.ago)
    PageReaction.create!(page: page, kind: 'useful', ip_digest: 'digest-2', created_at: 1.hour.ago)

    get '/admin'
    assert_response :success

    assert_select '#reactions' do
      assert_select '.dash-card__total', text: /Всего: 2.*за 7 дней: 2/m
      assert_select '.dash-list__row', count: 2
      assert_select '.dash-list__main a', text: 'Про сборник библейских цитат'
      # свежая реакция сверху
      assert_select '.dash-list__row:first-child .dash-reaction__label', text: 'Полезно'
      assert_select '.dash-list__row:first-child .dash-list__meta', text: /\d{4}-\d{2}-\d{2} \d{2}:\d{2}/
      assert_select '.dash-reaction-summary', text: /👍 1/
      assert_select '.dash-reaction-summary', text: /❤️ 1/
    end
  end

  test 'без реакций сводка показывает пустое состояние' do
    get '/admin'
    assert_response :success
    assert_select '#reactions .dash-card__empty', text: 'Пока никто не отреагировал.'
    assert_select '#reactions .dash-list', count: 0
  end

  test 'реакция на скрытую статью выводится с бейджем скрытой' do
    page = create_page(title: 'Черновик', is_published: false)
    PageReaction.create!(page: page, kind: 'thanks', ip_digest: 'digest-3')

    get '/admin'
    assert_response :success

    assert_select '#reactions .dash-list__main a', text: 'Черновик'
    assert_select '#reactions .dash-list__row', text: /скрыта/
  end

  test 'реакции стоят перед недавно изменёнными статьями' do
    page = create_page(title: 'Статья с реакцией', is_published: true)
    PageReaction.create!(page: page, kind: 'like', ip_digest: 'digest-order')
    seed_stats(page.id)

    get '/admin'
    assert_response :success

    body = response.body
    assert_operator body.index('id="popular-pages"'), :<, body.index('id="reactions"')
    assert_operator body.index('id="reactions"'), :<, body.index('Недавно изменённые статьи')
  end

  test 'сводка показывает читаемые сейчас страницы на всех языках и книги Библии' do
    ru = create_page(title: 'Русская читаемая', lang: 'ru', is_published: true)
    en = create_page(title: 'English read now', lang: 'en', is_published: true)
    draft = create_page(title: 'Скрытая', is_published: false)
    list = create_page(title: 'Список', page_type: 4, is_published: true)

    PageVisits.touch_reading(ru.id, ip: '10.0.8.1')
    # всего прочитали: счётчик страницы двигаем без отметки «читает сейчас»
    3.times { |i| PageVisits.register_visit(ru.id, user_ip: "10.0.8.1#{i}") }
    PageVisits.touch_reading(en.id, ip: '10.0.8.2')
    PageVisits.touch_reading(en.id, ip: '10.0.8.3')
    PageVisits.touch_reading(draft.id, ip: '10.0.8.4')
    PageVisits.touch_reading(list.id, ip: '10.0.8.5')
    2.times { PageVisits.touch_bible_reading('gen', ip: '10.0.8.6') }

    get '/admin'
    assert_response :success

    assert_select '#reading-now' do
      assert_select '.dash-list__main a', text: 'Русская читаемая'
      assert_select '.dash-list__main a', text: 'English read now'
      assert_select '.dash-list__main a', text: 'Список'
      assert_select '.dash-list__title', text: 'Библия · Бытие'
      assert_select '.dash-list__row', text: /Скрытая/, count: 0
    end

    # серая цифра — прочитали всего, зелёная — читают сейчас
    assert_equal ['3', '1'], count_pair('Русская читаемая')
    assert_equal ['0', '2'], count_pair('English read now')
    # у книги Библии серое число — всего читателей перевода
    assert_equal ['1', '1'], count_pair('Библия · Бытие')
  end

  test 'у читающих сейчас перед цифрой видны флаги стран, не больше трёх' do
    page = create_page(title: 'Читаемая статья', is_published: true)
    countries = { '10.0.10.1' => 'RU', '10.0.10.2' => 'RU', '10.0.10.3' => 'DE', '10.0.10.4' => 'US' }
    stubbing(::IpCountry, :country_for, ->(ip) { countries[ip] }) do
      countries.each_key { |ip| PageVisits.touch_reading(page.id, ip: ip) }
    end

    get '/admin'
    assert_response :success

    row = css_select('#reading-now .dash-list__row').find { |item| item.text.include?('Читаемая статья') }
    assert row, 'нет строки «Читаемая статья» в «Читают сейчас»'

    flags = row.css('.dash-flags__item').map { |item| item.text.strip }
    assert_equal ['🇷🇺', '🇩🇪', '🇺🇸'], flags
    assert_equal 'Страны читающих: RU, DE, US', row.css('.dash-flags').first['title']
    # флаги стоят между серой цифрой «всего» и зелёной «сейчас»
    kinds = row.css('.dash-counts > *').map { |item| item['class'] }
    assert_includes kinds[0], 'dash-count--total'
    assert_equal 'dash-flags', kinds[1]
    assert_equal 'dash-count', kinds[2]
  end

  test 'переводы Библии показаны на общем недельном графике с легендой' do
    2.times { PageVisits.touch_bible_reading('gen', ip: '10.0.8.20', content_lang: 'eng-nkjv') }
    2.times { PageVisits.touch_bible_reading('gen', ip: '10.0.8.21', content_lang: 'eng-nkjv') }
    2.times { PageVisits.touch_bible_reading('gen', ip: '10.0.8.22', content_lang: 'ru') }
    # вчерашние читатели: дневной топ переводов пишется напрямую
    ::RedisConnectionPool.hincrby("btop#{@yday}", 'ru', 5)

    get '/admin'
    assert_response :success

    assert_select '#bible-visits svg.dash-chart__svg', count: 1
    assert_select '#bible-visits .dash-chart[data-controller="chart-hover"]', count: 1
    assert_select '#bible-visits .dash-chart__legend-row', count: 2
    assert_select '#bible-visits .dash-chart__legend-row[data-series-code="ru"]', count: 1
    assert_select '#bible-visits .dash-chart__series', count: 2
    assert_select '#bible-visits .dash-chart__series[data-series-code="ru"]', count: 1
    assert_select '#bible-visits .dash-chart__line', count: 2
    # линия плавная: путь с кривыми Безье, а не ломаная
    assert_select '#bible-visits path.dash-chart__line[d*=" C "]', count: 2
    assert_select '#bible-visits polyline', count: 0
    # у каждой линии есть широкая прозрачная полоса для наведения
    assert_select '#bible-visits .dash-chart__hit', count: 2

    # слева — цвет перевода, название, сокращение языка и читатели за всё время
    assert_select '#bible-visits .dash-chart__legend-row:first-child' do
      assert_select '.dash-chart__dot[style*="background"]'
      assert_select '.dash-chart__legend-name', text: /Английский/
      assert_select '.dash-badge', text: 'NKJV'
      assert_select '.dash-chart__legend-total', text: '2'
    end

    # по оси X — семь дней недели, последний — сегодня
    week_labels = css_select('#bible-visits .dash-chart__axis-label[text-anchor="middle"]')
    assert_equal 7, week_labels.size
    assert_match(/\b#{Date.today.day}\z/, week_labels.last.text.strip)

    # точки ставятся только там, где были читатели: 2 у английского сегодня и 5+1 у русского
    assert_equal 3, css_select('#bible-visits .dash-chart__point').size
    # у вершин — цифры для показа при наведении на линию
    value_labels = css_select('#bible-visits .dash-chart__value-label').map { |element| element.text.strip }
    assert_equal %w[1 2 5], value_labels.sort
  end

  private

  def assert_compare_row(kind, label, yesterday:, today:, scope: '#day-stats')
    rows = css_select("#{scope} .dash-compare[data-kind='#{kind}'] tbody tr")
    row = rows.find { |tr| tr.css('.dash-compare__label').text.strip == label }
    assert row, "нет строки «#{label}» в таблице #{kind}"
    values = row.css('.dash-compare__value').map { |td| td.text.strip }
    assert_equal [yesterday.to_s, today.to_s], values
  end

  # значения пары цифр в строке раздела «Читают сейчас»: сначала всего, потом сейчас
  def count_pair(label)
    row = css_select('#reading-now .dash-list__row').find { |tr| tr.text.include?(label) }
    assert row, "нет строки «#{label}» в «Читают сейчас»"
    row.css('.dash-count').map { |element| element.text.strip }
  end

  def seed_stats(page_id, day: @yday, bot: 'ChatGPT', bot_hits: 5, lang: 'ru',
                 lang_hits: 7, ip: '10.9.9.9', top_hits: 3)
    pool = ::RedisConnectionPool
    pool.hincrby("bots#{day}", bot, bot_hits)
    pool.expire("bots#{day}", 3600)
    pool.hincrby("langs#{day}", lang, lang_hits)
    pool.expire("langs#{day}", 3600)
    pool.zincrby("zips#{day}", 1, ip)
    pool.expire("zips#{day}", 3600)
    pool.hincrby("top#{day}", page_id, top_hits)
    pool.expire("top#{day}", 3600)
  end

  def clean_stats
    keys = %w[bots langs zips top].flat_map { |name| ["#{name}#{@today}", "#{name}#{@yday}"] }
    keys.concat(::RedisConnectionPool.pool.with do |redis|
      redis.keys('vis:b:*') + redis.keys('bvis:*') + redis.keys('btop*')
    end)
    ::RedisConnectionPool.del(keys)
  end

  def clean_reading
    ::RedisConnectionPool.del(::PageVisits::READING_KEY)
  end
end
