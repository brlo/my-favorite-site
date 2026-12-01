require 'test_helper'

class AdminHelperTest < ActionView::TestCase
  include AdminHelper

  test 'admin_compare_rows объединяет ключи и подставляет 0 за отсутствующий день' do
    rows = admin_compare_rows({ 'ChatGPT' => 5 }, { 'ClaudeBot' => 2, 'ChatGPT' => 1 })

    assert_equal [['ChatGPT', 5, 1], ['ClaudeBot', 0, 2]], rows
  end

  test 'admin_compare_rows принимает топ IP парами' do
    rows = admin_compare_rows([['10.0.0.1', 3]], [['10.0.0.2', 1]])

    assert_equal [['10.0.0.1', 3, 0], ['10.0.0.2', 0, 1]], rows
  end

  test 'admin_compare_articles берёт название из любого дня и ставит нули' do
    rows = admin_compare_articles([[1, 'Вчерашняя', 3]], [[2, 'Сегодняшняя', 2]])

    assert_equal [['Вчерашняя', 3, 0], ['Сегодняшняя', 0, 2]], rows
  end

  test 'admin_country_flag делает флаг-эмодзи из ISO-кода' do
    assert_equal '🇷🇺', admin_country_flag('RU')
    assert_equal '🇯🇵', admin_country_flag('jp')
    assert_equal '', admin_country_flag('')
    assert_equal '', admin_country_flag('RUS')
  end

  test 'admin_ip_label показывает флаг и код страны, когда база знает IP' do
    stubbing(::IpCountry, :country_for, 'RU') do
      html = admin_ip_label('77.88.55.66')

      assert_includes html, '🇷🇺'
      assert_includes html, 'RU'
      assert_includes html, '77.88.55.66'
    end
  end

  test 'admin_ip_label оставляет голый IP, если страны нет' do
    stubbing(::IpCountry, :country_for, nil) do
      assert_equal '77.88.55.66', admin_ip_label('77.88.55.66')
    end
  end

  test 'admin_country_label показывает флаг и код страны' do
    html = admin_country_label('JP')

    assert_includes html, '🇯🇵'
    assert_includes html, 'JP'
  end

  test 'admin_reader_flags выводит до трёх флагов стран' do
    html = admin_reader_flags(%w[RU DE US FR])

    assert_equal 3, html.scan('dash-flags__item').size
    assert_includes html, '🇷🇺'
    assert_not_includes html, '🇫🇷'
  end

  test 'admin_reader_flags без стран ничего не выводит' do
    assert_equal '', admin_reader_flags([])
    assert_equal '', admin_reader_flags(nil)
  end

  test 'admin_dash_chart_step подбирает круглый шаг сетки' do
    assert_equal 1, admin_dash_chart_step(3)
    assert_equal 5, admin_dash_chart_step(9)
    assert_equal 10, admin_dash_chart_step(27)
    assert_equal 50, admin_dash_chart_step(100)
  end

  test 'цвет перевода постоянен и различается у соседних переводов' do
    ru = admin_bible_chart_color('ru')
    jp_box = admin_bible_chart_color('jp-box')

    assert_equal ru, admin_bible_chart_color('ru')
    assert_match(/\Ahsl\(\d+, 70%, (45|62)%\)\z/, ru)
    assert_not_equal ru, jp_box
  end

  test 'admin_dash_day_label подписывает день недели и число' do
    assert_equal 'вт 24', admin_dash_day_label(Date.new(2026, 11, 24))
  end

  test 'admin_dash_smooth_path ведёт плавную кривую через все точки' do
    path = admin_dash_smooth_path([[0, 50], [10, 10], [20, 40], [30, 40]])

    assert path.start_with?('M 0.0,50.0')
    assert path.end_with?('30.0,40.0')
    # по сегменту Безье на каждый промежуток между точками
    assert_equal 3, path.scan('C').size
    assert_includes path, '10.0,10.0'
    assert_includes path, '20.0,40.0'
  end

  test 'admin_dash_smooth_path не выводит кривую за пределы пика' do
    # пик 10 между двумя нулями: контрольные точки не должны уходить выше/ниже
    path = admin_dash_smooth_path([[0, 60], [10, 10], [20, 60]])
    control_ys = path.scan(/C [\d.]+,([\d.]+) [\d.]+,([\d.]+)/).flatten.map(&:to_f)

    assert control_ys.all? { |y| y.between?(10, 60) }, "кривая выходит за пределы точек: #{control_ys}"
  end

  test 'admin_dash_smooth_path возвращает точку для одной точки и пустую строку без точек' do
    assert_equal 'M 7.0,8.0', admin_dash_smooth_path([[7, 8]])
    assert_equal '', admin_dash_smooth_path([])
  end

end
