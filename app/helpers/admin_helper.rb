module AdminHelper
  # Для древних языков нет локали интерфейса — открываем статью с близкой локалью
  LOCALE_FOR_ANCIENT_LANG = {
    'la' => 'it', 'grc' => 'el', 'frm' => 'fr', 'fro' => 'fr', 'cop' => 'en', 'cu' => 'ru', 'xcl' => 'ru',
  }.freeze

  PAGE_TYPE_OPTIONS = [
    ['Статья', 1],
    ['Список', 4],
    ['Комментарий к библ. стиху', 3],
    ['Книга с разбивкой на стихи', 5],
  ].freeze

  PAGE_TYPE_HINTS = {
    1 => 'Просто статья. Обычно это разбор какого-то понятия или одной темы.',
    3 => 'Апологетический разбор стиха Библии. В заголовке укажите только адрес стиха: Быт. 1:5 — тогда статья привяжется к стиху на сайте.',
    4 => 'Статья, к которой можно добавить меню из ссылок на другие статьи. Меню появится после сохранения статьи.',
    5 => 'Режим публикации небольших книг (например, древних писателей). Книга автоматически разобьётся на стихи.',
  }.freeze

  EDIT_MODE_OPTIONS = [
    ['Админы', 1],
    ['Модераторы', 2],
    ['Автор и редакторы', 3],
  ].freeze

  SEO_KIND_OPTIONS = [
    ['— обычная статья', ''],
    ['Автор (Person)', 'person'],
    ['Книга (Book)', 'book'],
  ].freeze

  SEO_KIND_HINTS = {
    '' => 'Разметка статьи (Article). Подходит большинству страниц.',
    'person' => 'Страница автора: поисковики увидят Person с именем и годами жизни из подзаголовка.',
    'book' => 'Страница книги: поисковики увидят Book, автор подтянется из меню страницы-автора.',
  }.freeze

  # Варианты для выбора раздела в кабинете автора: «— — Название»
  def author_menu_options(by_parent, parent_id = nil, depth = 0, excluded_ids: [])
    by_parent[parent_id].to_a.flat_map do |item|
      next [] if excluded_ids.include?(item.id)

      [["#{'— ' * depth}#{item.title}", item.id]] +
        author_menu_options(by_parent, item.id, depth + 1, excluded_ids:)
    end
  end

  # id пункта и всех его подпунктов: их нельзя выбрать новым разделом
  def author_menu_subtree_ids(by_parent, item_id)
    result = []
    queue = [item_id]
    until queue.empty?
      children = by_parent[queue.shift].to_a
      result.concat(children.map(&:id))
      queue.concat(children.map(&:id))
    end
    result
  end

  # «Готово» и возврат к странице автора нужны не только хозяину (pages_owner),
  # но и админу, который открыл авторскую страницу и её статьи.
  def return_to_author_page?(page)
    parent = page.parent
    return false unless parent

    page_owner?(parent) || (current_user&.is_admin? && parent.is_page_author?)
  end

  # адрес статьи на сайте
  def admin_public_page_path(page)
    lang = page.lang.to_s
    locale = I18n.available_locales.map(&:to_s).include?(lang) ? lang : LOCALE_FOR_ANCIENT_LANG.fetch(lang, 'ru')
    "/#{locale}/#{lang}/w/#{page.path}"
  end

  # Поле с подсказками (combobox_controller.js).
  # С label: в поле видно название (label), а в форму уходит value — скрытым полем (например, id родителя).
  # Без label: в поле само значение (например, path), подсказки только помогают его найти.
  def admin_combobox(name, value, url:, key:, label: nil, placeholder: nil, note: nil, min_length: 2, id: nil, form: nil)
    by_label = !label.nil?
    tag.div(class: 'combobox', data: { controller: 'combobox', combobox_url_value: url,
                                       combobox_key_value: key, combobox_min_length_value: min_length }) do
      safe_join([
        tag.input(type: 'text', id:, name: (name unless by_label), value: (by_label ? label : value), form:,
                  placeholder:, autocomplete: 'off', role: 'combobox',
                  data: { combobox_target: 'input',
                          action: 'input->combobox#search keydown->combobox#keydown blur->combobox#blur' }),
        (hidden_field_tag(name, value, id: nil, form:, data: { combobox_target: 'value' }) if by_label),
        (tag.button('×', type: 'button', class: 'combobox-clear', title: 'Очистить', data: { action: 'combobox#clear' }) if by_label),
        tag.ul(class: 'combobox-list', role: 'listbox', hidden: true, data: { combobox_target: 'list' }),
        (tag.div(note, class: 'hint', data: { combobox_target: 'note' }) if by_label),
      ].compact)
    end
  end

  def admin_page_picker(name, value, key: 'path', **opts)
    kind = opts.delete(:kind)
    url = kind ? admin_autocomplete_pages_path(kind:) : admin_autocomplete_pages_path
    admin_combobox(name, value, url:, key:,
                   placeholder: opts.delete(:placeholder) || 'Начните вводить название статьи', **opts)
  end

  # подпись для текущего родителя статьи
  def admin_parent_label(page)
    parent = page.parent_id.present? && ::Page.select(:id, :title, :path, :lang).find_by(id: page.parent_id)
    return ['', nil] unless parent

    ["#{flag_by_lang(parent.lang)} #{parent.title}", "#{parent.path} · ##{parent.id}"]
  end

  # подпись для группы переводов: другие статьи этой группы
  def admin_group_label(page)
    return ['', nil] if page.group_lang_id.blank?

    others = ::Page.where(group_lang_id: page.group_lang_id).where.not(id: page.id).limit(5).pluck(:lang, :title)
    label = others.any? ? others.map { |lang, title| "#{flag_by_lang(lang)} #{title}" }.join(', ') : 'Других переводов пока нет'
    [label, "ID группы: #{page.group_lang_id}"]
  end

  def admin_lang_options
    ::PAGE_LANGS.keys.map { [page_lang_string_full(_1, is_translate: true), _1] }
  end

  def admin_dict_options
    ::DictWord::DICTS.map { |code, d| [d['name'], code] }
  end

  def admin_page_badges(page)
    safe_join([
      (tag.i('удалена', class: 'badge red') if page.is_deleted),
      (tag.i('скрыта', class: 'badge') unless page.is_published),
      (tag.i('лента', class: 'badge green') if page.is_news),
    ].compact, ' ')
  end

  def admin_user_badges(user)
    safe_join([
      (tag.i('админ', class: 'badge blue') if user.is_admin),
      (tag.i('автор', class: 'badge green') if user.pages_owner.to_a.any?),
      (tag.i('заблокирован', class: 'badge red') if user.is_blocked),
      (tag.i('вход заморожен', class: 'badge red') if user.lock_expires_at.present?),
      admin_activation_badge(user),
    ].compact, ' ')
  end

  def admin_activation_badge(user)
    return if user.email.blank?

    if user.activated?
      tag.i('почта ✓', class: 'badge green')
    else
      tag.i('почта не подтверждена', class: 'badge yellow')
    end
  end

  def admin_time(time)
    time ? l(time.in_time_zone, format: '%Y-%m-%d %H:%M') : '—'
  end

  # Строки сравнительной таблицы «вчера / сегодня»: объединение ключей двух срезов.
  # Порядок — по убыванию суммы, отсутствующее значение показываем нулём.
  def admin_compare_rows(yesterday, today, limit: 10)
    y = yesterday.to_a.first(limit).to_h { |key, count| [key, count.to_i] }
    t = today.to_a.first(limit).to_h { |key, count| [key, count.to_i] }
    (y.keys | t.keys)
      .sort_by { |key| [-(y[key].to_i + t[key].to_i), key.to_s] }
      .map { |key| [key, y[key].to_i, t[key].to_i] }
  end

  # Подпись IP в сводке: флаг и ISO-код страны, если локальная геобаза её знает
  def admin_ip_label(ip)
    country = ::IpCountry.country_for(ip)
    return ip if country.blank?

    tag.span(class: 'dash-ip') do
      safe_join([
        tag.span(admin_country_flag(country), class: 'dash-ip__flag', 'aria-hidden': 'true'),
        tag.span(country, class: 'dash-ip__code', title: 'Страна по IP'),
        tag.span(ip.to_s, class: 'dash-ip__address'),
      ], ' ')
    end
  end

  # Флаг-эмодзи из ISO-кода страны: 'RU' => '🇷🇺'. На Windows флаги не рисуются
  # (видны две буквы кода), поэтому рядом в сводке всегда стоит и сам код.
  def admin_country_flag(code)
    code = code.to_s.upcase
    return '' unless code.match?(/\A[A-Z]{2}\z/)

    code.codepoints.map { |char| char + 127_397 }.pack('U*')
  end

  # Страна в сводке: флаг и ISO-код
  def admin_country_label(code)
    tag.span(class: 'dash-ip') do
      safe_join([
        tag.span(admin_country_flag(code), class: 'dash-ip__flag', 'aria-hidden': 'true'),
        tag.span(code, class: 'dash-ip__code'),
      ], ' ')
    end
  end

  # Флаги стран читающих (не больше трёх) — перед цифрой «читают сейчас»
  def admin_reader_flags(codes)
    codes = Array(codes).first(::PageVisits::READING_FLAGS_LIMIT)
    return '' if codes.empty?

    tag.span(class: 'dash-flags', title: "Страны читающих: #{codes.join(', ')}") do
      safe_join(codes.map { |code| tag.span(admin_country_flag(code), class: 'dash-flags__item') })
    end
  end

  # То же для топа статей: элементы [id, название, просмотры]
  def admin_compare_articles(yesterday, today, limit: 10)
    y = (yesterday || []).first(limit).to_h { |id, title, count| [id, [title, count.to_i]] }
    t = (today || []).first(limit).to_h { |id, title, count| [id, [title, count.to_i]] }
    (y.keys | t.keys)
      .sort_by { |id| [-(y.dig(id, 1).to_i + t.dig(id, 1).to_i), (y.dig(id, 0) || t.dig(id, 0)).to_s] }
      .map do |id|
        [y.dig(id, 0) || t.dig(id, 0) || "Статья ##{id}", y.dig(id, 1).to_i, t.dig(id, 1).to_i]
      end
  end

  # Палитра линий недельного графика переводов: оттенки разнесены по кругу,
  # а соседние различаются ещё и светлотой — иначе близкие hue сливаются.
  BIBLE_CHART_COLORS = 24.times.map do |index|
    hue = (index * 360.0 / 24).round
    lightness = index.even? ? 45 : 62
    "hsl(#{hue}, 70%, #{lightness}%)"
  end.freeze

  # Цвет перевода на недельном графике: постоянный для кода, чтобы линия не меняла
  # цвет при перестановке строк.
  def admin_bible_chart_color(code)
    index = ::BIB_LANG_TO_LOCALE.keys.index(code) || 0
    BIBLE_CHART_COLORS[index % BIBLE_CHART_COLORS.size]
  end

  # Подпись дня под графиком: «пн 24»
  def admin_dash_day_label(date)
    "#{%w[вс пн вт ср чт пт сб][date.wday]} #{date.day}"
  end

  # Плавная линия через точки графика: монотонная кубическая интерполяция
  # (Fritsch–Carlson). Обычная кривая Безье на резких пиках вылезает выше
  # и ниже значений, а эта проходит точно по точкам и не даёт «горбов».
  def admin_dash_smooth_path(points)
    return '' if points.empty?

    xs = points.map { |point| point[0].to_f }
    ys = points.map { |point| point[1].to_f }
    last = points.size - 1
    path = +"M #{xs[0].round(1)},#{ys[0].round(1)}"
    return path if last.zero?

    slopes = (0...last).map { |index| (ys[index + 1] - ys[index]) / (xs[index + 1] - xs[index]) }
    tangents = Array.new(points.size, 0.0)
    tangents[0] = slopes.first
    tangents[last] = slopes.last

    (1...last).each do |index|
      tangents[index] = if slopes[index - 1] * slopes[index] <= 0
                          0.0
                        else
                          (slopes[index - 1] + slopes[index]) / 2.0
                        end
    end

    # Fritsch–Carlson: если касательная слишком крутая, усредняем её с секущей,
    # иначе кубика выходит за пределы соседних точек.
    (0...last).each do |index|
      next if slopes[index].zero?

      alpha = tangents[index] / slopes[index]
      beta = tangents[index + 1] / slopes[index]
      next if alpha * alpha + beta * beta <= 9

      scale = 3.0 / Math.sqrt(alpha * alpha + beta * beta)
      tangents[index] = scale * alpha * slopes[index]
      tangents[index + 1] = scale * beta * slopes[index]
    end

    (0...last).each do |index|
      width = xs[index + 1] - xs[index]
      c1x = xs[index] + width / 3.0
      c1y = ys[index] + tangents[index] * width / 3.0
      c2x = xs[index + 1] - width / 3.0
      c2y = ys[index + 1] - tangents[index + 1] * width / 3.0
      path << " C #{c1x.round(1)},#{c1y.round(1)} #{c2x.round(1)},#{c2y.round(1)} " \
              "#{xs[index + 1].round(1)},#{ys[index + 1].round(1)}"
    end

    path
  end

  # Цвет столбиков компактного недельного графика посещений.
  # Метрики разного порядка, поэтому у каждой своя карточка и свой цвет.
  VISIT_CHART_COLORS = {
    'Люди' => '#5f9e4f',
    'Уникальные IP' => '#4a86c5',
    'Подозрительные' => '#c8823c',
    'Поисковые боты' => '#8a8f98',
    'Автоматика' => '#b25858',
  }.freeze

  def admin_visit_chart_color(name)
    VISIT_CHART_COLORS.fetch(name, '#8a8f98')
  end

  # Шаг сетки графика (1, 2, 5 или 10 с нужным порядком), чтобы ось была читаемой
  def admin_dash_chart_step(max_value)
    return 1 if max_value.to_i <= 4

    raw = max_value / 4.0
    magnitude = 10 ** Math.log10(raw).floor
    normalized = raw / magnitude
    factor = if normalized <= 1
               1
             elsif normalized <= 2
               2
             elsif normalized <= 5
               5
             else
               10
             end
    (factor * magnitude).round
  end

  def admin_bible_label(code)
    ::I18n.t("bib_translations.#{code}", default: code)
  end
end
