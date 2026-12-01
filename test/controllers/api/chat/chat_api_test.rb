require 'test_helper'

# JSON API чата для Android-приложения: гостевая сессия по токену устройства,
# комнаты, сообщения, реакции, прочитанное и тикет для WebSocket.
class Api::Chat::ChatApiTest < ActionDispatch::IntegrationTest
  BODY = {
    'type' => 'doc',
    'content' => [{ 'type' => 'paragraph', 'content' => [{ 'type' => 'text', 'text' => 'Привет' }] }]
  }.freeze
  IP = '10.0.9.31'

  setup do
    @room = Chat.default_room
    @other_room = Chat::Room.create!(slug: 'prayer', title: 'Молитва')
    @admin = member('user', 'admin')
    @guest, @token = device_member
    @redis_keys = [
      "chat:rl:m:#{@guest.id}",
      "chat:rl:ip:#{Chat::Member.hash_ip('127.0.0.1')}",
      "chat:session:#{Chat::Member.hash_ip(IP)}"
    ]
    ::RedisConnectionPool.del(*@redis_keys)
  end

  teardown do
    ::RedisConnectionPool.del(*@redis_keys) if @redis_keys.any?
  end

  # ---------- сессия ----------

  test 'сессия создаёт гостя и возвращает токен устройства и комнаты' do
    post '/api/chat/session', params: { locale: 'ru' }, as: :json,
                              headers: { 'REMOTE_ADDR' => IP }
    assert_response :success

    data = json_body
    assert data['token'].present?
    assert_equal 'guest', data.dig('member', 'role')
    assert_equal true, data.dig('member', 'guest')
    assert_equal %w[general prayer], data['rooms'].map { |r| r['slug'] }
    assert_equal 'ru', data.dig('member', 'lang')

    token = data['token']
    get '/api/chat/rooms', headers: { 'X-Chat-Token' => token }
    assert_response :success
    assert_equal 2, json_body['rooms'].size
  end

  test 'повторная сессия с тем же токеном не создаёт второго гостя' do
    post '/api/chat/session', params: { locale: 'en' }, as: :json,
                              headers: { 'REMOTE_ADDR' => IP }
    token = json_body['token']
    member_id = json_body.dig('member', 'id')

    assert_no_difference('Chat::Member.count') do
      post '/api/chat/session', params: { locale: 'ru' }, as: :json,
                                headers: { 'REMOTE_ADDR' => IP, 'X-Chat-Token' => token }
    end
    assert_response :success
    assert_equal member_id, json_body.dig('member', 'id')
    assert_equal token, json_body['token']
  end

  test 'без токена API отвечает 401, а не создаёт гостя' do
    assert_no_difference('Chat::Member.count') do
      get '/api/chat/rooms'
    end
    assert_response :unauthorized
    assert_equal 'unauthorized', json_body['code']
  end

  # ---------- подписи ----------

  test 'подписи чата приходят на языке приложения' do
    get '/api/chat/i18n', params: { locale: 'ru' }
    assert_response :success
    assert_equal 'Чат', json_body.dig('strings', 'title')
    assert_equal 'Показать всем', json_body.dig('strings', 'approve')
    assert_equal 'админ', json_body.dig('strings', 'roles', 'admin')

    get '/api/chat/i18n', params: { locale: 'ja' }
    assert_response :success
    assert_equal 'チャット', json_body.dig('strings', 'title')
  end

  # ---------- комнаты и сообщения ----------

  test 'лента комнаты видит опубликованное и своё скрытое, но не чужое скрытое' do
    public_msg = post_message(@admin, text: 'Всем')
    own_pending = post_message(@guest, text: 'Мой вопрос')
    other, = device_member
    foreign_pending = post_message(other, text: 'Чужой вопрос')

    get "/api/chat/rooms/#{@room.slug}/messages", headers: { 'X-Chat-Token' => @token }
    assert_response :success
    ids = json_body['messages'].map { |m| m['id'] }

    assert_includes ids, public_msg.id
    assert_includes ids, own_pending.id
    refute_includes ids, foreign_pending.id
    assert_equal 'pending', json_body['messages'].find { |m| m['id'] == own_pending.id }['status']
  end

  test 'название комнаты отдаётся на языке интерфейса' do
    @other_room.update!(titles: { 'en' => 'Prayer', 'ru' => 'Молитва' })

    get '/api/chat/rooms', params: { locale: 'en' }, headers: { 'X-Chat-Token' => @token }
    assert_response :success
    assert_equal 'Prayer', json_body['rooms'].find { |r| r['slug'] == 'prayer' }['title']

    get '/api/chat/rooms', params: { locale: 'ru' }, headers: { 'X-Chat-Token' => @token }
    assert_equal 'Молитва', json_body['rooms'].find { |r| r['slug'] == 'prayer' }['title']
  end

  test 'сообщения комнаты не смешиваются с другой комнатой' do
    in_general = post_message(@admin, text: 'Общий')
    in_prayer = post_message(@admin, room: @other_room, text: 'Молитва')

    get "/api/chat/rooms/#{@room.slug}/messages", headers: { 'X-Chat-Token' => @token }
    ids = json_body['messages'].map { |m| m['id'] }
    assert_includes ids, in_general.id
    refute_includes ids, in_prayer.id

    get "/api/chat/rooms/#{@other_room.slug}/messages", headers: { 'X-Chat-Token' => @token }
    ids = json_body['messages'].map { |m| m['id'] }
    assert_includes ids, in_prayer.id
    refute_includes ids, in_general.id
  end

  test 'after отдаёт только сообщения новее курсора' do
    first = post_message(@admin, text: 'Первое')
    second = post_message(@admin, text: 'Второе')

    get "/api/chat/rooms/#{@room.slug}/messages",
        params: { after: first.id }, headers: { 'X-Chat-Token' => @token }
    assert_response :success
    assert_equal [second.id], json_body['messages'].map { |m| m['id'] }
  end

  test 'гость создаёт сообщение на модерацию, админ — сразу для всех' do
    post "/api/chat/rooms/#{@room.slug}/messages",
         params: { body: BODY, locale: 'ru' }, as: :json,
         headers: { 'X-Chat-Token' => @token }
    assert_response :created
    message = json_body['message']
    assert_equal 'pending', message['status']
    assert_equal true, message['pending']
    assert_equal 'Привет', message['body_text']
    assert_equal 'guest', message.dig('author', 'role')

    post "/api/chat/rooms/#{@room.slug}/messages",
         params: { body: BODY, locale: 'ru' }, as: :json,
         headers: { 'X-Chat-Token' => admin_token }
    assert_response :created
    assert_equal 'published', json_body.dig('message', 'status')
  end

  test 'пустое сообщение не создаётся и не занимает лимит' do
    post "/api/chat/rooms/#{@room.slug}/messages",
         params: { body: { type: 'doc', content: [] } }, as: :json,
         headers: { 'X-Chat-Token' => @token }
    assert_response :unprocessable_entity
    assert_equal 'invalid_body', json_body['code']

    # Слот не занят: следующее (нормальное) сообщение проходит.
    post "/api/chat/rooms/#{@room.slug}/messages",
         params: { body: BODY }, as: :json,
         headers: { 'X-Chat-Token' => @token }
    assert_response :created
  end

  test 'второе сообщение гостя упирается в лимит' do
    post "/api/chat/rooms/#{@room.slug}/messages",
         params: { body: BODY }, as: :json, headers: { 'X-Chat-Token' => @token }
    assert_response :created

    post "/api/chat/rooms/#{@room.slug}/messages",
         params: { body: BODY }, as: :json, headers: { 'X-Chat-Token' => @token }
    assert_response :too_many_requests
    assert_equal 'rate_limited', json_body['code']
    assert_operator json_body['retry_after'], :>, 0
  end

  test 'закрытая комната не принимает сообщения гостя' do
    @room.posting_closed!(true)

    post "/api/chat/rooms/#{@room.slug}/messages",
         params: { body: BODY }, as: :json, headers: { 'X-Chat-Token' => @token }
    assert_response :forbidden
    assert_equal 'closed', json_body['code']
  ensure
    @room.posting_closed!(false)
  end

  # ---------- реакции ----------

  test 'подтверждённый участник ставит и снимает реакцию, гость — нет' do
    message = post_message(@admin, text: 'Реакция')

    post "/api/chat/messages/#{message.id}/react", params: { emoji: '👍' }, as: :json,
                                                  headers: { 'X-Chat-Token' => @token }
    assert_response :forbidden

    post "/api/chat/messages/#{message.id}/react", params: { emoji: '👍' }, as: :json,
                                                  headers: { 'X-Chat-Token' => admin_token }
    assert_response :success
    assert_equal({ '👍' => 1 }, json_body['reactions'])
    assert_equal true, json_body['active']

    post "/api/chat/messages/#{message.id}/react", params: { emoji: '👍' }, as: :json,
                                                  headers: { 'X-Chat-Token' => admin_token }
    assert_response :success
    assert_equal({}, json_body['reactions'])
    assert_equal false, json_body['active']
  end

  # ---------- прочитанное ----------

  test 'прочитанное считается по каждой комнате отдельно' do
    general_msg = post_message(@admin, text: 'Общее')
    prayer_msg = post_message(@admin, room: @other_room, text: 'Молитвенное')

    get '/api/chat/unread', headers: { 'X-Chat-Token' => @token }
    assert_response :success
    assert_equal 2, json_body['count']
    assert_equal({ 'general' => 1, 'prayer' => 1 },
                 json_body['rooms'].to_h { |r| [r['slug'], r['count']] })

    post "/api/chat/rooms/#{@room.slug}/read", params: { id: general_msg.id }, as: :json,
                                               headers: { 'X-Chat-Token' => @token }
    assert_response :success
    assert_equal 0, json_body.dig('room', 'unread_count')

    get '/api/chat/unread', headers: { 'X-Chat-Token' => @token }
    assert_equal 1, json_body['count']
    assert_equal 0, json_body['rooms'].find { |r| r['slug'] == 'general' }['count']
    assert_equal 1, json_body['rooms'].find { |r| r['slug'] == 'prayer' }['count']
    assert prayer_msg.id > general_msg.id
  end

  # ---------- WebSocket ----------

  test 'тикет для WebSocket выдаётся по токену и находит участника' do
    post '/api/chat/cable_ticket', headers: { 'X-Chat-Token' => @token }
    assert_response :success
    ticket = json_body['ticket']
    assert ticket.present?
    assert_equal @guest.id, Chat::CableTicket.member(ticket).id

    post '/api/chat/cable_ticket'
    assert_response :unauthorized
  end

  private

  def member(kind, role)
    Chat::Member.create!(
      kind: kind, role: role, nickname: Chat::Member.generate_guest_nickname, ui_lang: 'ru'
    )
  end

  def device_member(locale: 'ru')
    token = SecureRandom.urlsafe_base64(32)
    member = Chat::Member.create!(
      kind: 'guest', role: 'guest', nickname: Chat::Member.generate_guest_nickname,
      ui_lang: locale, guest_token_digest: Chat::Member.digest_token(token)
    )
    [member, token]
  end

  def admin_token
    @admin_token ||= begin
      @admin.update!(guest_token_digest: Chat::Member.digest_token('admin-test-token'))
      'admin-test-token'
    end
  end

  def post_message(member, room: @room, text: 'Текст', **attrs)
    doc = {
      'type' => 'doc',
      'content' => [{ 'type' => 'paragraph', 'content' => [{ 'type' => 'text', 'text' => text }] }]
    }
    message = room.messages.new(
      member: member, kind: 'text', lang: member.ui_lang,
      status: member.verified? ? 'published' : 'pending', **attrs
    )
    message.assign_body(doc, allow_links: false)
    message.save!
    message
  end

  def json_body
    JSON.parse(response.body)
  end
end
