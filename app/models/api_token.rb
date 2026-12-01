require 'digest'

# Токен входа в мобильном приложении. Один пользователь может иметь
# несколько устройств; отзыв — по одному токену (выход) или все сразу.
class ApiToken < ApplicationRecord
  TTL = 180.days

  belongs_to :user

  validates :token_digest, presence: true, uniqueness: true
  validates :expires_at, presence: true

  scope :alive, -> { where(revoked_at: nil).where(expires_at: Time.current..) }

  class << self
    def digest(token)
      Digest::SHA256.hexdigest(token.to_s)
    end

    # Возвращает [токен, запись]; токен показывается клиенту один раз.
    def issue(user, device: nil)
      token = SecureRandom.urlsafe_base64(32)
      record = create!(
        user: user,
        token_digest: digest(token),
        device: device.to_s.squish[0, 200].presence,
        expires_at: TTL.from_now,
        last_used_at: Time.current
      )
      [token, record]
    end

    def authenticate(token)
      token = token.to_s
      return nil if token.empty?

      record = find_by(token_digest: digest(token))
      return nil unless record
      return nil if record.revoked? || record.expired?
      return nil if record.user.nil? || record.user.is_blocked

      if record.last_used_at.nil? || record.last_used_at < 5.minutes.ago
        record.update_column(:last_used_at, Time.current)
      end
      record
    end
  end

  def revoked? = revoked_at.present?
  def expired? = expires_at <= Time.current

  def revoke!
    update!(revoked_at: Time.current)
  end
end
