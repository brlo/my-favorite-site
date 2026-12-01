module Api
  module Chat
    # GET /api/chat/i18n?locale=ru
    # Подписи для экрана чата. Держим их на сервере: в config/locales/chat
    # уже есть все 24 языка сайта, и приложению не нужно дублировать словарь.
    class I18nController < BaseController
      skip_before_action :authenticate_chat_member!, only: :show

      def show
        locale = params[:locale].to_s
        locale = 'en' unless ::I18n.available_locales.map(&:to_s).include?(locale)

        strings = ::I18n.with_locale(locale) do
          {
            title: ::I18n.t('chat.title'),
            rooms: ::I18n.t('menu.chat'),
            send: ::I18n.t('chat.js.send'),
            reply: ::I18n.t('chat.js.reply'),
            cancel: ::I18n.t('chat.js.cancel'),
            delete: ::I18n.t('chat.js.delete'),
            edit: ::I18n.t('chat.js.edit'),
            approve: ::I18n.t('chat.js.approve'),
            react: ::I18n.t('chat.js.react'),
            translate: ::I18n.t('chat.js.translate'),
            show_original: ::I18n.t('chat.js.show_original'),
            translating: ::I18n.t('chat.js.translating'),
            pending: ::I18n.t('chat.js.pending'),
            direct: ::I18n.t('chat.js.direct'),
            edited: ::I18n.t('chat.js.edited'),
            editing: ::I18n.t('chat.js.editing'),
            load_more: ::I18n.t('chat.js.load_more'),
            replying_to: ::I18n.t('chat.js.replying_to'),
            wait: ::I18n.t('chat.js.wait'),
            closed: ::I18n.t('chat.closed_notice'),
            closed_staff: ::I18n.t('chat.closed_staff_notice'),
            guest_hint: ::I18n.t('chat.guest_hint'),
            greeting: ::I18n.t('chat.greeting'),
            confirm_delete: ::I18n.t('chat.js.confirm_delete'),
            login: ::I18n.t('users.buttons.login'),
            login_title: ::I18n.t('users.titles.login'),
            logout: ::I18n.t('users.links.logout'),
            account: ::I18n.t('users.titles.profile'),
            email: ::I18n.t('activemodel.attributes.session.email'),
            password: ::I18n.t('activemodel.attributes.session.password'),
            signup: ::I18n.t('users.buttons.signup'),
            invalid_credentials: ::I18n.t('activemodel.errors.models.session.invalid_credentials'),
            activation_required: ::I18n.t('activemodel.errors.models.session.account_activation_pending'),
            account_blocked: ::I18n.t('users.errors.account_blocked'),
            roles: {
              admin: ::I18n.t('chat.js.role_admin'),
              moderator: ::I18n.t('chat.js.role_moderator'),
              bot: ::I18n.t('chat.js.role_bot')
            },
            errors: {
              forbidden: ::I18n.t('chat.errors.forbidden'),
              banned: ::I18n.t('chat.errors.banned'),
              muted: ::I18n.t('chat.errors.muted'),
              invalid_body: ::I18n.t('chat.errors.invalid_body'),
              too_long: ::I18n.t('chat.errors.too_long', count: ::Chat::MAX_TEXT_LENGTH),
              rate_limited: ::I18n.t('chat.errors.rate_limited'),
              too_many_requests: ::I18n.t('chat.errors.too_many_requests'),
              closed: ::I18n.t('chat.errors.closed'),
              cant_translate: ::I18n.t('chat.errors.cant_translate'),
              translate_failed: ::I18n.t('chat.errors.translate_failed')
            }
          }
        end

        render json: { locale: locale, strings: strings }
      end
    end
  end
end
