module Api
  module Chat
    # GET  /api/chat/rooms
    # POST /api/chat/rooms/:slug/read
    class RoomsController < BaseController
      before_action :set_room, only: :read

      def index
        render json: { rooms: rooms_json(current_chat_member) }
      end

      def read
        upto = @room.messages.visible_to(current_chat_member)
                    .where('id <= ?', params[:id].to_i).maximum(:id)
        current_chat_member.mark_chat_read!(upto, room: @room) if upto

        render json: {
          room: ::Chat::RoomPayload.new(@room, member: current_chat_member).as_json
        }
      end

      private

      def set_room
        @room = find_room!
      end
    end
  end
end
