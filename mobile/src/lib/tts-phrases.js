// Фразы, которые синтезатор проговаривает вокруг цитат и ссылок.
// Язык фраз — язык текста, а не интерфейса: цитату на русском объявляем
// по-русски, даже если интерфейс английский.

export const TTS_PHRASES = {
  ru: { quoteStart: 'Цитата.', quoteEnd: 'Конец цитаты.', link: 'ссылка' },
  en: { quoteStart: 'Quote.', quoteEnd: 'End of quote.', link: 'link' },
  de: { quoteStart: 'Zitat.', quoteEnd: 'Ende des Zitats.', link: 'Link' },
  fr: { quoteStart: 'Citation.', quoteEnd: 'Fin de la citation.', link: 'lien' },
  es: { quoteStart: 'Cita.', quoteEnd: 'Fin de la cita.', link: 'enlace' },
  it: { quoteStart: 'Citazione.', quoteEnd: 'Fine della citazione.', link: 'collegamento' },
  el: { quoteStart: 'Παράθεμα.', quoteEnd: 'Τέλος παραθέματος.', link: 'σύνδεσμος' },
  ja: { quoteStart: '引用。', quoteEnd: '引用おわり。', link: 'リンク' },
  ko: { quoteStart: '인용.', quoteEnd: '인용 끝.', link: '링크' },
  'zh-Hans': { quoteStart: '引文。', quoteEnd: '引文结束。', link: '链接' },
  'zh-Hant': { quoteStart: '引文。', quoteEnd: '引文結束。', link: '連結' },
  ar: { quoteStart: 'اقتباس.', quoteEnd: 'نهاية الاقتباس.', link: 'رابط' },
  he: { quoteStart: 'ציטוט.', quoteEnd: 'סוף הציטוט.', link: 'קישור' },
  fa: { quoteStart: 'نقل‌قول.', quoteEnd: 'پایان نقل‌قول.', link: 'پیوند' },
  hi: { quoteStart: 'उद्धरण।', quoteEnd: 'उद्धरण समाप्त।', link: 'लिंक' },
  tr: { quoteStart: 'Alıntı.', quoteEnd: 'Alıntı sonu.', link: 'bağlantı' },
  sr: { quoteStart: 'Цитат.', quoteEnd: 'Крај цитата.', link: 'линк' },
  vi: { quoteStart: 'Trích dẫn.', quoteEnd: 'Hết trích dẫn.', link: 'liên kết' },
  sw: { quoteStart: 'Nukuu.', quoteEnd: 'Mwisho wa nukuu.', link: 'kiungo' },
  uz: { quoteStart: 'Iqtibos.', quoteEnd: 'Iqtibos tugadi.', link: 'havola' },
  tk: { quoteStart: 'Sitat.', quoteEnd: 'Sitatyň soňy.', link: 'salgy' },
  hy: { quoteStart: 'Մեջբերում.', quoteEnd: 'Մեջբերման վերջ.', link: 'հղում' },
  la: { quoteStart: 'Sententia.', quoteEnd: 'Finis sententiae.', link: 'nexus' },
  grc: { quoteStart: 'Χωρίον.', quoteEnd: 'Τέλος τοῦ χωρίου.', link: 'σύνδεσμος' },
}

// Языки контента без собственных фраз — берём ближайший.
const ALIASES = {
  cu: 'ru',
  xcl: 'hy',
  frm: 'fr',
  fro: 'fr',
  cop: 'ar',
}

// BCP 47 для системного синтезатора.
export const TTS_TAGS = {
  ar: 'ar-SA',
  hy: 'hy-AM',
  vi: 'vi-VN',
  de: 'de-DE',
  en: 'en-US',
  es: 'es-ES',
  fr: 'fr-FR',
  el: 'el-GR',
  he: 'he-IL',
  hi: 'hi-IN',
  fa: 'fa-IR',
  it: 'it-IT',
  ja: 'ja-JP',
  sw: 'sw-KE',
  ko: 'ko-KR',
  sr: 'sr-RS',
  ru: 'ru-RU',
  tk: 'tk-TM',
  tr: 'tr-TR',
  uz: 'uz-UZ',
  'zh-Hans': 'zh-CN',
  'zh-Hant': 'zh-TW',
  // латынь и древнегреческий читаем ближайшими живыми голосами
  la: 'it-IT',
  grc: 'el-GR',
  cu: 'ru-RU',
  xcl: 'hy-AM',
  frm: 'fr-FR',
  fro: 'fr-FR',
  cop: 'ar-SA',
}

export function phrasesFor(lang) {
  return TTS_PHRASES[lang] || TTS_PHRASES[ALIASES[lang]] || TTS_PHRASES.en
}

export function tagFor(lang) {
  return TTS_TAGS[lang] || TTS_TAGS[ALIASES[lang]] || lang || 'en-US'
}
