module Tools
  module StringUtils
    class Rubyfy
      # Пример использования:
      # ::Tools::StringUtils::Rubyfy.call("私[わたし]")
      # => <ruby>私<rt>わたし</rt></ruby>
      #
      # Без <rb>: в WebKit (<rb> там устарел) он раздувает минимальную ширину
      # ruby-прогона, и таблица стихов вылезает за экран — заметно во встроенных
      # браузерах Telegram/MAX, которые из-за этого уменьшают всю страницу.

      def self.call(text)
        return text unless text.present?

        text.gsub(/([\p{Han}々]+)\[([\p{Hiragana}\p{Katakana}ー]+)\]/) do
          "<ruby>#{$1}<rt>#{$2}</rt></ruby>".html_safe
        end
      end
    end
  end
end
