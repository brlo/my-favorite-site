class CreateApiTokens < ActiveRecord::Migration[8.1]
  # Долгоживущие токены Android-приложения. В базе — только digest,
  # сам токен возвращается приложению при входе и хранится на устройстве.
  def change
    create_table :api_tokens do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :token_digest, null: false
      t.string :device
      t.datetime :last_used_at
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :api_tokens, :token_digest, unique: true
  end
end
