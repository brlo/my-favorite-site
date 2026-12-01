class CreateChatReads < ActiveRecord::Migration[8.1]
  # Прочитанное состояние по комнатам. Раньше был один chat_members.last_read_message_id
  # на все чаты; с несколькими комнатами он не годится: прочтение одной комнаты
  # сдвигало бы счётчик во всех остальных.
  def up
    create_table :chat_reads do |t|
      t.references :member, null: false, foreign_key: { to_table: :chat_members }, index: false
      t.references :room, null: false, foreign_key: { to_table: :chat_rooms }, index: false
      t.bigint :last_read_message_id, null: false, default: 0
      t.timestamps
    end
    add_index :chat_reads, %i[member_id room_id], unique: true
    add_index :chat_reads, :room_id

    # Переносим текущий счётчик в общую комнату, чтобы у действующих участников
    # не появилось «99+» после перехода на таблицу.
    room_id = select_value("SELECT id FROM chat_rooms WHERE slug = 'general' LIMIT 1")
    return unless room_id

    execute <<~SQL
      INSERT INTO chat_reads (member_id, room_id, last_read_message_id, created_at, updated_at)
      SELECT id, #{room_id.to_i}, last_read_message_id, NOW(), NOW()
      FROM chat_members
      ON CONFLICT (member_id, room_id) DO NOTHING
    SQL
  end

  def down
    drop_table :chat_reads
  end
end
