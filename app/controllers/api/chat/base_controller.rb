module Api
  module Chat
    # Общая часть JSON API чата для мобильного приложения.
    # Авторизация — токен устройства в X-Chat-Token; куки и сессия сайта
    # здесь не используются.
    class BaseController < ActionController::API
      TOKEN_HEADER = ::Chat::Device::HEADER

      before_action :set_locale
      before_action :authenticate_chat_member!

      attr_reader :current_chat_member, :current_api_user

      private

      def set_locale
        value = params[:locale].to_s.presence || request.headers['Accept-Language'].to_s.split(',').first.to_s.split('-').first
        ::I18n.locale = value if ::I18n.available_locales.map(&:to_s).include?(value)
      end

      def authenticate_chat_member!
        if bearer_token.present?
          return render_error(:unauthorized, status: :unauthorized) if current_api_user.nil?

          @current_chat_member = ::Chat::Identity.new(
            request: request, cookies: nil, user: current_api_user, locale: ::I18n.locale
          ).member(create: true)
        else
          token = request.headers[TOKEN_HEADER].to_s
          @current_chat_member = if token.present?
                                   ::Chat::Identity.new(
                                     request: request, cookies: nil, user: nil,
                                     locale: ::I18n.locale, token: token
                                   ).member
                                 end
        end
        render_error(:unauthorized, status: :unauthorized) if @current_chat_member.nil?
      end

      def bearer_token
        request.headers['Authorization'].to_s[/\ABearer (.+)\z/, 1]
      end

      # Пользователь по токену приложения; для гостя — nil.
      def current_api_user
        return @current_api_user if defined?(@current_api_user)

        record = ::ApiToken.authenticate(bearer_token)
        @current_api_user = record&.user
      end

      def render_error(code, status:, **extra)
        render json: { error: code.to_s, code: code.to_s, **extra }, status: status
      end

      def find_room!
        slug = params[:slug].to_s
        room = ::Chat::Room.find_by(slug: slug)
        render_error(:not_found, status: :not_found) if room.nil?
        room
      end

      def find_message!(room)
        message = room.messages.alive.find_by(id: params[:id])
        render_error(:not_found, status: :not_found) if message.nil?
        message
      end

      def user_json(user)
        {
          id: user.id,
          username: user.username,
          name: user.name.presence || user.username,
          admin: user.chat_admin? == true,
          activated: user.activated?
        }
      end

      def member_json(member)
        {
          id: member.id,
          nickname: member.nickname,
          lang: member.ui_lang,
          flag: member.flag,
          title: member.title,
          role: member.role,
          staff: member.staff?,
          bot: member.bot?,
          verified: member.verified?,
          guest: member.guest?
        }
      end

      def rooms_json(member)
        ::Chat::Room.order(:id).map { |room| ::Chat::RoomPayload.new(room, member: member).as_json }
      end

      def message_json(message, viewer: current_chat_member, my_reactions: [])
        ::Chat::MessagePayload.new(message, viewer: viewer, my_reactions: my_reactions).as_json
      end

      # Реакции текущего зрителя для набора сообщений: {message_id => [emoji]}.
      def my_reactions_map(messages)
        return {} if current_chat_member.nil? || messages.empty?

        ::Chat::Reaction.where(member: current_chat_member, message_id: messages.map(&:id))
                        .pluck(:message_id, :emoji)
                        .group_by(&:first)
                        .transform_values { |rows| rows.map(&:last) }
      end

      def messages_json(messages, viewer: current_chat_member)
        reactions = my_reactions_map(messages)
        messages.map { |m| message_json(m, viewer: viewer, my_reactions: reactions[m.id] || []) }
      end
    end
  end
end
