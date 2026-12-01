module Chat
  # Гостевая сессия мобильного приложения: долгоживущий токен устройства.
  # В базе лежит только digest; сам токен возвращается приложению один раз
  # и хранится в его настройках. Приложение шлёт его в X-Chat-Token.
  module Device
    HEADER = 'X-Chat-Token'.freeze

    module_function

    def find(token)
      token = token.to_s
      return nil if token.empty?

      Member.find_by(guest_token_digest: Member.digest_token(token))
    end

    # Новый гость + токен. locale — язык интерфейса приложения.
    def start(request:, locale:)
      token = SecureRandom.urlsafe_base64(32)
      member = Member.create!(
        kind: 'guest', role: 'guest',
        nickname: Member.generate_guest_nickname,
        ui_lang: normalize_locale(locale),
        guest_token_digest: Member.digest_token(token),
        ip_hash: Member.hash_ip(request.remote_ip),
        last_seen_at: Time.current
      )
      [member, token]
    end

    def normalize_locale(locale)
      value = locale.to_s
      return value if ::I18n.available_locales.map(&:to_s).include?(value)

      'en'
    end
  end
end
