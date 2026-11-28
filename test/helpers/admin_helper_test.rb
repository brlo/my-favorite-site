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
end
