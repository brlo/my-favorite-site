module Api
  module Chat
    # GET /api/chat/unread — общий счётчик и разбивка по комнатам.
    class UnreadController < BaseController

      def show
        counts = ::Chat::Room.order(:id).map do |room|
          summary = current_chat_member.unread_summary(room: room)
          { id: room.id, slug: room.slug, count: summary[:count].to_i, replies: summary[:replies].to_i }
        end

        render json: {
          count: counts.sum { |row| row[:count] },
          replies: counts.sum { |row| row[:replies] },
          rooms: counts
        }
      end
    end
  end
end
