module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :chat_member_id

    def connect
      member = find_chat_member
      self.chat_member_id = member&.id

      # Для приложения (Origin https://localhost) пускаем только по тикету:
      # иначе любая локальная страница могла бы открыть сокет с cookie сайта.
      reject_unauthorized_connection if app_origin? && member.nil?
    end

    private

    # Тот же порядок, что и в Chat::Identity: тикет приложения, затем
    # пользователь по сессии, затем гость по cookie.
    def find_chat_member
      ticket = request.query_parameters['ticket'].presence || request.params['ticket']
      if ticket.present?
        Chat::CableTicket.member(ticket)
      elsif app_origin?
        nil
      elsif (user_id = session_user_id)
        Chat::Member.find_by(user_id: user_id)
      elsif (token = cookies.signed[Chat::Identity::GUEST_COOKIE]).present?
        Chat::Member.find_by(guest_token_digest: Chat::Member.digest_token(token))
      end
    end

    def app_origin?
      origin = env['HTTP_ORIGIN'].to_s
      origin == 'https://localhost' || origin == 'capacitor://localhost' ||
        origin.start_with?('http://localhost:')
    end

    def session_user_id
      key = Rails.application.config.session_options[:key]
      cookies.encrypted[key]&.dig('user_id')
    end
  end
end
