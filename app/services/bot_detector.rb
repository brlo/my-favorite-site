# Определение ботов по User-Agent.
#
# Основную работу делает гем browser (его список краулеров регулярно обновляется),
# сюда дописываем тех, кого гем не узнаёт, и важные для статистики UA — чтобы у них
# было понятное имя в сводке. Кандидатов видно по логам nginx и по блоку «Топ IP».
class BotDetector
  # имя для сводки => регулярка по User-Agent
  CUSTOM_BOTS = {
    'Turnitin'           => /turnitin/i,      # антиплагиат-краулер
    'pdfmin'             => /pdfmin/i,        # качает PDF-версии страниц
    'axios'              => /\baxios\//i,     # http-клиент из node.js
    'Claude-User'        => /claude-user|claude-code/i,
    # Краулеры поисковиков и ИИ, которые исполняют JS и иначе попадают в «читателей».
    # Большинство из них гем browser уже узнаёт, но держим явно: во-первых, список гема
    # может измениться, во-вторых, для сводки важно понятное имя, а не «Generic Bot».
    'OAI-SearchBot'      => /oai-searchbot/i,
    'Reflectionbot'      => /reflectionbot/i,
    'PerplexityBot'      => /perplexitybot/i,
    'Baiduspider'        => /baiduspider/i,
    'meta-externalagent' => /meta-externalagent/i,
    'YisouSpider'        => /yisouspider/i,
    'HeadlessChrome'     => /headlesschrome/i,
    'ElevenlabsCrawler'  => /elevenlabscrawler/i,
  }.freeze

  # заглушки на месте настоящего User-Agent (реальный браузер всегда присылает полный UA)
  JUNK_UAS = ['-', 'android', 'unknown'].freeze

  class << self
    # browser — объект Browser (гем browser) или nil
    def bot?(browser)
      return false if browser.nil?
      return true if browser.bot?

      ua = browser.ua.to_s
      JUNK_UAS.include?(ua) || CUSTOM_BOTS.any? { |_name, regexp| ua.match?(regexp) }
    end

    # имя бота для сводки; осмысленно только когда bot? вернул true
    def bot_name(browser)
      ua = browser&.ua.to_s
      # своё имя важнее общего из гема: «OAI-SearchBot» полезнее, чем «Generic Bot»
      CUSTOM_BOTS.each { |name, regexp| return name if ua.match?(regexp) }
      return browser.bot.name if browser&.bot?
      return 'UA-заглушка' if JUNK_UAS.include?(ua)

      nil
    end
  end
end
