module Chat
  # Определяет участника чата по текущему запросу.
  # Зарегистрированный пользователь — по сессии, гость — по подписанной cookie,
  # мобильное приложение — по токену устройства (X-Chat-Token).
  # Гость создаётся лениво (при первом сообщении), чтобы не плодить записи на каждого зашедшего.
  class Identity
    GUEST_COOKIE = :chat_gid
    LANDING_COOKIE = 'bx_landing'.freeze      # пишет JS (landing_controller) при первом заходе на сайт
    ENTRY_COOKIE = :bx_chat_entry             # страница, с которой открыли чат

    def initialize(request:, cookies:, user:, locale:, token: nil)
      @request = request
      @cookies = cookies
      @user = user
      @locale = locale.to_s
      @token = token.to_s.presence
    end

    # Найти участника. С create: true — создать, если его ещё нет.
    # Токен устройства сам участника не создаёт: его выдаёт POST /api/chat/session.
    def member(create: false)
      @member ||= if @user
                    member_for_user(create)
                  elsif @token
                    member_for_token
                  else
                    member_for_guest(create)
                  end
      touch!(@member) if @member
      @member
    end

    # Только найти участника, ничего не записывая (для бейджа непрочитанных в шапке
    # и опроса — они случаются на каждой странице и не должны трогать last_seen_at).
    def lookup
      return @lookup if defined?(@lookup)

      @lookup = if @user
                  Member.find_by(user_id: @user.id)
                elsif @token
                  member_for_token
                else
                  guest_from_cookie
                end
    end

    private

    def member_for_token
      Member.find_by(guest_token_digest: Member.digest_token(@token))
    end

    def member_for_user(create)
      m = Member.find_by(user_id: @user.id)
      # гость зарегистрировался: его гостевой профиль (и история) переходит к пользователю
      if m.nil? && (guest = guest_from_cookie) && guest.user_id.nil?
        guest.update!(kind: 'user', role: 'member', user: @user, guest_token_digest: nil,
                      nickname: Member.generate_user_nickname(@user))
        @cookies&.delete(GUEST_COOKIE)
        m = guest
      end
      if m.nil? && create
        m = Member.create!(kind: 'user', role: 'member', user: @user,
                           nickname: Member.generate_user_nickname(@user), **origin_attrs)
      end
      if m
        # роль админа берётся из пользователя (users.is_admin или привилегия chat_admin)
        role = @user.chat_admin? ? 'admin' : (m.role == 'admin' ? 'member' : m.role)
        m.update_column(:role, role) if m.role != role
      end
      m
    end

    def member_for_guest(create)
      m = guest_from_cookie
      return m if m || !create

      token = SecureRandom.urlsafe_base64(32)
      m = Member.create!(kind: 'guest', role: 'guest', guest_token_digest: Member.digest_token(token),
                         nickname: Member.generate_guest_nickname, **origin_attrs)
      if @cookies
        @cookies.permanent.signed[GUEST_COOKIE] = { value: token, httponly: true, same_site: :lax }
      end
      m
    end

    def guest_from_cookie
      return nil unless @cookies

      token = @cookies.signed[GUEST_COOKIE]
      token.present? ? Member.find_by(guest_token_digest: Member.digest_token(token)) : nil
    end

    def origin_attrs
      landing = landing_cookie
      {
        ui_lang: @locale,
        landing_url: safe_path(landing['u']),
        landing_referrer: landing['r'],
        landing_at: (Time.zone.at(landing['t'].to_i / 1000) if landing['t'].to_i > 0),
        chat_entry_url: @cookies && safe_path(@cookies[ENTRY_COOKIE])
      }
    end

    def landing_cookie
      return {} unless @cookies

      data = JSON.parse(@cookies[LANDING_COOKIE].to_s) # Rack уже раскодировал значение
      data.is_a?(Hash) ? data.transform_values { |v| v.to_s[0, 500] } : {}
    rescue JSON::ParserError
      {}
    end

    # Cookie может подделать кто угодно, а ссылки потом видит админ:
    # принимаем только относительные пути этого сайта.
    def safe_path(value)
      path = value.to_s[0, 500]
      path if path.match?(%r{\A/(?![/\\])[^\s<>"]*\z})
    end

    # Обновляем язык интерфейса (по нему флажок), IP и время последнего визита
    def touch!(m)
      attrs = { ui_lang: @locale, ip_hash: Member.hash_ip(@request.remote_ip) }
      entry = @cookies && safe_path(@cookies[ENTRY_COOKIE])
      attrs[:chat_entry_url] = entry if entry
      attrs[:last_seen_at] = Time.current if m.last_seen_at.nil? || m.last_seen_at < 5.minutes.ago
      attrs.select! { |k, v| m.public_send(k) != v }
      m.update_columns(attrs) if attrs.any?
    end
  end
end
