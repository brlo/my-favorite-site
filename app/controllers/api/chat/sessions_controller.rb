module Api
  module Chat
    # POST /api/chat/session
    # Первый вход из приложения: выдаёт гостевой токен устройства.
    # Повторный вызов с тем же токеном возвращает того же участника.
    class SessionsController < BaseController
      skip_before_action :authenticate_chat_member!, only: :create

      def create
        # Вошедший пользователь: отдельный гостевой токен не выдаём,
        # приложение продолжает носить Authorization: Bearer.
        if bearer_token.present?
          return render_error(:unauthorized, status: :unauthorized) if current_api_user.nil?

          member = ::Chat::Identity.new(
            request: request, cookies: nil, user: current_api_user, locale: ::I18n.locale
          ).member(create: true)
          return render json: {
            member: member_json(member),
            rooms: rooms_json(member),
            user: user_json(current_api_user)
          }
        end

        token = request.headers[TOKEN_HEADER].to_s
        member = token.present? ? ::Chat::Device.find(token) : nil

        if member
          # Обновляем язык интерфейса и отметку визита, не создавая дубль.
          member = ::Chat::Identity.new(
            request: request, cookies: nil, user: nil, locale: ::I18n.locale, token: token
          ).member || member
        else
          unless ::Chat::RateLimiter.allow?(
            "chat:session:#{::Chat::Member.hash_ip(request.remote_ip)}", limit: 20, period: 1.hour
          )
            return render_error(:too_many_requests, status: :too_many_requests)
          end

          member, token = ::Chat::Device.start(request: request, locale: ::I18n.locale)
        end

        render json: {
          token: token,
          member: member_json(member),
          rooms: rooms_json(member)
        }
      end
    end
  end
end
