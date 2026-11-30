import { Controller } from "@hotwired/stimulus"
import notifications from "services/notifications_service"
import { t, getCurrentLocalization } from "lib/localization"
import { textWithFurigana } from "lib/tools"

// Кнопка «скопировать цитату» в углу каждой цитаты статьи.
// Копирует текст цитаты, источник под ней (параграф в скобках, см.
// Page::HtmlRenderer#mark_quote_sources) и ссылку на страницу — так цитата
// не теряет провенанс, когда её вставляют в чужой комментарий.
//
// HTML статьи в базе не меняется: кнопки добавляются на клиенте, поэтому
// работают сразу на всех уже сохранённых страницах.

const COPY_ICON = `
  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
    <rect x="9" y="9" width="11" height="11" rx="2"></rect>
    <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path>
  </svg>`

const DONE_ICON = `
  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
    <path d="M20 6 9 17l-5-5"></path>
  </svg>`

const BLOCK_TAGS = new Set([
  "P", "DIV", "LI", "UL", "OL", "H1", "H2", "H3", "H4", "H5", "H6",
  "BLOCKQUOTE", "TR", "TABLE", "FIGURE", "FIGCAPTION",
])

// Текст узла с переносами между блоками и фуриганой (漢字[かんじ]) — innerText
// так не умеет: он либо склеивает абзацы, либо ломается на <ruby>.
function nodeText(node) {
  if (node.nodeType === Node.TEXT_NODE) return node.nodeValue
  if (node.nodeType !== Node.ELEMENT_NODE) return ""
  const tag = node.tagName
  if (tag === "SCRIPT" || tag === "STYLE" || tag === "BUTTON" || tag === "RT" || tag === "RP") return ""
  if (tag === "BR") return "\n"
  if (tag === "RUBY") return textWithFurigana(node, true)

  const inner = Array.from(node.childNodes).map(nodeText).join("")
  return BLOCK_TAGS.has(tag) ? `\n${inner}\n` : inner
}

function cleanText(text) {
  return String(text || "")
    .replace(/[ \t]+/g, " ")
    .replace(/ *\n */g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim()
}

// Источник под цитатой: параграф целиком в скобках — (О Крещении) или (Фрагменты, 33)
function sourceOf(quote) {
  const next = quote.nextElementSibling
  if (!next || next.tagName !== "P") return null

  const raw = next.textContent.replace(/\s+/g, " ").trim()
  if (!raw || raw.length > 240) return null
  if (!/^\(.+\)\.?$/.test(raw)) return null

  const name = raw.replace(/^\(\s*/, "").replace(/\s*\)\.?$/, "").trim()
  if (!name) return null

  const link = next.querySelector("a[href]")
  return { name, url: link ? link.href : null }
}

function label(key, fallback) {
  const value = t(key)
  return value && value !== key ? value : fallback
}

// Цитата может уже начинаться с кавычек — тогда вторые не ставим
const QUOTE_MARKS = /^[«»"“”„‟「」『』'‚’]/

export default class extends Controller {
  connect() {
    this.handleClick = this.handleClick.bind(this)
    this.element.addEventListener("click", this.handleClick)
    this.decorate()
  }

  disconnect() {
    this.element.removeEventListener("click", this.handleClick)
  }

  // Только верхние цитаты: вложенным кнопка не нужна
  decorate() {
    this.element.querySelectorAll("blockquote").forEach((quote) => {
      if (quote.parentElement.closest("blockquote")) return
      if (quote.querySelector(":scope > .quote-copy-btn")) return

      const button = document.createElement("button")
      button.type = "button"
      button.className = "quote-copy-btn"
      button.setAttribute("aria-label", label("copyQuote", "Copy quote"))
      button.title = label("copyQuote", "Copy quote")
      button.innerHTML = COPY_ICON
      quote.prepend(button)
    })
  }

  handleClick(event) {
    const button = event.target.closest(".quote-copy-btn")
    if (!button || !this.element.contains(button)) return

    event.preventDefault()
    event.stopPropagation()

    const quote = button.closest("blockquote")
    if (quote) this.copy(quote, button)
  }

  quotedText(quote) {
    const clone = quote.cloneNode(true)
    clone.querySelectorAll(".quote-copy-btn, sup.foot-ref").forEach((el) => el.remove())

    const text = cleanText(nodeText(clone))
    if (!text) return ""
    if (QUOTE_MARKS.test(text)) return text

    const localization = getCurrentLocalization() || {}
    const start = localization.quoteStart || "«"
    const end = localization.quoteEnd || "»"
    return `${start}${text}${end}`
  }

  htmlText(quote) {
    const clone = quote.cloneNode(true)
    clone.querySelectorAll(".quote-copy-btn, sup.foot-ref").forEach((el) => el.remove())

    // ссылки внутри цитаты должны остаться рабочими вне сайта,
    // а якорные ссылки на сноски без самой статьи бессмысленны
    clone.querySelectorAll("a[href]").forEach((link) => {
      if (link.getAttribute("href").startsWith("#")) link.replaceWith(document.createTextNode(link.textContent))
      else link.setAttribute("href", link.href)
    })

    const source = sourceOf(quote)
    if (!source) return clone.outerHTML

    const meta = document.createElement("p")
    meta.append("— ")
    if (source.url) {
      const link = document.createElement("a")
      link.href = source.url
      link.textContent = source.name
      meta.append(link)
    } else {
      meta.append(source.name)
    }

    return `${clone.outerHTML}\n<p>${meta.innerHTML}</p>`
  }

  plainText(quote) {
    const quoted = this.quotedText(quote)
    if (!quoted) return ""

    const source = sourceOf(quote)
    if (!source) return quoted

    return `${quoted}\n\n— ${source.url ? `${source.name}: ${source.url}` : source.name}`
  }

  async copy(quote, button) {
    const plain = this.plainText(quote)
    if (!plain) return

    const copied = await this.copyToClipboard(this.htmlText(quote), plain)
    if (!copied) {
      notifications.error(label("quoteCopyFailed", "Could not copy the quote"))
      return
    }

    this.showCopied(button)
    notifications.add(`<t>${label("quoteCopied", "Quote copied")}</t>`)
  }

  async copyToClipboard(html, plain) {
    if (window.isSecureContext && navigator.clipboard?.write && typeof ClipboardItem !== "undefined") {
      try {
        await navigator.clipboard.write([
          new ClipboardItem({
            "text/html": new Blob([html], { type: "text/html" }),
            "text/plain": new Blob([plain], { type: "text/plain" }),
          }),
        ])
        return true
      } catch (e) {
        console.warn("Clipboard API:", e)
      }
    }

    // Запасной способ (работает и по http): подменяем данные в событии copy
    const onCopy = (event) => {
      event.clipboardData.setData("text/html", html)
      event.clipboardData.setData("text/plain", plain)
      event.preventDefault()
    }
    document.addEventListener("copy", onCopy, { once: true })
    try {
      return document.execCommand("copy")
    } catch (e) {
      console.warn("execCommand copy:", e)
      return false
    } finally {
      document.removeEventListener("copy", onCopy)
    }
  }

  showCopied(button) {
    clearTimeout(button.quoteCopiedTimer)
    button.classList.add("copied")
    button.innerHTML = DONE_ICON
    button.quoteCopiedTimer = setTimeout(() => {
      button.classList.remove("copied")
      button.innerHTML = COPY_ICON
    }, 1600)
  }
}
