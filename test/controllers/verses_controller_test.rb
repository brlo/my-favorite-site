require "test_helper"

class VersesControllerTest < ActionDispatch::IntegrationTest
  # --- страница главы ---

  test "chapter page shows verses, title and breadcrumbs" do
    create_verse(line: 1, text: 'В начале сотворил Бог небо и землю.')
    create_verse(line: 2, text: 'Земля же была безвидна и пуста.')

    get '/ru/ru/gen/1/'
    assert_response :success
    assert_includes response.body, 'В начале сотворил Бог'
    assert_includes response.body, 'Земля же была безвидна'
    assert_includes response.body, "<title>#{I18n.t('books.mid.gen', locale: :ru)}"
    assert_includes response.body, %(name="description")
  end

  test "chapter page marks the book for the reading heartbeat" do
    get '/ru/ru/gen/1/'
    assert_response :success
    assert_select 'body[data-reading-book="gen"]'
    assert_includes response.body, %(data-reading-token="#{::PageVisits.bible_visit_token('gen')}")
  end

  test "chapter page points crawlers to the terms of use" do
    get '/ru/ru/gen/1/'
    assert_response :success
    # Rails добавляет в тот же заголовок preload ассетов — проверяем свою часть
    assert_includes response.headers['Link'], '<https://bibleox.com/ru/terms/>; rel="license"'
  end

  test "chapter page of an empty chapter still renders" do
    get '/ru/ru/ish/2/'
    assert_response :success
  end

  test "missing book offers another translation of the same language" do
    create_verse(tr_code: 'jp-ni', lang: 'ja', book: 'os', book_id: 350, zavet: true, text: '預言')
    get '/ja/jp-box/os/3/'

    assert_response :success
    assert_includes response.body, I18n.t('errors.other_translations_for_book', locale: :ja)
    assert_select '.other-translations a[href="/ja/jp-ni/os/3/"]'
  end

  test "missing book without another translation of the language shows only the error" do
    get '/ja/jp-box/3mak/1/'

    assert_response :success
    assert_includes response.body, I18n.t('errors.no_translation_for_this_book', locale: :ja)
    assert_select '.other-translations', count: 0
  end

  test "furigana toggle is shown only for text with furigana" do
    create_verse(tr_code: 'jp-joc', lang: 'ja', book: 'mf', book_id: 470, chapter: 1, line: 1, zavet: false,
                 text: 'ダワィドの子[こ]、イイスス ハリストスの族[ぞく]譜[ふ]。')
    get '/ja/jp-joc/mf/1/'
    assert_response :success
    assert_select '#btn-furigana:not(.off)'
    assert_select '#chapter-text:not(.no-furigana)'

    create_verse(tr_code: 'eng-nkjv', lang: 'en', book: 'gen', book_id: 10, chapter: 1, line: 1, zavet: true,
                 text: 'In the beginning God created the heaven and the earth.')
    get '/ru/eng-nkjv/gen/1/'
    assert_response :success
    assert_select '#btn-furigana', count: 0
  end

  test "furigana can be disabled by cookie" do
    create_verse(tr_code: 'jp-joc', lang: 'ja', book: 'mf', book_id: 470, chapter: 1, line: 1, zavet: false,
                 text: 'ダワィドの子[こ]。')
    cookies[:furigana] = '0'
    get '/ja/jp-joc/mf/1/'
    assert_response :success
    assert_select '#btn-furigana.off'
    assert_select '#chapter-text.no-furigana'
  end

  test "chapter in a language other than the UI is not indexed" do
    create_verse(tr_code: 'eng-nkjv', lang: 'en')
    get '/ru/eng-nkjv/gen/1/'
    assert_response :success
    assert_match(/noindex/, response.body)
  end

  test "interlinear languages are not in the bible language list" do
    get '/ru/ru/gen/1/'
    assert_response :success
    %w[gr-ru gr-en gr-jp].each do |code|
      assert_select "#lang-select option[value='#{code}']", count: 0
    end
  end

  test "interlinear button is shown for a translation that has an interlinear" do
    create_interlinear_chapter
    get '/ru/ru/in/1/'
    assert_response :success
    assert_select '#btn-interlinear.off'
  end

  test "interlinear button is shown for every japanese translation" do
    %w[jp-ni jp-joc jp-box].each do |tr_code|
      create_verse(tr_code: tr_code, lang: 'ja', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                   text: '初めに言があった。')
      get "/ja/#{tr_code}/in/1/"
      assert_response :success
      assert_select '#btn-interlinear.off', { minimum: 1 }, "expected the button for #{tr_code}"
    end
  end

  test "interlinear button is shown for english translations too" do
    create_verse(tr_code: 'en-nrsv', lang: 'en', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'In the beginning was the Word.')
    get '/en/en-nrsv/in/1/'
    assert_response :success
    assert_select '#btn-interlinear.off'
  end

  test "interlinear button is shown for church slavonic translations" do
    %w[csl-ru csl-pnm].each do |tr_code|
      create_verse(tr_code: tr_code, lang: 'ru', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                   text: 'В начале бе Слово.')
      get "/ru/#{tr_code}/in/1/"
      assert_response :success
      assert_select '#btn-interlinear.off', { minimum: 1 }, "expected the button for #{tr_code}"
    end
  end

  test "interlinear button is hidden for a translation without an interlinear" do
    create_verse(tr_code: 'gr-lxx-byz', lang: 'gr', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'Ἐν ἀρχῇ ἦν ὁ λόγος')
    get '/ru/gr-lxx-byz/in/1/'
    assert_response :success
    assert_select '#btn-interlinear', count: 0
  end

  test "church slavonic interlinear shows russian word translations" do
    %w[csl-ru csl-pnm].each do |tr_code|
      create_verse(tr_code: tr_code, lang: 'ru', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                   text: 'В начале бе Слово.')
    end
    create_verse(tr_code: 'gr-ru', lang: 'gr', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'Ἐν ἀρχῇ ἦν ὁ λόγος',
                 data: { 'w' => ['Ἐν'], 'wi' => [{ 'raw' => 'Ἐν', 'trl' => { 'ru' => 'russkij-gloss', 'en' => 'english-gloss' } }], 'ok_ru' => 1 })

    get '/ru/csl-ru/in/1/?interlinear=1'
    assert_response :success
    assert_select '#btn-interlinear:not(.off)'
    assert_includes response.body, 'Ἐν'
    assert_includes response.body, '>russkij-gloss<'
    assert_not_includes response.body, 'english-gloss'
  end

  test "interlinear words follow the verse number" do
    %w[1 3].each do |line|
      create_verse(tr_code: 'ru', lang: 'ru', book: 'in', book_id: 500, chapter: 1, line: line.to_i, zavet: false,
                   text: "Стих #{line}")
    end
    create_verse(tr_code: 'gr-ru', lang: 'gr', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'πρῶτος', data: { 'w' => ['πρῶτος'], 'wi' => [{ 'raw' => 'πρῶτος', 'trl' => { 'ru' => 'первый' } }], 'ok_ru' => 1 })
    create_verse(tr_code: 'gr-ru', lang: 'gr', book: 'in', book_id: 500, chapter: 1, line: 2, zavet: false,
                 text: 'δεύτερος', data: { 'w' => ['δεύτερος'], 'wi' => [{ 'raw' => 'δεύτερος', 'trl' => { 'ru' => 'второй' } }], 'ok_ru' => 1 })

    get '/ru/ru/in/1/?interlinear=1'
    assert_response :success
    assert_includes response.body, 'πρῶτος'
    assert_not_includes response.body, 'δεύτερος'
  end

  test "interlinear button has only the greek letter and a hover title" do
    create_interlinear_chapter
    get '/ru/ru/in/1/'
    assert_response :success
    assert_select '#btn-interlinear[title="Подстрочник"]', text: 'α'
  end

  test "interlinear page marks the rendered mode for the cache guard" do
    create_interlinear_chapter
    get '/ru/ru/in/1/'
    assert_response :success
    assert_select 'body[data-interlinear="0"]'
    assert_select 'meta[name="turbo-cache-control"][content="no-cache"]'

    get '/ru/ru/in/1/?interlinear=1'
    assert_response :success
    assert_select 'body[data-interlinear="1"]'
  end

  test "interlinear mode renders the greek text rows" do
    create_interlinear_chapter

    get '/ru/ru/in/1/?interlinear=1'
    assert_response :success
    assert_select '#btn-interlinear:not(.off)'
    assert_select '.verse-interline', minimum: 1
  end

  test "interlinear mode is kept in a cookie when moving to another chapter" do
    create_interlinear_chapter

    get '/ru/ru/in/1/?interlinear=1'
    assert_response :success
    get '/ru/ru/in/1/'
    assert_response :success
    assert_select '.verse-interline', minimum: 1
  end

  test "interlinear mode can be turned off" do
    create_interlinear_chapter

    get '/ru/ru/in/1/?interlinear=1'
    get '/ru/ru/in/1/?interlinear=0'
    assert_response :success
    assert_select '#btn-interlinear.off'
    assert_select '.verse-interline', count: 0
  end

  test "old interlinear language URL redirects without enabling the mode" do
    create_interlinear_chapter
    get '/ru/gr-ru/in/1/'
    assert_redirected_to '/ru/ru/in/1/'

    follow_redirect!
    assert_response :success
    assert_select '#btn-interlinear.off'
    assert_select '.verse-interline', count: 0
  end

  test "old interlinear main URL and other query params redirect without the mode" do
    get '/ru/gr-ru/'
    assert_redirected_to '/ru/ru/'

    get '/ru/gr-ru/in/1/?calque=orthodox'
    assert_redirected_to '/ru/ru/in/1/?calque=orthodox'
  end

  test "psalm chapter uses psalm wording" do
    get '/ru/ru/ps/1/'
    assert_response :success
    assert_includes response.body, I18n.t('psalm', locale: :ru)
  end

  test "citation map marks verses cited by the church fathers" do
    verse = create_verse(line: 3, text: 'И сказал Бог: да будет свет.')
    page = create_page(is_past: true, is_published: true, body: '<p>x</p>')
    BibleReference.create!(page_id: page.id, author_page_id: page.id, lang: 'ru', book_code: 'gen', chapter: 1,
                           verse_start: 3, verse_end: 3, position_in_page: 0, snippet: 'Бог сказал', digest: 'abc')
    Rails.cache.clear
    get '/ru/ru/gen/1/'
    assert_response :success
    assert_includes response.body, 'cite'
    assert verse.persisted?
  end

  # --- главная ---

  test "html lang is the interface language and bible text keeps its own language" do
    get '/en/ru/in/3/'
    assert_response :success
    assert_select 'html[lang="en"]'
    assert_select '#bib-text-area[lang="ru"]'

    create_verse(tr_code: 'cn-cuv', lang: 'zh-Hans', text: '神爱世人。')
    get '/en/cn-cuv/in/3/'
    assert_response :success
    assert_select 'html[lang="en"]'
    assert_select '#bib-text-area[lang="zh-Hans"]'
  end

  test "chapter has self-referencing hreflang and one alternate per language" do
    get '/en/ru/in/3/'
    assert_response :success
    assert_select 'link[rel="alternate"][hreflang="ru"]', count: 1
    assert_select 'link[rel="alternate"][hreflang="ru"][href="https://bibleox.com/ru/ru/in/3/"]'

    get '/zh-Hans/cn-cuv/in/3/'
    assert_response :success
    assert_select 'link[rel="alternate"][hreflang="zh-Hans"]', count: 1
    assert_select 'link[rel="alternate"][hreflang="zh-Hans"][href="https://bibleox.com/zh-Hans/cn-cuv/in/3/"]'
    assert_select 'link[rel="alternate"][hreflang="zh-Hant"][href="https://bibleox.com/zh-Hant/cn-cuvt/in/3/"]', count: 1
  end

  test "main page renders" do
    create_verse(book: '1in', book_id: 62, line: 1, text: 'Бог есть любовь.')
    get '/ru/'
    assert_response :success
    assert_includes response.body, 'Бог есть любовь.'
  end

  test "main page uses quotes of the Bible language" do
    create_verse(tr_code: 'jp-joc', lang: 'ja', book: '1in', book_id: 690, line: 1, zavet: false,
                 text: '初[はじ]めに言[ことば]があった。')
    get '/ja/jp-joc/'
    assert_response :success
    assert_match(/「<span class="furigana-text">初\[はじ\]め/, response.body)
    assert_match(%r{</span>」（<a href="/ja/jp-joc/1in/1#L1-1">}, response.body)

    create_verse(book: '1in', book_id: 690, line: 1, text: 'Бог есть любовь.')
    get '/ru/'
    assert_response :success
    assert_match(/«<span class="furigana-text">Бог есть любовь\.<\/span>»/, response.body)
    assert_match(%r{» \(<a href="/ru/ru/1in/1#L1-1">}, response.body)
  end

  test "main page marks furigana text and shows the toggle" do
    create_verse(tr_code: 'jp-joc', lang: 'ja', book: '1in', book_id: 690, line: 1, zavet: false,
                 text: '初[はじ]めに言[ことば]があった。')
    get '/ja/jp-joc/'
    assert_response :success
    assert_select '.pre-bible-text .furigana-text', text: /初\[はじ\]め/
    assert_select '#btn-furigana'
  end

  test "jp-box main page uses orthodox book names with the calque cookie" do
    create_verse(tr_code: 'jp-box', lang: 'ja', book: '1in', book_id: 690, line: 1, zavet: false,
                 text: '神は愛なり。')
    cookies[:calque] = 'orthodox'
    get '/ja/jp-box/'
    assert_response :success
    assert_select 'body[data-calque="orthodox"]'
    assert_includes response.body, JP_BOX_ORTHODOX_BOOKS['1in']
    assert_includes response.body, JP_BOX_ORTHODOX_SHORT['1in']
  end

  test "jp-box main page keeps common book names without the calque cookie" do
    create_verse(tr_code: 'jp-box', lang: 'ja', book: '1in', book_id: 690, line: 1, zavet: false,
                 text: '神は愛なり。')
    get '/ja/jp-box/'
    assert_response :success
    assert_select 'body[data-calque="common"]'
    assert_not_includes response.body, JP_BOX_ORTHODOX_BOOKS['1in']
  end

  # --- редиректы ---

  test "old url without content language redirects to the current one" do
    get '/ru/gen/1'
    assert_redirected_to '/ru/ru/gen/1/'
    assert_response :found
  end

  test "url without any locale redirects permanently" do
    get '/gen/1'
    assert_response :moved_permanently
    assert_match %r{/ru/ru/gen/1/\z}, response.location
  end

  test "q redirect keeps the page path and query string" do
    get '/ru/q/Some%20Page?x=1'
    assert_response :found
    assert_match %r{/ru/ru/w/Some\+Page\?x=1\z}, response.location
    get '/ru/q'
    assert_match %r{/ru/ru/w/q/\z}, response.location
  end

  test "goto by human address redirects to the verse" do
    get "/ru/f/#{ERB::Util.url_encode('Дан. 1:2')}"
    assert_redirected_to '/ru/ru/dan/1/#L2'
  end

  test "goto by human address understands japanese and chinese book names" do
    get "/ja/f/#{ERB::Util.url_encode('ヨハネ 3:16')}"
    assert_redirected_to '/ja/jp-ni/in/3/#L16'

    get "/zh-Hans/f/#{ERB::Util.url_encode('约翰 3:16')}"
    assert_redirected_to '/zh-Hans/cn-cuv/in/3/#L16'
  end

  test "goto by unknown human address redirects to the root" do
    get "/ru/f/#{ERB::Util.url_encode('Нет. 1:2')}"
    assert_redirected_to '/'
  end

  # --- поиск ---

  test "search by address redirects to the verse" do
    get '/ru/search', params: { t: 'Быт 1 1' }
    assert_redirected_to '/ru/ru/gen/1/#L1'
  end

  test "search by address understands long dashes" do
    get '/ru/search', params: { t: 'Быт. 1:1–3' }
    assert_redirected_to '/ru/ru/gen/1/#L1-3'
  end

  test "full text search finds a verse" do
    create_verse(line: 5, text: 'И увидел Бог свет, что он хорош.')
    get '/ru/search', params: { t: 'свет хорош', l: 'ru' }
    assert_response :success
    assert_includes response.body, 'увидел Бог свет'
  end

  test "empty search renders the form" do
    get '/ru/search'
    assert_response :success
  end

  test "search with no matches renders" do
    get '/ru/search', params: { t: 'слово которого нет нигде', l: 'ru' }
    assert_response :success
  end

  # --- кто цитирует стих ---

  test "citations fragment lists authors with snippets" do
    author = create_page(title: 'Иоанн Златоуст', is_past: true, is_published: true)
    work = create_page(title: 'Беседа 1', is_past: true, is_published: true, parent_id: author.id)
    BibleReference.create!(page_id: work.id, author_page_id: author.id, lang: 'ru', book_code: 'gen', chapter: 1,
                           verse_start: 1, verse_end: 2, position_in_page: 0, snippet: 'Сказано: в начале сотворил Бог', digest: 'd1')
    get '/ru/ru/citations/gen/1/2'
    assert_response :success
    assert_includes response.body, 'Иоанн Златоуст'
    assert_includes response.body, 'Беседа 1'
    assert_includes response.body, 'в начале сотворил Бог'
  end

  test "citations fragment for a verse nobody cites is empty but successful" do
    get '/ru/ru/citations/gen/1/9'
    assert_response :success
  end

  # --- правка стихов (админ) ---

  test "verse update requires an admin" do
    verse = create_verse
    patch "/ru/ru/verses/#{verse.id}", params: { verse: { text: 'x' } }
    assert_response :see_other
    assert_equal 'В начале сотворил Бог небо и землю.', verse.reload.text
  end

  test "admin can update verse text" do
    verse = create_verse
    sign_in(create_user(is_admin: true))
    patch "/ru/ru/verses/#{verse.id}", params: { verse: { text: 'Новый текст' } }
    assert_response :success
    assert_equal 'Новый текст', JSON.parse(response.body)['text']
    assert_equal 'Новый текст', verse.reload.text
  end

  test "admin cannot save an empty verse text" do
    verse = create_verse
    sign_in(create_user(is_admin: true))
    patch "/ru/ru/verses/#{verse.id}", params: { verse: { text: '' } }
    assert_response :unprocessable_entity
  end

  test "interlinear word is saved into the verse data and the verse is marked checked" do
    verse = create_verse(tr_code: 'gr-ru', lang: 'gr', data: { 'w' => %w[Ἐν ἀρχῇ] })
    sign_in(create_user(is_admin: true))

    patch "/ru/ru/verses/#{verse.id}/update_interlinear_word", params: { word_index: 1, word: ' в начале ' }
    assert_response :success

    data = verse.reload.data
    assert_equal 'в начале', data['wi'][1]['trl']['ru']
    assert_equal 'Ἐν', data['wi'][0]['raw']
    assert_equal 1, data['ok_ru']
  end

  test "interlinear word with a wrong index is rejected when the verse already has an interlinear" do
    verse = create_verse(tr_code: 'gr-ru', lang: 'gr', data: { 'w' => ['a'], 'wi' => [{ 'raw' => 'a', 'trl' => {} }] })
    sign_in(create_user(is_admin: true))
    patch "/ru/ru/verses/#{verse.id}/update_interlinear_word", params: { word_index: 5, word: 'x' }
    assert_response :unprocessable_entity
  end

  private

  # Глава с основным русским переводом и греческим текстом для режима подстрочника
  def create_interlinear_chapter
    create_verse(tr_code: 'ru', lang: 'ru', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'В начале было Слово.')
    create_verse(tr_code: 'gr-ru', lang: 'gr', book: 'in', book_id: 500, chapter: 1, line: 1, zavet: false,
                 text: 'Ἐν ἀρχῇ ἦν ὁ λόγος', data: { 'w' => %w[Ἐν ἀρχῇ] })
  end
end
