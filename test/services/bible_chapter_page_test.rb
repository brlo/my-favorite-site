require "test_helper"

class BibleChapterPageTest < ActiveSupport::TestCase
  def chapter_page(content_lang: 'ru', book_code: 'gen', chapter: 1, ui_locale: 'ru', interlinear: false)
    BibleChapterPage.new(content_lang: content_lang, book_code: book_code, chapter: chapter, ui_locale: ui_locale,
                         interlinear: interlinear)
  end

  test "interlinear is available for every translation in a language that has one" do
    %w[ru csl-ru csl-pnm eng-nkjv en-nrsv jp-ni jp-joc jp-box].each do |lang|
      assert chapter_page(content_lang: lang).interlinear_available?, "expected interlinear for #{lang}"
    end
    %w[heb-osm gr-lxx-byz].each do |lang|
      assert_not chapter_page(content_lang: lang).interlinear_available?, "expected no interlinear for #{lang}"
    end
  end

  test "interlinear mode shows the same translation with the greek text" do
    page = chapter_page(content_lang: 'jp-box', interlinear: true)
    assert page.is_interliner?
    assert_equal 'jp-box', page.reading_tr_code
    assert_not chapter_page(content_lang: 'jp-box').is_interliner?
    assert chapter_page(content_lang: 'csl-ru', interlinear: true).is_interliner?
    assert_not chapter_page(content_lang: 'gr-lxx-byz', interlinear: true).is_interliner?
  end

  test "verses are ordered by line and limited to the chapter" do
    create_verse(line: 2, text: 'второй')
    create_verse(line: 1, text: 'первый')
    create_verse(chapter: 2, line: 1, text: 'другая глава')
    assert_equal %w[первый второй], chapter_page.verses.map(&:text)
  end

  test "audio_file knows only existing chapters and files" do
    dir = Rails.root.join('public/s/audio/bib/ru/gen')
    existed = dir.exist?
    FileUtils.mkdir_p(dir)
    File.write(dir.join('gen7.mp3'), 'x')
    page = chapter_page(chapter: 7)
    assert_equal '/s/audio/bib/ru/gen/gen7.mp3', page.audio_file
    assert_equal '/s/audio/bib/ru/gen/gen7.mp3', chapter_page.audio_file(7)
    assert_nil page.audio_file(0)
    assert_nil page.audio_file(51) # в Бытии 50 глав
  ensure
    File.delete(dir.join('gen7.mp3')) if File.exist?(dir.join('gen7.mp3'))
    FileUtils.rm_rf(dir) unless existed
  end

  test "audio_title names the book and the chapter or the psalm" do
    assert_equal "#{I18n.t('books.mid.gen')}, #{I18n.t('chapter')} 3", chapter_page(chapter: 1).audio_title(3)
    assert_equal "#{I18n.t('books.mid.ps')}, #{I18n.t('psalm')} 22", chapter_page(book_code: 'ps', chapter: 22).audio_title
  end

  test "greek verses are loaded only for interlinear" do
    create_verse(tr_code: 'gr-ru', lang: 'gr', text: 'Ἐν ἀρχῇ')
    assert_nil chapter_page.verses_gr
    assert_equal ['Ἐν ἀρχῇ'], chapter_page(interlinear: true).verses_gr.map(&:text)
  end

  test "church slavonic interlinear keeps its translation and reads the greek rows" do
    create_verse(tr_code: 'csl-pnm', lang: 'ru', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'В начале бе Слово.')
    create_verse(tr_code: 'gr-ru', lang: 'gr', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'Ἐν ἀρχῇ ἦν ὁ λόγος')
    page = chapter_page(content_lang: 'csl-pnm', book_code: 'in', chapter: 1, interlinear: true)

    assert page.is_interliner?
    assert_equal 'csl-pnm', page.reading_tr_code
    assert_equal ['Ἐν ἀρχῇ ἦν ὁ λόγος'], page.verses_gr.map(&:text)
  end

  test "greek verses are indexed by verse number, not by position" do
    create_verse(tr_code: 'gr-ru', lang: 'gr', line: 2, text: 'δεύτερος')
    create_verse(tr_code: 'gr-ru', lang: 'gr', line: 1, text: 'πρῶτος')
    page = chapter_page(interlinear: true)

    assert_equal %w[πρῶτος δεύτερος], page.verses_gr_by_line.keys.map { |line| page.verses_gr_by_line[line].text }
    assert_equal 'δεύτερος', page.verses_gr_by_line[2].text
  end

  test "no_index when the UI language differs from the content language" do
    assert_not chapter_page(content_lang: 'ru', ui_locale: 'ru').no_index?
    assert chapter_page(content_lang: 'ru', ui_locale: 'en').no_index?
  end

  test "no_index for translations that are not indexed" do
    assert chapter_page(content_lang: 'csl-pnm', ui_locale: 'ru').no_index?
  end

  test "title mentions book, chapter and psalm wording" do
    assert_includes chapter_page.title, I18n.t('chapter')
    assert_includes chapter_page(book_code: 'ps').title, I18n.t('psalm')
    assert_includes chapter_page(content_lang: 'csl-ru').title, 'ЦСЯ'
  end

  test "meta description starts with the book and quotes the first verses" do
    create_verse(line: 1, text: 'Первый стих.')
    assert_equal "#{I18n.t('books.full.gen')}: Первый стих.", chapter_page.meta_description
  end

  test "breadcrumbs depend on the testament" do
    assert_includes chapter_page(book_code: 'gen').breadcrumbs, I18n.t('breadcrumbs.VZ')
    assert_includes chapter_page(book_code: 'in').breadcrumbs, I18n.t('breadcrumbs.NZ')
  end

  test "cite counts are zero for an uncited chapter" do
    Rails.cache.clear
    page = chapter_page
    assert_equal 0, page.cite_max
    assert_equal 0, page.cite_min
  end

  test "comments are indexed by verse number" do
    create_verse(line: 6)
    comment = create_page(title: 'Быт. 1:6', path: '', page_type: 3)
    assert_equal 'ru-gen:1:6', comment.path
    assert_equal({ 6 => comment }, chapter_page.comments)
  end

  test "cache_key identifies language, book and chapter" do
    assert_equal 'ru--gen--3', chapter_page(chapter: '3').cache_key
  end

  # --- книга отсутствует в переводе ---

  def verse_for(tr_code:, lang:, book:, book_id:)
    create_verse(tr_code: tr_code, lang: lang, book: book, book_id: book_id, zavet: true, text: 'стих')
  end

  test "offers other translations of the same language that have the missing book" do
    verse_for(tr_code: 'jp-joc', lang: 'ja', book: 'os', book_id: 350)
    verse_for(tr_code: 'jp-ni', lang: 'ja', book: 'os', book_id: 350)
    page = chapter_page(content_lang: 'jp-box', book_code: 'os', chapter: 1, ui_locale: 'ja')

    assert page.book_missing?
    # основной перевод языка — первым
    assert_equal %w[jp-ni jp-joc], page.other_translations_for_book
  end

  test "does not offer a translation where the book is missing too" do
    verse_for(tr_code: 'jp-ni', lang: 'ja', book: 'os', book_id: 350)
    page = chapter_page(content_lang: 'jp-box', book_code: '3mak', chapter: 1, ui_locale: 'ja')

    assert page.book_missing?
    assert_equal [], page.other_translations_for_book
  end

  test "does not offer translations of another language" do
    verse_for(tr_code: 'ru', lang: 'ru', book: 'os', book_id: 350)
    page = chapter_page(content_lang: 'jp-box', book_code: 'os', chapter: 1, ui_locale: 'ja')

    assert page.book_missing?
    assert_equal [], page.other_translations_for_book
  end

  test "does not offer another translation when the book exists but the chapter is empty" do
    verse_for(tr_code: 'jp-box', lang: 'ja', book: 'os', book_id: 350)
    verse_for(tr_code: 'jp-ni', lang: 'ja', book: 'os', book_id: 350)
    page = chapter_page(content_lang: 'jp-box', book_code: 'os', chapter: 12, ui_locale: 'ja')

    assert page.verses.empty?
    assert_not page.book_missing?
    assert_equal [], page.other_translations_for_book
  end

  test "interlinear looks for the missing book in translations of the same language" do
    verse_for(tr_code: 'en-nrsv', lang: 'en', book: 'tov', book_id: 170)
    page = chapter_page(content_lang: 'eng-nkjv', book_code: 'tov', chapter: 1, ui_locale: 'en', interlinear: true)

    assert page.is_interliner?
    assert page.book_missing?
    assert_equal %w[en-nrsv], page.other_translations_for_book
  end

  test "orthodox book names are used for jp-box with the Church toggle on" do
    I18n.with_locale(:ja) do
      orthodox = BibleChapterPage.new(content_lang: 'jp-box', book_code: '1ts', chapter: 1,
                                      ui_locale: 'ja', orthodox: true)
      assert_includes orthodox.title, JP_BOX_ORTHODOX_BOOKS['1ts']
      assert_equal JP_BOX_ORTHODOX_SHORT['1ts'], orthodox.book_name(:short)
      assert_includes orthodox.meta_description, JP_BOX_ORTHODOX_BOOKS['1ts']

      common = BibleChapterPage.new(content_lang: 'jp-box', book_code: '1ts', chapter: 1,
                                    ui_locale: 'ja', orthodox: false)
      assert_includes common.title, I18n.t('books.mid.1ts')

      other_lang = BibleChapterPage.new(content_lang: 'jp-ni', book_code: '1ts', chapter: 1,
                                        ui_locale: 'ja', orthodox: true)
      assert_includes other_lang.title, I18n.t('books.mid.1ts')
    end
  end
end
