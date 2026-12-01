class AddTitlesToChatRooms < ActiveRecord::Migration[8.1]
  # Названия комнат на языках интерфейса: {"ru" => "Молитва", "en" => "Prayer"}.
  # title остаётся запасным вариантом для старых комнат и языков без перевода.
  def change
    add_column :chat_rooms, :titles, :jsonb, null: false, default: {}
  end
end
