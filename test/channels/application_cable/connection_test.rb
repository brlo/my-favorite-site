require 'test_helper'

# Подключение к ActionCable: приложение (Origin https://localhost) пускается
# только по тикету, обычный браузер — по cookie/сессии без тикета.
class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  setup do
    @member = Chat::Member.create!(
      kind: 'guest', role: 'guest', nickname: Chat::Member.generate_guest_nickname, ui_lang: 'ru'
    )
    @ticket = Chat::CableTicket.issue(@member)
  end

  teardown do
    ::RedisConnectionPool.del("chat:cable:ticket:#{@ticket}") if @ticket
  end

  test 'приложение без тикета отклоняется' do
    assert_reject_connection do
      connect params: {}, headers: { 'Origin' => 'https://localhost' }
    end
  end

  test 'приложение с тикетом подключается' do
    connect params: { ticket: @ticket }, headers: { 'Origin' => 'https://localhost' }
    assert_equal @member.id, connection.chat_member_id
  end

  test 'обычный браузер без Origin подключается анонимно' do
    connect
    assert_nil connection.chat_member_id
  end
end
