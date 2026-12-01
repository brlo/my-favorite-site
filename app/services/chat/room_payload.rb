module Chat
  # Комната в JSON API: то, что нужно списку чатов в приложении.
  class RoomPayload
    def initialize(room, member:)
      @room = room
      @member = member
    end

    def as_json
      summary = @member ? @member.unread_summary(room: @room) : { count: 0, replies: 0 }
      {
        id: @room.id,
        slug: @room.slug,
        title: @room.title_for(@member&.ui_lang || ::I18n.locale),
        posting_closed: @room.posting_closed?,
        can_post: can_post?,
        unread_count: summary[:count].to_i,
        unread_replies: summary[:replies].to_i,
        last_message_at: @room.messages.alive.maximum(:created_at)&.iso8601
      }
    end

    private

    def can_post?
      return false if @member.nil? || @member.banned? || @member.muted?

      @room.posting_allowed_for?(@member)
    end
  end
end
