module Chat
  # Перевод сообщения с кэшированием и защитой от параллельных запросов.
  # Вынесено из контроллера, чтобы одинаково работало и на сайте, и в API приложения.
  class MessageTranslation
    def self.call(message, to:)
      to = to.to_s
      if (cached = message.cached_translation(to))
        return cached
      end

      lock_key = "chat:tr:lock:#{message.id}:#{to}"
      locked = ::RedisConnectionPool.set(lock_key, 1, nx: true, ex: 20)
      unless locked
        10.times do
          sleep 0.5
          cached = message.reload.cached_translation(to)
          return cached if cached
        end
      end

      version = message.edits_count
      raw = Chat::Translator.translate_html(
        message.body_html, from: message.lang, to: to, plain_text: message.body_text
      )
      html = sanitize(raw)
      message.store_translation!(to, html, version: version)
      html
    ensure
      ::RedisConnectionPool.del(lock_key) if locked
    end

    # Ответ внешнего сервиса тоже чистим: разрешаем только те теги, что строит Chat::RichText.
    def self.sanitize(html)
      Sanitize.fragment(
        html,
        elements: %w[p blockquote br strong u s a],
        attributes: { 'a' => %w[href] },
        protocols: { 'a' => { 'href' => %w[http https] } },
        add_attributes: { 'a' => { 'rel' => 'nofollow ugc noopener noreferrer', 'target' => '_blank' } }
      )
    end
  end
end
