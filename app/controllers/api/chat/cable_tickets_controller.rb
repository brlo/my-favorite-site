module Api
  module Chat
    # POST /api/chat/cable_ticket — короткоживущий пропуск для WebSocket.
    class CableTicketsController < BaseController

      def create
        ticket = ::Chat::CableTicket.issue(current_chat_member)
        if ticket.nil?
          return render_error(:service_unavailable, status: :service_unavailable)
        end

        render json: {
          ticket: ticket,
          ttl: ::Chat::CableTicket::TTL.to_i,
          path: '/cable'
        }
      end
    end
  end
end
