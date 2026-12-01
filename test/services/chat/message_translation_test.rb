require 'test_helper'

class Chat::MessageTranslationTest < ActiveSupport::TestCase
  BODY = {
    'type' => 'doc',
    'content' => [{ 'type' => 'paragraph', 'content' => [{ 'type' => 'text', 'text' => 'Привет' }] }]
  }.freeze

  setup do
    @admin = Chat::Member.create!(kind: 'user', role: 'admin', nickname: Chat::Member.generate_guest_nickname)
    @message = Chat.default_room.messages.new(
      member: @admin, kind: 'text', status: 'published', lang: 'ru'
    )
    @message.assign_body(BODY, allow_links: false)
    @message.save!
  end

  test 'перевод кэшируется в сообщении и не ходит во внешний сервис дважды' do
    calls = 0
    stubbing(Chat::Translator, :translate_html, ->(*) { calls += 1; '<p>Hello</p>' }) do
      assert_equal '<p>Hello</p>', Chat::MessageTranslation.call(@message, to: 'en')
      @message.reload
      assert_equal '<p>Hello</p>', Chat::MessageTranslation.call(@message, to: 'en')
    end
    assert_equal 1, calls
    assert_equal '<p>Hello</p>', @message.reload.cached_translation('en')
  ensure
    ::RedisConnectionPool.del("chat:tr:lock:#{@message.id}:en")
  end
end
