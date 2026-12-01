module Chat
  # Представление сообщения для JSON API мобильного приложения.
  # HTML собирается на сервере (Chat::RichText), клиент его только показывает;
  # права зрителя отдаются отдельным блоком can, чтобы приложение не угадывало.
  class MessagePayload
    def initialize(message, viewer:, my_reactions: [])
      @message = message
      @viewer = viewer
      @my_reactions = Array(my_reactions).map(&:to_s)
    end

    def as_json
      m = @message
      {
        id: m.id,
        room_id: m.room_id,
        kind: m.kind,
        status: m.status,
        visibility: m.visibility,
        lang: m.lang,
        created_at: m.created_at.iso8601,
        edited_at: m.edited_at&.iso8601,
        edits_count: m.edits_count,
        deleted: m.deleted?,
        pending: m.pending?,
        direct: m.direct?,
        body_html: m.body_html,
        body_text: m.body_text,
        author: author_payload(m.member),
        reply_to: reply_payload(m),
        reactions: m.reactions_summary,
        my_reactions: @my_reactions,
        can: can_payload(m)
      }
    end

    private

    def author_payload(member)
      {
        id: member.id,
        nickname: member.nickname,
        lang: member.ui_lang,
        flag: member.flag,
        title: member.title,
        role: member.admin? ? 'admin' : (member.staff? ? 'moderator' : member.role),
        staff: member.staff?,
        bot: member.bot?,
        verified: member.verified?,
        avatar_url: member.avatar.present? ? member.avatar.url : nil
      }
    end

    def reply_payload(message)
      return nil unless message.reply_to_id

      if message.reply_preview_visible?
        {
          id: message.reply_to_id,
          author: message.reply_to.member.nickname,
          text: message.reply_to.body_text.to_s.squish.truncate(120),
          unavailable: false
        }
      else
        { id: message.reply_to_id, author: nil, text: nil, unavailable: true }
      end
    end

    def can_payload(message)
      viewer = @viewer
      {
        edit: message.editable_by?(viewer),
        delete: message.deletable_by?(viewer),
        approve: message.approvable_by?(viewer),
        react: viewer.present? && viewer.verified? && !viewer.banned? && message.visible_to?(viewer),
        translate: Chat::Translator.translatable?(message.lang, viewer&.ui_lang)
      }
    end
  end
end
