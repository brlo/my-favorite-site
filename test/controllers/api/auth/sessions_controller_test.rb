require 'test_helper'

class Api::Auth::SessionsControllerTest < ActionDispatch::IntegrationTest
  IP = '10.0.10.41'

  setup do
    @email = "auth_#{SecureRandom.hex(4)}@example.com"
    @password = 'secret123'
    @user = create_user(email: @email, password: @password, password_confirmation: @password)
    @room = Chat.default_room
    clean_redis
  end

  teardown { clean_redis }

  test 'вход выдаёт токен, me и выход его отзывают' do
    post '/api/auth/login', params: { email: @email, password: @password }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    assert_response :created
    token = json_body['token']
    assert token.present?
    assert_equal @user.id, json_body.dig('user', 'id')

    get '/api/auth/me', headers: { 'Authorization' => "Bearer #{token}" }
    assert_response :success
    assert_equal @email, json_body.dig('user', 'email')

    delete '/api/auth/session', headers: { 'Authorization' => "Bearer #{token}" }
    assert_response :no_content

    get '/api/auth/me', headers: { 'Authorization' => "Bearer #{token}" }
    assert_response :unauthorized
  end

  test 'неверный пароль и неизвестная почта дают один и тот же код' do
    post '/api/auth/login', params: { email: @email, password: 'wrong' }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    assert_response :unauthorized
    assert_equal 'invalid_credentials', json_body['code']

    post '/api/auth/login', params: { email: 'nobody@example.com', password: 'wrong' }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    assert_response :unauthorized
    assert_equal 'invalid_credentials', json_body['code']
  end

  test 'неактивированный и заблокированный аккаунт не пускаются' do
    pending = create_user(activation_state: 'pending')
    post '/api/auth/login', params: { email: pending.email, password: 'secret123' }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    assert_response :forbidden
    assert_equal 'activation_required', json_body['code']

    blocked = create_user(is_blocked: true)
    post '/api/auth/login', params: { email: blocked.email, password: 'secret123' }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    assert_response :forbidden
    assert_equal 'account_blocked', json_body['code']
  end

  test 'гостевой профиль чата переходит вошедшему пользователю' do
    guest, guest_token = device_member
    post '/api/auth/login',
         params: { email: @email, password: @password }, as: :json,
         headers: { 'REMOTE_ADDR' => IP, 'X-Chat-Token' => guest_token }
    assert_response :created

    guest.reload
    assert_equal @user.id, guest.user_id
    assert_equal 'member', guest.role
    assert_nil guest.guest_token_digest
    assert_equal @user.id, Chat::Member.find_by(user_id: @user.id).user_id
  end

  test 'администратор получает админский профиль в чате' do
    admin = create_user(is_admin: true)
    post '/api/auth/login', params: { email: admin.email, password: 'secret123' }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    assert_response :created
    assert_equal true, json_body.dig('user', 'chat_admin')
    token = json_body['token']

    post '/api/chat/session', params: { locale: 'ru' }, as: :json,
                              headers: { 'Authorization' => "Bearer #{token}" }
    assert_response :success
    assert_equal 'admin', json_body.dig('member', 'role')
    assert_equal true, json_body.dig('member', 'staff')
    assert_equal true, json_body.dig('member', 'verified')
  end

  test 'админ пишет через приложение сразу для всех и одобряет скрытое' do
    admin = create_user(is_admin: true)
    post '/api/auth/login', params: { email: admin.email, password: 'secret123' }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    token = json_body['token']

    post '/api/chat/rooms/general/messages', params: { body: BODY, locale: 'ru' }, as: :json,
                                             headers: { 'Authorization' => "Bearer #{token}" }
    assert_response :created
    assert_equal 'published', json_body.dig('message', 'status')
    assert_equal 'admin', json_body.dig('message', 'author', 'role')

    guest = Chat::Member.create!(
      kind: 'guest', role: 'guest', nickname: Chat::Member.generate_guest_nickname, ui_lang: 'ru'
    )
    pending = post_message(guest)

    post "/api/chat/messages/#{pending.id}/approve", params: {}, as: :json,
                                                     headers: { 'Authorization' => "Bearer #{token}" }
    assert_response :success
    assert_equal 'published', pending.reload.status
  end

  test 'обычный подтверждённый пользователь пишет сразу для всех' do
    post '/api/auth/login', params: { email: @email, password: @password }, as: :json,
                            headers: { 'REMOTE_ADDR' => IP }
    token = json_body['token']

    post '/api/chat/rooms/general/messages', params: { body: BODY, locale: 'ru' }, as: :json,
                                             headers: { 'Authorization' => "Bearer #{token}" }
    assert_response :created
    assert_equal 'published', json_body.dig('message', 'status')
    assert_equal true, json_body.dig('message', 'author', 'verified')
  end

  private

  BODY = {
    'type' => 'doc',
    'content' => [{ 'type' => 'paragraph', 'content' => [{ 'type' => 'text', 'text' => 'Привет' }] }]
  }.freeze

  def post_message(member)
    message = Chat.default_room.messages.new(
      member: member, kind: 'text', lang: member.ui_lang, status: member.verified? ? 'published' : 'pending'
    )
    message.assign_body(BODY, allow_links: false)
    message.save!
    message
  end

  def device_member
    token = SecureRandom.urlsafe_base64(32)
    member = Chat::Member.create!(
      kind: 'guest', role: 'guest', nickname: Chat::Member.generate_guest_nickname,
      ui_lang: 'ru', guest_token_digest: Chat::Member.digest_token(token)
    )
    [member, token]
  end

  def clean_redis
    ::RedisConnectionPool.del(
      "auth:login:ip:#{IP}",
      "auth:login:email:#{Chat::Member.hash_ip(@email)}",
      "auth:login:email:#{Chat::Member.hash_ip('pending')}"
    )
  end

  def json_body
    JSON.parse(response.body)
  end
end
