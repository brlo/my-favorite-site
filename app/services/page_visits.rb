require 'openssl'

class PageVisits
  # Ключи дневной статистики живут неделю: столько же показывает сводка админки
  TTL = 60 * 60 * 24 * 7

  # После стольких HTML-просмотров с одного IP за день запросы этого IP
  # учитываются отдельно, как «подозрительные»: живой читатель за день делает
  # заметно меньше, а скрейперы с браузерными User-Agent ловятся только так.
  SUSPICIOUS_DAY_LIMIT = 150

  # «Читают сейчас»: отметка живёт READING_WINDOW секунд после последнего heartbeat.
  # 15 минут — чтобы статья не пропадала сразу, если вкладка ушла в фон или
  # heartbeat задержался; один читатель (IP) на странице считается один раз.
  READING_KEY = 'reading'.freeze
  READING_WINDOW = 15 * 60
  READING_TTL = 60 * 60

  # Сколько флагов стран показывать у строки «Читают сейчас» в сводке
  READING_FLAGS_LIMIT = 3

  # Член zset для главы Библии: 'b:<код перевода>:<код книги>:<хэш читателя>'.
  # Глава не хранится — в блоке показываем только книгу, но язык перевода нужен
  # для пометки языка и ссылки на главу.
  BIBLE_MEMBER_PREFIX = 'b:'.freeze

  # Счётчики читателей переводов Библии (их двигает heartbeat главы):
  # 'vis:b:<код перевода>' — всего читателей, 'btop<дата>' — дневной топ переводов.
  BIBLE_VISITS_PREFIX = 'vis:b:'.freeze
  BIBLE_VISITS_DAY_PREFIX = 'btop'.freeze

  # Сколько живёт метка «этот читатель уже учтён в этом переводе»: как у статей,
  # повторный заход с того же IP в течение 12 часов счётчик не двигает.
  BIBLE_VISIT_MARKER_TTL = 12 * 60 * 60

  # Сессия страницы главы: пока с этой пары «IP + перевод + книга» не пришло
  # BIBLE_SESSION_BEATS heartbeat'ов, читателем не считаем. Робот открывает главу,
  # присылает один сигнал и уходит; человек (или приложение) подтверждает чтение
  # каждые 45 секунд, поэтому второй сигнал приходит уже через минуту.
  BIBLE_SESSION_TTL = 10 * 60
  BIBLE_SESSION_BEATS = 2

  # Автоматика (флоты с браузерным UA, см. ReaderQuality) считается отдельно,
  # чтобы не мешаться с людьми: f-vis — просмотры, fb-vis — «читатели»,
  # fbtop — читатели по переводам, flangs — языки интерфейса.
  FARM_VISITS_PREFIX = 'f-vis'.freeze
  FARM_READERS_PREFIX = 'fb-vis'.freeze
  FARM_BIBLE_DAY_PREFIX = 'fbtop'.freeze
  FARM_LANGS_PREFIX = 'flangs'.freeze

  # total_readers — сколько разных читателей сейчас на сайте,
  # pages — [[page_id, читателей], ...] по убыванию,
  # bibles — [[код перевода, код книги, читателей], ...] по убыванию,
  # countries — {[:page, id] | [:bible, код перевода, код книги] => [коды стран, ...]}
  ReadingNow = Struct.new(:total_readers, :pages, :bibles, :countries, keyword_init: true)

  class << self
    # Точка входа для JS-маячка (VisitsController): дневная статистика
    # и счётчик просмотров статьи. Сюда попадают только запросы от браузеров,
    # исполнивших JS, — скрейперы, тянущие голый HTML, статистику не двигают.
    def beacon_visit(page_id:, browser:, ip:, lang:)
      bot = BotDetector.bot?(browser)
      # паспорт UA копим по всем живым клиентам: так флот с одним UA на десятки
      # IP виден ещё до того, как пришёл его первый heartbeat
      ::ReaderQuality.register_ua(browser&.ua, ip: ip) unless bot

      day_visit(browser: browser, ip: ip, lang: lang, bot: bot)
      return if page_id.to_i <= 0 || bot
      # флот не должен попадать ни в «Читают сейчас», ни в счётчики статей
      return if ::ReaderQuality.farm_ua?(browser&.ua)

      register_visit(page_id, user_ip: ip)
      touch_reading(page_id, ip: ip)
    end

    # увеличить счётчики дневной посещаемости (вызывается из JS-маячка)
    # browser — объект Browser (гем browser), ip — адрес клиента, lang — локаль интерфейса
    # bot — заранее вычисленный вердикт BotDetector, чтобы не проверять UA дважды
    def day_visit browser: nil, ip: nil, lang: nil, bot: nil
      day = Date.today.to_s
      ip_count = incr_ip(day, ip)
      bot = BotDetector.bot?(browser) if bot.nil?

      if bot
        prefix = 'b-'
        hincr("bots#{day}", BotDetector.bot_name(browser) || 'другие')
      elsif ::ReaderQuality.farm_ua?(browser&.ua)
        # флот в общие счётчики людей не пускаем, но показываем отдельной строкой
        return register_farm_visit(day, lang)
      else
        # все не-боты попадают в топ IP (в том числе подозрительные)
        if ip.present?
          ::RedisConnectionPool.zincrby("zips#{day}", 1, ip.to_s)
          # zset и гиперлоглог создаются только здесь, поэтому TTL ставим сразу:
          # иначе дневные ключи копятся в Redis вечно
          ::RedisConnectionPool.expire("zips#{day}", TTL)
        end
        if ip_count > SUSPICIOUS_DAY_LIMIT
          prefix = 's-'
        else
          prefix = ''
          if ip.present?
            ::RedisConnectionPool.pfadd("uip#{day}", ip.to_s)
            ::RedisConnectionPool.expire("uip#{day}", TTL)
          end
          hincr("langs#{day}", lang.to_s.presence || '?') if lang.present?
        end
      end

      redis_key = "#{prefix}vis#{day}"
      count = ::RedisConnectionPool.incr(redis_key)
      ::RedisConnectionPool.expire(redis_key, TTL) if count == 1
      int_to_human_s(count)
    end

    # просмотры людей за сегодня (для подсказки в футере, без увеличения счётчиков)
    def day_count
      int_to_human_s(::RedisConnectionPool.get("vis#{Date.today}"))
    end

    # Даты последней недели включительно по сегодняшний день — от старой к новой
    def week_dates
      (6.days.ago.to_date..Date.today).to_a
    end

    # Сырые недельные счётчики для графиков:
    # {название => [за первый день, ..., за сегодня]}
    def week_visits_counts
      days = week_dates.map(&:to_s)
      {
        'Люди' => '',
        'Уникальные IP' => nil,
        'Подозрительные' => 's-',
        'Поисковые боты' => 'b-',
        'Автоматика' => 'f-'
      }.to_h do |name, prefix|
        values = if prefix.nil?
                   days.map { |day| ::RedisConnectionPool.pfcount("uip#{day}") }
                 else
                   ::RedisConnectionPool.mget(days.map { |day| "#{prefix}vis#{day}" })
                 end
        [name, values.map(&:to_i)]
      end
    end

    # счётчики общих посещений за последнюю неделю:
    # {название => {дата => число, ...}, ...} — как в сводке до графиков
    def week_visits
      days = week_dates.map(&:to_s)
      week_visits_counts.transform_values do |values|
        days.zip(values.map { |value| int_to_human_s(value) }).to_h
      end
    end

    # Увеличивает счётчик посещения страницы,
    # если пользователь сегодня ещё не посещал эту страницу.
    # Вызывается только из JS-маячка (beacon_visit) и только для не-ботов.
    def register_visit(page_id, user_ip:)
      # метка для защиты от накруток: пока она существует, следующий просмотр не защитается
      redis_user_key = "vis:#{page_id}=#{user_ip}"
      # счётчик просмотров страницы
      redis_page_key = "vis:#{page_id}"

      # Метка для защиты от накруток ещё существует?
      return if ::RedisConnectionPool.exists?(redis_user_key)

      # Создать метку для защиты от накруток на 12 часов
      ::RedisConnectionPool.setex(redis_user_key, 12 * 60 * 60, nil)
      # увеличить счётчик посещений страницы
      ::RedisConnectionPool.incr(redis_page_key)
      # и ежедневный топ статей
      hincr("top#{Date.today}", page_id)
    end

    # счётчик просмотров страницы без увеличения (для вывода на странице)
    def page_count(page_id)
      int_to_human_s(::RedisConnectionPool.get("vis:#{page_id}"))
    end

    # Отметка «читает прямо сейчас»: heartbeat со страницы статьи.
    # score — время последнего сигнала; старые отметки вычищаем при каждом визите.
    def touch_reading(page_id, ip:)
      id = page_id.to_i
      return if id <= 0

      now = Time.now.to_f
      ::RedisConnectionPool.zremrangebyscore(READING_KEY, 0, now - READING_WINDOW)
      ::RedisConnectionPool.zadd(READING_KEY, now, reading_member(id, ip))
      ::RedisConnectionPool.expire(READING_KEY, READING_TTL)
    end

    # Читатель ушёл со страницы (переход или закрытие вкладки): убираем отметку,
    # чтобы он не висел в «Читают сейчас» до истечения окна.
    def clear_reading(page_id, ip:)
      id = page_id.to_i
      return if id <= 0

      # снимаем и старую отметку без страны: она могла остаться с прошлого деплоя
      ::RedisConnectionPool.zrem(READING_KEY, [reading_member(id, ip), "#{id}:#{reader_digest(ip)}"])
    end

    # Отметка «читает главу Библии»: запоминаем книгу и язык перевода, без главы.
    # Здесь же считаем читателя перевода: тот же heartbeat, новых запросов не нужно.
    # ua и referer — для ReaderQuality: по ним видно флот, который исполняет JS.
    def touch_bible_reading(book_code, ip:, content_lang: nil, ua: nil, referer: nil)
      book = book_code.to_s
      return unless ::BOOKS.key?(book)

      lang = bible_content_lang(content_lang)
      # первый сигнал страницы только открывает сессию: робот, открывший главу
      # и сразу ушедший, в читателях не появится
      return unless reading_session?(lang, book, ip)

      # автоматику не пускаем ни в «Читают сейчас», ни в счётчики переводов:
      # её видно отдельной строкой в сводке
      if ::ReaderQuality.farm?(ip: ip, ua: ua, referer: referer)
        register_farm_bible_visit(lang)
        return
      end

      now = Time.now.to_f
      key = "#{BIBLE_MEMBER_PREFIX}#{lang}:#{book}"
      ::RedisConnectionPool.zremrangebyscore(READING_KEY, 0, now - READING_WINDOW)
      ::RedisConnectionPool.zadd(READING_KEY, now, reading_member(key, ip))
      ::RedisConnectionPool.expire(READING_KEY, READING_TTL)
      register_bible_visit(lang, user_ip: ip)
    end

    # Читатель открыл главу перевода: увеличиваем счётчики один раз за 12 часов
    # на пару «IP + перевод». Вызывается из heartbeat'а главы, боты до него не доходят.
    def register_bible_visit(content_lang, user_ip:)
      lang = content_lang.to_s
      return unless ::BIB_LANG_TO_LOCALE.key?(lang)
      return if user_ip.blank?

      marker_key = "bvis:#{lang}=#{user_ip}"
      return if ::RedisConnectionPool.exists?(marker_key)

      ::RedisConnectionPool.setex(marker_key, BIBLE_VISIT_MARKER_TTL, nil)
      ::RedisConnectionPool.incr("#{BIBLE_VISITS_PREFIX}#{lang}")
      hincr("#{BIBLE_VISITS_DAY_PREFIX}#{Date.today}", lang)
    end

    # «Читатель»-автоматика: в счётчики людей не идёт, но виден отдельной строкой,
    # чтобы рост волны был заметен в сводке
    def register_farm_bible_visit(content_lang)
      lang = content_lang.to_s
      return unless ::BIB_LANG_TO_LOCALE.key?(lang)

      day = Date.today.to_s
      hincr("#{FARM_BIBLE_DAY_PREFIX}#{day}", lang)
      key = "#{FARM_READERS_PREFIX}#{day}"
      count = ::RedisConnectionPool.incr(key)
      ::RedisConnectionPool.expire(key, TTL) if count == 1
      count
    end

    # Читатель ушёл с главы Библии
    def clear_bible_reading(book_code, ip:, content_lang: nil)
      book = book_code.to_s
      return unless ::BOOKS.key?(book)

      lang = bible_content_lang(content_lang)
      key = "#{BIBLE_MEMBER_PREFIX}#{lang}:#{book}"
      # снимаем и старую отметку без страны: она могла остаться с прошлого деплоя
      ::RedisConnectionPool.zrem(READING_KEY, [reading_member(key, ip), "#{key}:#{reader_digest(ip)}"])
    end

    # Код перевода для отметки чтения Библии. Неизвестный код (старая вкладка,
    # запрос без языка) заменяем основным переводом текущего интерфейса.
    def bible_content_lang(content_lang)
      lang = content_lang.to_s
      return lang if ::BIB_LANG_TO_LOCALE.key?(lang)

      ::LOCALE_TO_BIB_LANG[::I18n.locale.to_s] || 'ru'
    end

    # Счётчик читателей перевода без увеличения (для вывода на странице главы)
    def bible_translation_count(content_lang)
      int_to_human_s(::RedisConnectionPool.get("#{BIBLE_VISITS_PREFIX}#{content_lang}"))
    end

    # Читатели всех переводов: {код перевода => число, ...}
    def bible_visits
      codes = ::BIB_LANG_TO_LOCALE.keys
      values = ::RedisConnectionPool.mget(codes.map { |code| "#{BIBLE_VISITS_PREFIX}#{code}" })
      codes.zip(values.map(&:to_i)).to_h
    end

    # код перевода => читателей за дату
    def day_top_bibles(date)
      stat_hash("#{BIBLE_VISITS_DAY_PREFIX}#{date}")
    end

    # Читатели переводов по дням за последнюю неделю:
    # {код перевода => [за первый день, ..., за сегодня]}
    def week_bible_visits
      per_day = week_dates.map { |date| day_top_bibles(date) }
      ::BIB_LANG_TO_LOCALE.keys.to_h do |code|
        [code, per_day.map { |counts| counts[code].to_i }]
      end
    end

    # «Читатели»-автоматика за дату: {код перевода => сигналов}
    def day_farm_bibles(date)
      stat_hash("#{FARM_BIBLE_DAY_PREFIX}#{date}")
    end

    # Сколько «читательских» сигналов прислала автоматика за дату
    def day_farm_count(date)
      ::RedisConnectionPool.get("#{FARM_READERS_PREFIX}#{date}").to_i
    end

    # Кто читает сейчас: общее число читателей, топ страниц и книг Библии,
    # а также страны читателей каждой строки (для флагов в сводке админки).
    def reading_now(limit: 5)
      now = Time.now.to_f
      from = now - READING_WINDOW
      ::RedisConnectionPool.zremrangebyscore(READING_KEY, 0, from)

      readers = {}
      page_readers = Hash.new { |hash, key| hash[key] = [] }
      bible_readers = Hash.new { |hash, key| hash[key] = [] }
      ::RedisConnectionPool.zrangebyscore(READING_KEY, from, '+inf').each do |member|
        if member.start_with?(BIBLE_MEMBER_PREFIX)
          content_lang, book_code, digest, country = member.delete_prefix(BIBLE_MEMBER_PREFIX).split(':', 4)
          next if content_lang.blank? || book_code.blank? || digest.blank? ||
                  !::BIB_LANG_TO_LOCALE.key?(content_lang) || !::BOOKS.key?(book_code)

          readers[digest] = true
          bible_readers[[content_lang, book_code]] << [digest, country]
        else
          page_id, digest, country = member.split(':', 3)
          next if page_id.blank? || digest.blank?

          readers[digest] = true
          page_readers[page_id.to_i] << [digest, country]
        end
      end

      # считаем по разным читателям: после деплоя у одного IP могут на время
      # остаться две отметки — со страной и старая, без неё
      counts = page_readers.transform_values { |entries| entries.map(&:first).uniq.size }
      bible_counts = bible_readers.transform_values { |entries| entries.map(&:first).uniq.size }

      pages = counts.sort_by { |id, count| [-count, id] }.first(limit)
      bibles = bible_counts
        .sort_by { |(content_lang, book_code), count| [-count, book_code, content_lang] }
        .first(limit)
        .map { |(content_lang, book_code), count| [content_lang, book_code, count] }

      countries = {}
      pages.each { |id, _count| countries[[:page, id]] = top_countries(page_readers[id]) }
      bibles.each do |content_lang, book_code, _count|
        countries[[:bible, content_lang, book_code]] = top_countries(bible_readers[[content_lang, book_code]])
      end

      ReadingNow.new(total_readers: readers.size, pages: pages, bibles: bibles, countries: countries)
    end

    # Сколько человек читают конкретную статью прямо сейчас
    def readers_count(page_id)
      id = page_id.to_i
      return 0 if id <= 0

      now = Time.now.to_f
      prefix = "#{id}:"
      # считаем по разным читателям: после деплоя у одного IP могут на время
      # остаться две отметки — со страной и старая, без неё
      ::RedisConnectionPool.zrangebyscore(READING_KEY, now - READING_WINDOW, '+inf')
        .filter_map { |member| member.split(':', 3)[1] if member.start_with?(prefix) }
        .uniq
        .size
    end

    # Токен для JS-маячка: подтверждает, что отправитель получил страницу сайта.
    # Привязан к id статьи (0 — для нестатейных страниц), но не к дате и IP,
    # чтобы не ломаться о страничный кеш и смену адреса.
    def visit_token(page_id)
      OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "visit:#{page_id}")[0, 32]
    end

    def valid_visit_token?(page_id, token)
      visit_token(page_id) == token.to_s
    end

    # Токен heartbeat'а главы Библии: у главы нет page_id, поэтому подписываем книгу.
    def bible_visit_token(book_code)
      OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "visit:bible:#{book_code}")[0, 32]
    end

    def valid_bible_visit_token?(book_code, token)
      book = book_code.to_s
      ::BOOKS.key?(book) && bible_visit_token(book) == token.to_s
    end

    # Добывает просмотры всех страниц, отдаёт хэш:
    # {p_id => 142, ...}
    def visits(p_ids)
      redis_keys = p_ids.map{|id| "vis:#{id}" }
      vals = ::RedisConnectionPool.mget(redis_keys)
      vals = vals.map{|v| int_to_human_s(v) }
      p_ids.zip(vals).to_h
    end

    # имя бота => запросы за дату
    def day_bots(date)
      stat_hash("bots#{date}")
    end

    # локаль интерфейса => запросы людей за дату
    def day_langs(date)
      stat_hash("langs#{date}")
    end

    # id страницы => просмотры не-ботами за дату
    def day_top_pages(date)
      stat_hash("top#{date}")
    end

    # топ IP не-ботов за дату: [[ip, запросы], ...]
    def day_top_ips(date, limit = 10)
      ::RedisConnectionPool.zrevrange("zips#{date}", 0, limit - 1, withscores: true)
        .map { |ip, count| [ip, count.to_i] }
    end

    # Страны посетителей за дату: [[код страны, уникальных IP], ...] по убыванию.
    # zips<дата> хранит все не-ботские IP дня по одному разу, страну берём из геобазы.
    def day_countries(date)
      counts = Hash.new(0)
      ::RedisConnectionPool.zrevrange("zips#{date}", 0, -1).each do |ip|
        country = ::IpCountry.country_for(ip)
        counts[country] += 1 if country.present?
      end
      counts.sort_by { |code, count| [-count, code] }
    end

    def int_to_human_s(numb)
      numb = numb.to_f
      if numb >= 1_000_000
        i = (numb / 1_000_000.0).floor(1)
        i = i.to_i if (i >= 10) || (i - i.to_i) == 0 # выкидываем .0 для больших или круглых чисел
        "#{i}M"
      elsif numb >= 1_000
        i = (numb / 1_000.0).floor(1)
        i = i.to_i if (i >= 10) || (i - i.to_i) == 0 # выкидываем .0 для больших или круглых чисел
        "#{i}K"
      else
        numb.to_i.to_s
      end
    end

    private

    # Читатель для «Читают сейчас»: хэш IP, чтобы не хранить адрес в Redis.
    def reader_digest(ip)
      OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "reading:#{ip}")[0, 32]
    end

    # Участник множества «Читают сейчас»: страница или книга, хэш читателя и,
    # если геобаза знает адрес, страна — из неё в сводке строятся флаги.
    # Без базы стран участник остаётся в прежнем виде, без третьего поля.
    def reading_member(key, ip)
      digest = reader_digest(ip)
      country = ::IpCountry.country_for(ip)
      country.present? ? "#{key}:#{digest}:#{country}" : "#{key}:#{digest}"
    end

    # Страны читателей одной строки: по числу читателей, не больше READING_FLAGS_LIMIT
    def top_countries(entries)
      entries.uniq { |digest, _country| digest }
        .filter_map { |_digest, country| country.presence }
        .tally
        .sort_by { |code, count| [-count, code] }
        .first(READING_FLAGS_LIMIT)
        .map(&:first)
    end

    # Сессия страницы главы: считаем heartbeat'ы с пары «IP + перевод + книга»
    # и пускаем дальше только со второго. Счётчик живёт BIBLE_SESSION_TTL после
    # последнего сигнала, поэтому повторное открытие главы через полчаса снова
    # начинает с одного.
    def reading_session?(lang, book, ip)
      session_key = "bs:#{lang}=#{ip}=#{book}"
      beats = ::RedisConnectionPool.incr(session_key)
      ::RedisConnectionPool.expire(session_key, BIBLE_SESSION_TTL)
      beats >= BIBLE_SESSION_BEATS
    end

    # просмотр от автоматики: отдельный счётчик и языки, людей не трогаем
    def register_farm_visit(day, lang)
      hincr("#{FARM_LANGS_PREFIX}#{day}", lang.to_s.presence || '?') if lang.present?

      key = "#{FARM_VISITS_PREFIX}#{day}"
      count = ::RedisConnectionPool.incr(key)
      ::RedisConnectionPool.expire(key, TTL) if count == 1
      int_to_human_s(count)
    end

    # суточный счётчик запросов с IP
    def incr_ip(day, ip)
      return 0 if ip.blank?

      redis_key = "ipvis#{day}:#{ip}"
      count = ::RedisConnectionPool.incr(redis_key)
      ::RedisConnectionPool.expire(redis_key, TTL) if count == 1
      count
    end

    # прибавить единицу к полю хэша и освежить время жизни
    def hincr(key, field)
      ::RedisConnectionPool.hincrby(key, field, 1)
      ::RedisConnectionPool.expire(key, TTL)
    end

    # прочитать хэш статистики, отсортировать по убыванию; счётчики -> числа
    def stat_hash(key)
      ::RedisConnectionPool.hgetall(key)
        .sort_by { |_field, count| -count.to_i }
        .to_h { |field, count| [field, count.to_i] }
    end
  end
end
