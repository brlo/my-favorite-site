module Api
  module Auth
    # Вход в мобильное приложение по аккаунту сайта.
    # POST /api/auth/login   {email, password} → {token, user}
    # GET  /api/auth/me      по Authorization: Bearer
    # DELETE /api/auth/session — выход, отзыв текущего токена
    class SessionsController < ActionController::API
      before_action :authenticate_token!, only: %i[show destroy]

      def create
        email = params[:email].to_s.strip
        password = params[:password].to_s
        return render_error(:invalid_request, status: :unprocessable_entity) if email.empty? || password.empty?

        unless ::Chat::RateLimiter.allow?("auth:login:ip:#{request.remote_ip}", limit: 20, period: 15.minutes)
          return render_error(:too_many_requests, status: :too_many_requests)
        end
        unless ::Chat::RateLimiter.allow?(
          "auth:login:email:#{::Chat::Member.hash_ip(email.downcase)}", limit: 10, period: 15.minutes
        )
          return render_error(:too_many_requests, status: :too_many_requests)
        end

        user = User.find_by('lower(email) = ?', email.downcase)
        unless user&.valid_password?(password)
          return render_error(:invalid_credentials, status: :unauthorized)
        end
        return render_error(:activation_required, status: :forbidden) unless user.activated?
        return render_error(:account_blocked, status: :forbidden) if user.is_blocked

        link_guest_member(user)
        token, = ::ApiToken.issue(user, device: device_name)
        render json: { token: token, user: user_json(user) }, status: :created
      end

      def show
        render json: { user: user_json(@api_token.user) }
      end

      def destroy
        @api_token.revoke!
        head :no_content
      end

      private

      def authenticate_token!
        token = request.headers['Authorization'].to_s[/\ABearer (.+)\z/, 1]
        @api_token = ::ApiToken.authenticate(token)
        render_error(:unauthorized, status: :unauthorized) if @api_token.nil?
      end

      # Гость, который уже писал в чат из приложения, после входа становится
      # этим пользователем: история и ник не теряются. Если у пользователя
      # уже есть профиль в чате, гостя не трогаем.
      def link_guest_member(user)
        guest = ::Chat::Device.find(request.headers[::Chat::Device::HEADER].to_s)
        return unless guest && guest.user_id.nil?
        return if ::Chat::Member.exists?(user_id: user.id)

        guest.update!(
          kind: 'user',
          role: user.chat_admin? ? 'admin' : 'member',
          user: user,
          guest_token_digest: nil,
          nickname: ::Chat::Member.generate_user_nickname(user)
        )
      rescue ActiveRecord::RecordInvalid
        nil
      end

      def device_name
        params[:device].presence || request.user_agent.to_s.squish[0, 200].presence
      end

      def user_json(user)
        {
          id: user.id,
          username: user.username,
          name: user.name.presence || user.username,
          email: user.email,
          admin: user.is_admin == true,
          chat_admin: user.chat_admin? == true,
          activated: user.activated?
        }
      end

      def render_error(code, status:)
        render json: { error: code.to_s, code: code.to_s }, status: status
      end
    end
  end
end
