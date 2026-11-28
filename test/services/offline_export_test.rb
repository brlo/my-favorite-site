require "test_helper"

# Пакет перевода для офлайн-приложения: разметка стихов и сноски jp-box.
class OfflineExportTest < ActiveSupport::TestCase
  test "пакет сохраняет слова Богородицы и сноски стиха" do
    create_verse(tr_code: 'jp-box', lang: 'ja', book: 'lk', book_id: 42, chapter: 1, line: 34, zavet: false,
                 text: '<mo>見[み]よ{{1}}</mo>', data: {'notes' => {'1' => 'пояснение'}})

    data = pack_for('jp-box')
    verse = data['verses'].find { |row| row[3].include?('<mo>') }

    assert verse, 'стих со словами Богородицы должен попасть в пакет'
    assert_equal 5, verse.size
    assert_equal({ '1' => 'пояснение' }, verse[4])
  end

  test "у стихов без сносок пятый элемент пустой" do
    create_verse(tr_code: 'ru', lang: 'ru', book: 'gen', book_id: 1, chapter: 1, line: 1)

    verse = pack_for('ru')['verses'].find { |row| row[3] == 'В начале сотворил Бог небо и землю.' }

    assert verse
    assert_equal 5, verse.size
    assert_nil verse[4]
  end

  test "смена формата пакета меняет версию jp-box" do
    assert_equal "123-456-f#{::Offline::Export::PACK_FORMAT}", ::Offline::Export.pack_version('jp-box', '123-456')
    assert_equal '123-456', ::Offline::Export.pack_version('ru', '123-456')
  end

  private

  def pack_for(tr_code)
    path = ::Rails.root.join('tmp', "bible-#{tr_code}-#{SecureRandom.hex(4)}.json.gz")
    ::Offline::Export.build_bible_pack(tr_code, 'test', path)
    ::Zlib::GzipReader.open(path) { |gz| ::JSON.parse(gz.read) }
  ensure
    ::File.delete(path) if path && ::File.exist?(path)
  end
end
