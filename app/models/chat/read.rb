module Chat
  # Отметка «прочитано до сообщения N» отдельно для каждой комнаты.
  # Одна строка на пару участник + комната; назад счётчик не откатывается.
  class Read < ApplicationRecord
    belongs_to :member, class_name: 'Chat::Member'
    belongs_to :room, class_name: 'Chat::Room'

    validates :last_read_message_id, numericality: { greater_than_or_equal_to: 0 }

    class << self
      # Отметить прочитанным всё до upto_id включительно.
      # false — если это не двигает счётчик вперёд.
      def mark!(member, room, upto_id)
        value = upto_id.to_i
        return false if value <= last_read_id(member, room)

        connection.exec_query(
          <<~SQL,
            INSERT INTO chat_reads (member_id, room_id, last_read_message_id, created_at, updated_at)
            VALUES ($1, $2, $3, NOW(), NOW())
            ON CONFLICT (member_id, room_id) DO UPDATE
              SET last_read_message_id = GREATEST(chat_reads.last_read_message_id, EXCLUDED.last_read_message_id),
                  updated_at = NOW()
          SQL
          'Chat::Read mark',
          [member.id, room.id, value]
        )
        true
      end

      def last_read_id(member, room)
        return 0 if member.nil? || room.nil?

        where(member_id: member.id, room_id: room.id).pick(:last_read_message_id).to_i
      end
    end
  end
end
