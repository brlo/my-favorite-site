module Chat
  # Короткоживущий пропуск для WebSocket-соединения из приложения.
  #
  # Приложение не может положиться на cookie сессии, а долгий токен устройства
  # в адресе wss:// попал бы в логи nginx. Поэтому перед подключением оно меняет
  # токен на тикет: случайную строку, за которой в Redis стоит участник.
  # Тикет переиспользуемый в пределах TTL — ActionCable переподключается сам,
  # не запрашивая новый.
  class CableTicket
    TTL = 10.minutes
    KEY_PREFIX = 'chat:cable:ticket:'.freeze

    class << self
      def issue(member)
        ticket = SecureRandom.urlsafe_base64(24)
        ::RedisConnectionPool.set("#{KEY_PREFIX}#{ticket}", member.id, ex: TTL.to_i)
        ticket
      rescue Redis::BaseConnectionError
        nil
      end

      def member(ticket)
        ticket = ticket.to_s
        return nil if ticket.empty?

        member_id = ::RedisConnectionPool.get("#{KEY_PREFIX}#{ticket}")
        member_id.present? ? Member.find_by(id: member_id.to_i) : nil
      rescue Redis::BaseConnectionError
        nil
      end
    end
  end
end
