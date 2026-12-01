module Api
  module Chat
    # GET    /api/chat/rooms/:slug/messages
    # POST   /api/chat/rooms/:slug/messages
    # PATCH  /api/chat/messages/:id
    # DELETE /api/chat/messages/:id
    # POST   /api/chat/messages/:id/react|approve|translate
    class MessagesController < BaseController
      before_action :set_room, only: %i[index create]
      before_action :set_message, only: %i[update destroy react approve translate]

      rescue_from ::Chat::RichText::Invalid do |e|
        code = e.message == 'too long' ? :too_long : :invalid_body
        render_error(code, status: :unprocessable_entity, count: ::Chat::MAX_TEXT_LENGTH)
      end
      rescue_from ActionController::ParameterMissing do
        render_error(:invalid_body, status: :bad_request)
      end

      def index
        scope = @room.messages.visible_to(current_chat_member)
                     .includes(:member, reply_to: :member)
        limit = params[:limit].present? ? params[:limit].to_i.clamp(1, 100) : ::Chat::PAGE_SIZE

        if params[:before].present?
          scope = scope.where('chat_messages.id < ?', params[:before].to_i)
        elsif params[:after].present?
          scope = scope.where('chat_messages.id > ?', params[:after].to_i)
        end

        messages = if params[:after].present?
                     scope.order(id: :asc).limit(limit).to_a
                   else
                     scope.order(id: :desc).limit(limit).to_a.reverse
                   end

        render json: {
          room: ::Chat::RoomPayload.new(@room, member: current_chat_member).as_json,
          messages: messages_json(messages),
          has_more: messages.size == limit,
          last_id: messages.last&.id,
          wait_seconds: ::Chat::RateLimiter.wait_seconds(current_chat_member)
        }
      end

      def create
        member = current_chat_member
        return render_error(:banned, status: :forbidden) if member.banned?
        return render_error(:muted, status: :forbidden) if member.muted?
        return render_error(:closed, status: :forbidden) unless @room.posting_allowed_for?(member)

        # Тело проверяем до занятия слота, чтобы ошибочный запрос не блокировал на 5 минут.
        rich = ::Chat::RichText.new(params.require(:body), allow_links: member.staff?).call

        reply_to = if params[:reply_to_id].present?
                     @room.messages.find_by(id: params[:reply_to_id])
                   end
        reply_to = nil unless reply_to&.visible_to?(member)

        message = @room.messages.new(
          member: member, reply_to: reply_to, kind: 'text', lang: member.ui_lang,
          status: member.verified? ? 'published' : 'pending',
          body_json: rich.json, body_html: rich.html, body_text: rich.text
        )
        if (recipient = direct_recipient(member, reply_to))
          message.visibility = 'direct'
          message.recipient_member = recipient
        end

        if (wait = ::Chat::RateLimiter.acquire(member))
          return render_error(:rate_limited, status: :too_many_requests, retry_after: wait)
        end

        begin
          message.save!
        rescue ActiveRecord::RecordInvalid
          ::Chat::RateLimiter.release(member)
          return render_error(:invalid_body, status: :unprocessable_entity)
        end

        ::Chat::Broadcaster.message(message)
        render json: {
          message: message_json(message),
          retry_after: member.rate_limited? ? ::Chat::POST_INTERVAL.to_i : 0
        }, status: :created
      end

      def update
        return render_error(:forbidden, status: :forbidden) unless @message.editable_by?(current_chat_member)
        return render_error(:closed, status: :forbidden) unless @message.room.posting_allowed_for?(current_chat_member)

        @message.apply_edit!(params.require(:body), editor: current_chat_member)
        ::Chat::Broadcaster.message(@message)
        render json: { message: message_json(@message) }
      end

      def destroy
        return render_error(:forbidden, status: :forbidden) unless @message.deletable_by?(current_chat_member)

        @message.soft_delete!(by: current_chat_member)
        ::Chat::Broadcaster.message(@message)
        render json: { id: @message.id, deleted: true }
      end

      def react
        member = current_chat_member
        emoji = params[:emoji].to_s
        unless member.verified? && !member.banned? && @message.visible_to?(member)
          return render_error(:forbidden, status: :forbidden)
        end
        return render_error(:invalid_body, status: :unprocessable_entity) unless ::Chat::REACTIONS.include?(emoji)

        unless ::Chat::RateLimiter.allow?("chat:react:#{member.id}", limit: 30, period: 1.minute)
          return render_error(:too_many_requests, status: :too_many_requests)
        end

        existing = @message.reactions.find_by(member: member, emoji: emoji)
        if existing
          existing.destroy!
          active = false
        else
          begin
            @message.reactions.create!(member: member, emoji: emoji)
          rescue ActiveRecord::RecordNotUnique
            nil
          end
          active = true
        end
        @message.recount_reactions!
        ::Chat::Broadcaster.reactions(@message)
        render json: { id: @message.id, reactions: @message.reactions_summary, emoji: emoji, active: active }
      end

      def approve
        return render_error(:forbidden, status: :forbidden) unless @message.approvable_by?(current_chat_member)

        replies = @message.approve!(by: current_chat_member)
        ::Chat::Broadcaster.message(@message)
        replies.each { |reply| ::Chat::Broadcaster.message(reply) }
        render json: { message: message_json(@message) }
      end

      def translate
        to = params[:to].presence || current_chat_member.ui_lang
        unless @message.visible_to?(current_chat_member) || @message.public?
          return render_error(:forbidden, status: :forbidden)
        end
        unless ::Chat::Translator.translatable?(@message.lang, to)
          return render_error(:cant_translate, status: :unprocessable_entity)
        end

        if (html = @message.cached_translation(to))
          return render json: { id: @message.id, lang: to, html: html }
        end

        unless ::Chat::RateLimiter.allow?(
          "chat:tr:#{current_chat_member.id}", limit: ::Chat::Translator::LIMIT_PER_HOUR, period: 1.hour
        )
          return render_error(:too_many_requests, status: :too_many_requests)
        end

        html = ::Chat::MessageTranslation.call(@message, to: to)
        render json: { id: @message.id, lang: to, html: html }
      rescue ::Chat::Translator::Error => e
        Rails.logger.warn("[chat] translate failed: #{e.message}")
        render_error(:translate_failed, status: :bad_gateway)
      end

      private

      def set_room
        @room = find_room!
      end

      def set_message
        @message = ::Chat::Message.alive.find_by(id: params[:id])
        render_error(:not_found, status: :not_found) if @message.nil?
      end

      # Ответ админа на скрытое (неодобренное/личное) сообщение по умолчанию тоже личный:
      # его видят только собеседник и админы.
      def direct_recipient(member, reply_to)
        return nil unless member.staff? && reply_to && !reply_to.public?

        target = reply_to.member.staff? ? reply_to.recipient_member : reply_to.member
        target unless target.nil? || target.staff?
      end
    end
  end
end
