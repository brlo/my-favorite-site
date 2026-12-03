module Admin
  class DashboardController < BaseController
    # Сколько последних реакций показывать в сводке
    REACTIONS_LIMIT = 10

    # Дневная статистика посещений за дату: боты, языки, топ IP и топ статей
    DayStats = Struct.new(:date, :bots, :langs, :top_ips, :top_pages, keyword_init: true)

    def show
      @week_dates = ::PageVisits.week_dates
      @week_visits = ::PageVisits.week_visits_counts

      # «Сегодня» — незакрытые сутки (цифры растут), «вчера» — закрытые.
      # Пишутся обе сводки в одни и те же дневные ключи Redis: различается только дата.
      today = Date.today
      yesterday = Date.yesterday
      @today_stats = day_stats(today)
      @yesterday_stats = day_stats(yesterday)
      # Страны посетителей за сегодня: по уникальным IP из дневного топа
      @today_countries = ::PageVisits.day_countries(today)

      if can?('pages_read')
        @pages = ::Page.order(updated_at: :desc).limit(7).to_a
        @page_visits = ::PageVisits.visits(@pages.map(&:id)) if @pages.any?

        @today_stats.top_pages = top_pages(today)
        @yesterday_stats.top_pages = top_pages(yesterday)

        prepare_bible_visits
        prepare_reading_now
        prepare_reactions
      end

      if current_user.is_admin?
        @users_total = ::User.count
        @users_pending = ::User.where.not(activation_state: 'active').where.not(email: [nil, '']).count
        @users_new = ::User.order(created_at: :desc).limit(5)
      end
    end

    private

    # Дневной срез без топа статей: его считаем отдельно и только при праве pages_read
    def day_stats(date)
      DayStats.new(
        date: date,
        bots: ::PageVisits.day_bots(date),
        langs: ::PageVisits.day_langs(date),
        top_ips: ::PageVisits.day_top_ips(date)
      )
    end

    # топ статей за дату: [[id, название, просмотры], ...]
    def top_pages(date)
      day_top = ::PageVisits.day_top_pages(date).first(10)
      titles = ::Page.where(id: day_top.map(&:first)).pluck(:id, :title).to_h
      day_top.map { |id, count| [id.to_i, titles[id.to_i], count] }
    end

    # Читатели переводов Библии: всего и по дням последней недели (график)
    def prepare_bible_visits
      @bible_visits = ::PageVisits.bible_visits
      @bible_week_visits = ::PageVisits.week_bible_visits
      # автоматика (флоты с браузерным UA) — отдельно от людей, чтобы рост волны
      # был виден, но не портил счётчики читателей
      @bible_farm_today = ::PageVisits.day_farm_bibles(Date.today)
      @bible_farm_total = ::PageVisits.day_farm_count(Date.today)
    end

    # Страницы всех языков и книги Библии, которые читают прямо сейчас (общий Redis-ключ «reading»)
    def prepare_reading_now
      data = ::PageVisits.reading_now(limit: 30)
      @reading_now_total = data.total_readers

      ids = data.pages.map(&:first)
      pages = if ids.any?
                ::Page.where(id: ids, is_published: true, is_deleted: [nil, false])
                  .select(:id, :title, :lang).index_by(&:id)
              else
                {}
              end

      @reading_now = data.pages.filter_map do |id, count|
        page = pages[id]
        [page, count, data.countries[[:page, id]]] if page
      end.first(10)
      # страны читателей — для флагов перед цифрой «читают сейчас»
      @reading_now_bibles = data.bibles.map do |content_lang, book_code, count|
        [content_lang, book_code, count, data.countries[[:bible, content_lang, book_code]]]
      end
      # Всего прочитали: накопленные счётчики страниц за всё время
      @reading_now_visits = ::PageVisits.visits(@reading_now.map { |page, _count| page.id }) if @reading_now.any?
    end

    # Последние реакции читателей: одна реакция на IP, поэтому это число людей, а не просмотров.
    def prepare_reactions
      @reactions_total = ::PageReaction.count
      @reactions_week = ::PageReaction.where(created_at: 7.days.ago..).count

      by_kind = ::PageReaction.group(:kind).count
      @reaction_counts = ::PageReaction::KINDS.keys.index_with { |kind| by_kind[kind].to_i }

      @reactions = ::PageReaction.includes(:page)
        .order(created_at: :desc, id: :desc)
        .limit(REACTIONS_LIMIT)
        .to_a
    end
  end
end
