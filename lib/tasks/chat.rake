namespace :chat do
  namespace :rooms do
    desc 'Список комнат чата'
    task list: :environment do
      Chat::Room.order(:id).each do |room|
        puts "#{room.id}\t#{room.slug}\t#{room.title_for('ru')}"
      end
    end

    desc 'Создать или обновить комнату: bin/rails "chat:rooms:upsert[slug,title]"'
    task :upsert, %i[slug title] => :environment do |_task, args|
      slug = args[:slug].to_s
      abort 'Укажите slug: bin/rails "chat:rooms:upsert[questions,Вопросы]"' if slug.empty?

      room = Chat::Room.find_or_initialize_by(slug: slug)
      room.title = args[:title] if args[:title].present?
      room.save!
      puts "Комната ##{room.id}: #{room.slug} — #{room.title_for('ru')}"
    end
  end
end
