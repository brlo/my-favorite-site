// Нарезка речи на куски: один кусок — один вызов нативного синтезатора.
// Android принимает не больше ~4000 символов за раз, берём с запасом.
export const MAX_CHUNK = 2600

export function splitLongText(text) {
  const parts = text.match(/[^.!?…]+[.!?…]+["'»”]?\s*|[^.!?…]+$/g) || [text]
  const pieces = []
  let buffer = ''

  const flush = () => {
    if (buffer) pieces.push(buffer)
    buffer = ''
  }

  for (const part of parts) {
    if (part.length > MAX_CHUNK) {
      flush()
      // совсем без знаков препинания — режем по словам
      let rest = part
      while (rest.length > MAX_CHUNK) {
        let cut = rest.lastIndexOf(' ', MAX_CHUNK)
        if (cut < MAX_CHUNK / 2) cut = MAX_CHUNK
        pieces.push(rest.slice(0, cut).trim())
        rest = rest.slice(cut).trim()
      }
      buffer = rest
      continue
    }
    if (buffer && buffer.length + part.length + 1 > MAX_CHUNK) flush()
    buffer += (buffer ? ' ' : '') + part
  }
  flush()
  return pieces
}

export function chunkSegments(segments) {
  const chunks = []
  let current = ''

  const flush = () => {
    const value = current.trim()
    if (value) chunks.push(value)
    current = ''
  }

  for (const segment of segments) {
    for (const piece of splitLongText(segment)) {
      if (current && current.length + piece.length + 1 > MAX_CHUNK) flush()
      current += (current ? ' ' : '') + piece
    }
  }
  flush()
  return chunks
}
