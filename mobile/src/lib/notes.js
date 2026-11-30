// Заметки пользователя: черновики ответов, которые собираются во время чтения.
// Живут в локальной SQLite отдельно от контента: синхронизация, очистка
// скачанных страниц и переводов их не касаются.
import { notesQuery, notesQueryOne, notesRun, notesPersist } from './db.js'
import { settings } from './settings.js'

const now = () => Date.now()

export async function listNotes() {
  return notesQuery('SELECT * FROM notes ORDER BY updated_at DESC, id DESC')
}

export async function getNote(id) {
  return notesQueryOne('SELECT * FROM notes WHERE id = ?', [Number(id)])
}

export async function createNote(origin = null) {
  const ts = now()
  const res = await notesRun(
    `INSERT INTO notes (title, body, origin_lang, origin_path, origin_title, created_at, updated_at)
     VALUES ('', '', ?, ?, ?, ?, ?)`,
    [origin?.lang ?? null, origin?.path ?? null, origin?.title ?? null, ts, ts],
  )
  let id = res?.changes?.lastId
  if (!id) id = (await notesQueryOne('SELECT last_insert_rowid() AS id'))?.id
  settings.activeNoteId = id
  await notesPersist()
  return getNote(id)
}

export async function saveNote(id, { title, body }) {
  await notesRun(
    'UPDATE notes SET title = ?, body = ?, updated_at = ? WHERE id = ?',
    [String(title ?? ''), String(body ?? ''), now(), Number(id)],
  )
  await notesPersist()
}

export async function deleteNote(id) {
  await notesRun('DELETE FROM notes WHERE id = ?', [Number(id)])
  await notesPersist()
  if (Number(settings.activeNoteId) === Number(id)) settings.activeNoteId = null
}

// Заметка, в которую сейчас складываем: последняя открытая, иначе самая свежая,
// иначе новая пустая.
export async function activeNote(origin = null) {
  if (settings.activeNoteId) {
    const note = await getNote(settings.activeNoteId)
    if (note) return note
  }
  const fresh = await notesQueryOne('SELECT * FROM notes ORDER BY updated_at DESC, id DESC LIMIT 1')
  if (fresh) {
    settings.activeNoteId = fresh.id
    return fresh
  }
  return createNote(origin)
}

// Дописать фрагмент (цитату или стих) в конец заметки. Пустой заголовок
// получает осмысленное имя от источника, чтобы список не состоял из «Без названия».
export async function appendToNote(text, origin = null) {
  const value = String(text ?? '').trim()
  if (!value) return null

  const note = await activeNote(origin)
  if (!note) return null

  const body = note.body ? `${note.body}\n\n${value}` : value
  const title = (note.title || '').trim() ? note.title : (origin?.title || '')
  const ts = now()

  await notesRun(
    `UPDATE notes
        SET title = ?, body = ?,
            origin_lang = COALESCE(?, origin_lang),
            origin_path = COALESCE(?, origin_path),
            origin_title = COALESCE(?, origin_title),
            updated_at = ?
      WHERE id = ?`,
    [title, body, origin?.lang ?? null, origin?.path ?? null, origin?.title ?? null, ts, note.id],
  )
  await notesPersist()

  return { ...note, title, body, updated_at: ts }
}

// Первая строка заметки без разметки — для списка.
export function noteSnippet(note) {
  return String(note?.body || '').replace(/\s+/g, ' ').trim().slice(0, 140)
}
