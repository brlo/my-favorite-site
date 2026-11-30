import { Controller } from "@hotwired/stimulus"

// Правка перевода слова в подстрочнике по двойному клику (только админ).
// В <rt> лежит не просто текст, а разметка: [<a class='word-link'>перевод</a>],
// где ссылка ведёт в словарь. Поэтому при правке нельзя заменять содержимое
// <rt> обычным текстом: ссылка (и скобки) должны остаться, иначе слово
// перестаёт вести в словарь до перезагрузки страницы.
export default class extends Controller {
  static values = {
    id: Number
  }

  connect() {
    this.originalText = this.element.dataset.word
  }

  edit(event) {
    event.stopPropagation()
    if (this.isEditing) return

    const rt = this.element.querySelector('rt')
    if (!rt) return

    // запоминаем, как был устроен <rt>, чтобы вернуть его после правки
    const link = rt.querySelector('a.word-link')
    this.linkHref = link ? link.getAttribute('href') : null
    this.hasBrackets = !!rt.querySelector('v')

    this.isEditing = true
    // у слова без перевода data-word нет — правим то, что видно в <rt>
    const currentText = this.element.dataset.word ?? rt.textContent.trim()
    this.originalText = currentText
    const verseId = this.element.dataset.verseId
    const wordIndex = this.element.dataset.wordIndex

    // Создаем input с классами
    const input = document.createElement('input')
    input.type = 'text'
    input.value = currentText
    input.className = 'interlinear-edit-input'

    // Добавляем класс editing на ruby
    this.element.classList.add('editing')

    rt.textContent = ''
    rt.appendChild(input)
    input.focus()
    input.select()

    const save = () => {
      const newValue = input.value.trim()
      // save if changed
      if (currentText !== input.value) this.saveWord(verseId, wordIndex, newValue, currentText)
      this.finishEditing(rt, newValue)
    }

    const cancel = () => {
      this.finishEditing(rt, this.originalText)
    }

    input.addEventListener('blur', save)
    input.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault()
        input.blur()
      } else if (e.key === 'Escape' && (e.ctrlKey || e.metaKey)) {
        e.preventDefault()
        cancel()
      }
    })

    this._input = input
    this._save = save
    this._cancel = cancel
  }

  finishEditing(rt, text) {
    if (!this.isEditing) return
    this.isEditing = false

    this.renderTranslation(rt, text)
    this.originalText = text
    this.element.classList.remove('editing')

    if (this._input) {
      this._input.removeEventListener('blur', this._save)
      this._input.removeEventListener('keydown', this._cancel)
      this._input = null
    }
  }

  // Возвращает <rt> в тот же вид, что был до правки: скобки и ссылка в словарь
  // сохраняются, меняется только сам перевод.
  renderTranslation(rt, text) {
    rt.textContent = ''

    if (this.hasBrackets) rt.appendChild(this.bracket('['))

    if (this.linkHref) {
      const link = document.createElement('a')
      link.className = 'word-link'
      link.href = this.linkHref
      link.textContent = text
      rt.appendChild(link)
    } else {
      rt.appendChild(document.createTextNode(text))
    }

    if (this.hasBrackets) rt.appendChild(this.bracket(']'))
  }

  bracket(text) {
    const node = document.createElement('v')
    node.textContent = text
    return node
  }

  async saveWord(verseId, wordIndex, newText, previousText) {
    try {
      const locale_and_lang = window.location.pathname.split('/').filter(Boolean).slice(0, 2).join('/');
      const response = await fetch(`/${locale_and_lang}/verses/${verseId}/update_interlinear_word`, {
        method: 'PATCH',
        headers: {
          'Content-Type': 'application/json',
          'X-CSRF-Token': document.querySelector('meta[name="csrf-token"]').content
        },
        body: JSON.stringify({
          word_index: wordIndex,
          word: newText
        })
      })

      if (!response.ok) throw new Error('Failed to save')

      this.element.dataset.word = newText
      this.showFeedback('✓', 'success')
    } catch (error) {
      console.error('Error saving word:', error)
      // не сохранилось — откатываем и слово, и подпись под ним
      const rt = this.element.querySelector('rt')
      this.element.dataset.word = previousText
      this.originalText = previousText
      this.renderTranslation(rt, previousText)
      this.showFeedback('✗', 'error')
    }
  }

  showFeedback(symbol, type) {
    const rt = this.element.querySelector('rt')
    if (!rt) return
    const savedText = this.element.dataset.word

    const indicator = document.createElement('span')
    indicator.textContent = symbol
    indicator.className = `interlinear-feedback interlinear-feedback-${type}`

    rt.appendChild(indicator)

    setTimeout(() => {
      if (indicator.parentNode && !this.isEditing) {
        indicator.remove()
        this.renderTranslation(rt, savedText)
      }
    }, 1500)
  }
}
