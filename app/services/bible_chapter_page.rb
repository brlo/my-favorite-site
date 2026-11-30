# Всё, что нужно для показа главы Библии: стихи, комментарии, карта цитирования,
# заголовок, описание, хлебные крошки. Контроллер только раскладывает это по переменным шаблона.
class BibleChapterPage
  # Подстрочник — не отдельный язык, а режим чтения поверх обычного перевода.
  # Переводы слов подстрочника есть для этих языков, поэтому режим доступен
  # поверх любого перевода на такой язык (ru, cu, en, ja). У церковнославянских
  # переводов (cu) подстрочные слова русские.
  INTERLINEAR_LANGS = %w[ru cu en ja].freeze

  # Старые адреса, где подстрочник был отдельным «языком»: /ru/gr-ru/...
  # Нужны для редиректа на обычный перевод; режим при этом не включаем.
  LEGACY_INTERLINEAR_LANGS = { 'gr-ru' => 'ru', 'gr-en' => 'eng-nkjv', 'gr-jp' => 'jp-ni' }.freeze

  # Греческий текст и подстрочный перевод слов хранятся под этим кодом
  INTERLINEAR_DATA_TR_CODE = 'gr-ru'

  attr_reader :content_lang, :book_code, :chapter, :ui_locale

  # content_lang - код перевода Библии (ru, eng-nkjv...), ui_locale - язык интерфейса
  def initialize(content_lang:, book_code:, chapter:, ui_locale:, orthodox: false, interlinear: false)
    @content_lang = content_lang
    @book_code = book_code
    @chapter = chapter.to_i
    @ui_locale = ui_locale.to_s
    @orthodox = orthodox
    @interlinear = interlinear
  end

  # В jp-box с кнопкой 「正教」 названия книг — церковные (см. JP_BOX_ORTHODOX_BOOKS).
  def orthodox_names?
    @content_lang == 'jp-box' && @orthodox
  end

  def book_name(kind)
    if orthodox_names?
      map = kind == :short ? ::JP_BOX_ORTHODOX_SHORT : ::JP_BOX_ORTHODOX_BOOKS
      name = map[book_code]
      return name if name.present?
    end
    ::I18n.t("books.#{kind}.#{book_code}")
  end

  # Для этого перевода есть подстрочник: смотрим на язык текста, а не на код перевода.
  # Так он доступен и для jp-box/jp-joc, и для en-nrsv, и для церковнославянских переводов.
  def interlinear_available?
    INTERLINEAR_LANGS.include?(::BIB_LANG_BY_TRANSLATION[content_lang])
  end

  # Включён режим подстрочника. Если для языка подстрочника нет, режим ничего не меняет.
  def is_interliner?
    @interlinear && interlinear_available?
  end

  # Основной текст всегда берём из выбранного перевода: подстрочник идёт поверх него
  def reading_tr_code
    content_lang
  end

  # Книги нет в этом переводе совсем (а не просто пустая глава)
  def book_missing?
    return false if verses.any?

    @book_missing = ::Verse.where(tr_code: reading_tr_code, book: book_code).none? if @book_missing.nil?
    @book_missing
  end

  # Книга есть в других переводах на том же языке: их коды, основной перевод языка — первым.
  # Пустой массив, если книги нет ни в одном переводе этого языка.
  def other_translations_for_book
    return [] unless book_missing?

    lang = ::BIB_LANG_BY_TRANSLATION[reading_tr_code]
    return [] if lang.blank?

    candidates = ::BIB_TRANSLATIONS_BY_LANG[lang] - [reading_tr_code]
    return [] if candidates.empty?

    present = ::Verse.where(tr_code: candidates, book: book_code).distinct.pluck(:tr_code)
    candidates & present
  end

  def is_psalm?
    book_code == 'ps'
  end

  # Не индексировать, где текст UI не совпадает с текстом контента, и переводы csl-pnm, en-nrsv
  def no_index?
    content_locale != ui_locale || ::BIB_LANGS_NOT_INDEXED.include?(content_lang)
  end

  # ключ для кэширования
  def cache_key
    "#{content_lang}--#{book_code}--#{chapter}"
  end

  # Аудио главы (по умолчанию текущей) или nil, если такой главы или файла нет
  def audio_file(chapter_number = chapter)
    return unless chapter_number.between?(1, ::BOOKS[book_code][:chapters])

    file = "/s/audio/bib/#{content_lang}/#{book_code}/#{book_code}#{chapter_number}.mp3"
    file if ::File.exist?("#{Rails.root}/public#{file}")
  end

  # Название для плеера: "Бытие, глава 1"
  def audio_title(chapter_number = chapter)
    "#{::I18n.t("books.mid.#{book_code}")}, #{is_psalm? ? ::I18n.t('psalm') : ::I18n.t('chapter')} #{chapter_number}"
  end

  def verses
    @verses ||= ::Verse.where(tr_code: reading_tr_code, book: book_code, chapter: chapter).order(line: :asc).to_a
  end

  # Для подстрочника: сначала строчка из нормального перевода, потом греческие слова с подстрочным переводом
  def verses_gr
    return unless is_interliner?
    @verses_gr ||= ::Verse.where(tr_code: INTERLINEAR_DATA_TR_CODE, book: book_code, chapter: chapter).order(line: :asc).to_a
  end

  # Греческие стихи по номеру стиха. Нумерация в переводах может расходиться,
  # поэтому сопоставляем не по порядку в массиве, а по номеру строки.
  def verses_gr_by_line
    return unless is_interliner?
    @verses_gr_by_line ||= verses_gr.index_by(&:line)
  end

  # Статьи-комментарии к стихам, по номерам стихов
  def comments
    @comments ||= ::Page.comments_for_verses(verses).map { [_1.path_low.split(':').last.to_i, _1] }.to_h
  end

  # Карта цитирования: сколько раз стихи упоминаются в трудах святых отцов.
  # Показываем труды на том же языке, что и выбранный перевод Библии
  def cite_counts
    @cite_counts ||= ::BibleReference.verse_counts(book_code, chapter, content_locale)
  end

  def cite_max
    cite_counts.values.max.to_i
  end

  def cite_min
    cite_counts.values.min.to_i
  end

  def title
    t = book_name(:mid) +
        ", #{ is_psalm? ? ::I18n.t('psalm') : ::I18n.t('chapter') }" +
        " #{chapter} / " +
        ::I18n.t('bible')
    # чтобы поисковики не жаловались на одинаковые заголовки в разных русских языках
    t += " / ЦСЯ" if %w[csl-ru csl-pnm].include?(content_lang)
    t
  end

  def meta_description
    desc = book_name(:full)
    desc += ': ' + verses.first(4).pluck(:text).join(' ')[0..200] if verses.any?
    desc
  end

  def breadcrumbs
    @breadcrumbs ||= begin
      testament = ::BOOKS[book_code][:zavet] == 1 ? 'VZ' : 'NZ'
      [
        ::I18n.t('breadcrumbs.bible'),
        ::I18n.t("breadcrumbs.#{testament}"),
        ::I18n.t("breadcrumbs.bib_langs.#{testament.downcase}.#{content_lang}"),
      ]
    end
  end

  def meta_book_tags
    [*breadcrumbs, book_name(:mid)]
  end

  private

  def content_locale
    ::BIB_LANG_TO_LOCALE[content_lang]
  end
end
