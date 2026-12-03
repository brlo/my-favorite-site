require 'openssl'

# «Человек или автоматика» для сигналов чтения (heartbeat главы, маячок).
#
# Зачем: распределённые краулеры исполняют JS, присылают валидный heartbeat и
# попадают в «читателей», хотя страницу не читают. User-Agent у них обычный
# Chrome, поэтому BotDetector их не видит: он смотрит только на UA.
#
# Здесь два дешёвых признака:
#
# 1. «Паспорт UA»: один и тот же UA-стринг, пришедший за сутки с десятков разных
#    IP, — это флот. У живых UA такого схождения нет: замер 03.12.2026 по
#    JS-маячкам дал самый частый живой UA у ~20 IP, флот — у 479 IP.
# 2. Поведение: смена языка интерфейса и прыжки между переводом и книгой за
#    минуты. Человек читает одну главу одного перевода, флот открывает случайные
#    главы в случайных локалях.
#
# Проверки вызываются только на сигналах чтения (десятки тысяч в сутки), а не на
# отдаче страниц, поэтому на нагрузку не влияют: несколько операций Redis на
# сигнал.
class ReaderQuality
  # Сколько разных IP за сутки должно прийти с одним UA, чтобы счесть его флотом.
  # Порог с запасом выше живых UA (см. замер в комментарии выше); при росте
  # трафика его стоит пересмотреть.
  UA_FARM_IPS = 30

  # Сколько живёт гиперлоглог UA и вердикт по нему
  UA_TTL = 2 * 24 * 60 * 60

  # Сколько помним «последнее место чтения» IP
  STATE_TTL = 24 * 60 * 60

  # Прыжок между переводами и книгами: человек столько не скачет
  TRANSLATION_JUMP_WINDOW = 30 * 60
  BOOK_JUMP_WINDOW = 2 * 60

  # С какого балла сигнал считается автоматикой
  FARM_SCORE = 4

  # Вес поведенческих признаков. Паспорт UA сюда не входит: если один UA
  # пришёл с десятков IP, это уже достаточное основание (см. farm?).
  WEIGHTS = {
    locale_switch: 2,
    translation_jump: 2,
    book_jump: 1
  }.freeze

  # Где читали в прошлый раз: язык интерфейса, перевод и книга
  Reference = Struct.new(:locale, :translation, :book, :at, keyword_init: true)

  class << self
    # Запомнить UA и его IP. Когда один UA набирает UA_FARM_IPS разных IP,
    # помечаем его как флот.
    def register_ua(ua, ip:)
      ua = ua.to_s
      return false if ua.empty? || ip.blank?

      key = ua_key(ua)
      # новый для этого UA адрес — только тогда есть смысл пересчитывать
      return false unless ::RedisConnectionPool.pfadd(key, ip.to_s)

      ::RedisConnectionPool.expire(key, UA_TTL)
      return false if ::RedisConnectionPool.pfcount(key) < UA_FARM_IPS

      ::RedisConnectionPool.setex(farm_ua_key(ua), UA_TTL, 1)
      true
    end

    # UA уже признан флотом
    def farm_ua?(ua)
      ua = ua.to_s
      return false if ua.empty?

      ::RedisConnectionPool.exists?(farm_ua_key(ua))
    end

    # Сигнал чтения пришёл от автоматики: либо UA уже признан флотом
    # (см. register_ua), либо поведение набрало FARM_SCORE.
    def farm?(ip:, ua: nil, referer: nil)
      return true if farm_ua?(ua)

      score(ip: ip, referer: referer) >= FARM_SCORE
    end

    # Баллы автоматизации по поведению: 0 — похоже на человека.
    # Заодно запоминает текущее место чтения IP для следующих сигналов.
    def score(ip:, referer: nil)
      return 0 if ip.blank?

      points = 0
      current = parse_referer(referer)
      previous = read_state(ip)

      if current && previous
        if previous.locale.present? && current.locale.present? && previous.locale != current.locale
          points += WEIGHTS[:locale_switch]
        end
        points += WEIGHTS[:translation_jump] if jump?(previous, current, :translation, TRANSLATION_JUMP_WINDOW)
        points += WEIGHTS[:book_jump] if jump?(previous, current, :book, BOOK_JUMP_WINDOW)
      end

      write_state(ip, current) if current
      points
    end

    private

    # Адрес страницы чтения: https://bibleox.com/{язык интерфейса}/{перевод}/{книга}/...
    # Для страниц без локали (приложение) вернёт nil — останется только паспорт UA.
    def parse_referer(referer)
      match = referer.to_s.match(%r{bibleox\.com/([^/]+)/([^/]+)/([^/?]+)})
      return nil unless match

      Reference.new(locale: match[1], translation: match[2], book: match[3], at: Time.now.to_i)
    end

    def jump?(previous, current, field, window)
      previous.public_send(field) != current.public_send(field) && (current.at - previous.at) <= window
    end

    def read_state(ip)
      value = ::RedisConnectionPool.get(state_key(ip))
      return nil if value.blank?

      locale, translation, book, at = value.split("\t", 4)
      Reference.new(locale: locale.presence, translation: translation.presence, book: book.presence, at: at.to_i)
    end

    def write_state(ip, reference)
      value = [reference.locale, reference.translation, reference.book, reference.at].join("\t")
      ::RedisConnectionPool.setex(state_key(ip), STATE_TTL, value)
    end

    # Хэш UA в ключе: полный стринг в ключах Redis раздувает их и мешает искать
    def ua_key(ua)
      "uaf#{Date.today}:#{ua_digest(ua)}"
    end

    def farm_ua_key(ua)
      "uafarm#{Date.today}:#{ua_digest(ua)}"
    end

    def state_key(ip)
      "brs:#{ip}"
    end

    def ua_digest(ua)
      OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "ua:#{ua}")[0, 16]
    end
  end
end
