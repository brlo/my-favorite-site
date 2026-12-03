require 'test_helper'

class ReadingsControllerTest < ActionDispatch::IntegrationTest
  CHROME_UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36'
  GPTBOT_UA = 'Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; GPTBot/1.4; +https://openai.com/gptbot)'

  setup { clean_reading }
  teardown { clean_reading }

  test 'heartbeat с валидным токеном отмечает чтение' do
    post '/reading', params: {page_id: 42, t: PageVisits.visit_token(42)},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}

    assert_response :ok
    assert_equal [[42, 1]], PageVisits.reading_now.pages
  end

  test 'heartbeat с чужим токеном отклоняется' do
    post '/reading', params: {page_id: 42, t: 'forged'},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}

    assert_response :unprocessable_entity
    assert_empty PageVisits.reading_now.pages
  end

  test 'бот не попадает в «Читают сейчас»' do
    post '/reading', params: {page_id: 42, t: PageVisits.visit_token(42)},
                     headers: {'HTTP_USER_AGENT' => GPTBOT_UA}

    assert_response :ok
    assert_empty PageVisits.reading_now.pages
  end

  test 'сигнал leave снимает отметку чтения' do
    post '/reading', params: {page_id: 42, t: PageVisits.visit_token(42)},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}
    assert_equal [[42, 1]], PageVisits.reading_now.pages

    post '/reading', params: {page_id: 42, t: PageVisits.visit_token(42), leave: '1'},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}
    assert_response :ok
    assert_empty PageVisits.reading_now.pages
  end

  test 'heartbeat главы Библии отмечает книгу без главы со второго сигнала' do
    post '/reading', params: {book: 'gen', t: PageVisits.bible_visit_token('gen')},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}
    assert_response :ok
    assert_empty PageVisits.reading_now.bibles, 'один сигнал только открывает сессию'

    post '/reading', params: {book: 'gen', t: PageVisits.bible_visit_token('gen')},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}

    assert_response :ok
    reading = PageVisits.reading_now
    assert_equal [['ru', 'gen', 1]], reading.bibles
    assert_empty reading.pages
  end

  test 'heartbeat главы Библии сохраняет язык перевода' do
    2.times do
      post '/reading', params: {book: 'gen', lang: 'eng-nkjv', t: PageVisits.bible_visit_token('gen')},
                       headers: {'HTTP_USER_AGENT' => CHROME_UA}
    end

    assert_response :ok
    assert_equal [['eng-nkjv', 'gen', 1]], PageVisits.reading_now.bibles
  end

  test 'heartbeat главы Библии считает читателя перевода, а бот — нет' do
    2.times do
      post '/reading', params: {book: 'gen', lang: 'eng-nkjv', t: PageVisits.bible_visit_token('gen')},
                       headers: {'HTTP_USER_AGENT' => CHROME_UA}
    end
    assert_equal '1', PageVisits.bible_translation_count('eng-nkjv')

    post '/reading', params: {book: 'gen', lang: 'ru', t: PageVisits.bible_visit_token('gen')},
                     headers: {'HTTP_USER_AGENT' => GPTBOT_UA}
    assert_equal '0', PageVisits.bible_translation_count('ru')
  end

  test 'heartbeat Библии с чужим токеном отклоняется' do
    post '/reading', params: {book: 'gen', t: PageVisits.visit_token(0)},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}

    assert_response :unprocessable_entity
    assert_empty PageVisits.reading_now.bibles
  end

  test 'leave снимает отметку чтения книги' do
    2.times do
      post '/reading', params: {book: 'gen', t: PageVisits.bible_visit_token('gen')},
                       headers: {'HTTP_USER_AGENT' => CHROME_UA}
    end
    assert_equal [['ru', 'gen', 1]], PageVisits.reading_now.bibles

    post '/reading', params: {book: 'gen', t: PageVisits.bible_visit_token('gen'), leave: '1'},
                     headers: {'HTTP_USER_AGENT' => CHROME_UA}
    assert_response :ok
    assert_empty PageVisits.reading_now.bibles
  end

  private

  def clean_reading
    keys = ::RedisConnectionPool.pool.with do |redis|
      redis.keys('vis:b:*') + redis.keys('bvis:*') + redis.keys('bs:*') + redis.keys('brs:*') +
        redis.keys('uaf*') + redis.keys('fb-vis*') + redis.keys('fbtop*') +
        redis.keys("#{::PageVisits::BIBLE_VISITS_DAY_PREFIX}#{Date.today}")
    end
    keys << ::PageVisits::READING_KEY
    ::RedisConnectionPool.del(keys)
  end
end
