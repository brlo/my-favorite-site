import { Controller } from "@hotwired/stimulus"

// Недельный график переводов: при наведении на строку легенды или на саму линию
// подсвечивает эту серию, притушивает остальные и показывает цифры у её вершин.
export default class extends Controller {
  connect() {
    this.series = Array.from(this.element.querySelectorAll(".dash-chart__series"))
    this.legend = Array.from(this.element.querySelectorAll(".dash-chart__legend-row"))
  }

  show(event) {
    this.highlight(event.currentTarget.getAttribute("data-series-code"))
  }

  hide() {
    this.highlight(null)
  }

  highlight(code) {
    const active = Boolean(code)

    this.element.classList.toggle("is-highlighting", active)

    this.series.forEach((item) => {
      item.classList.toggle("is-active", item.getAttribute("data-series-code") === code)
    })
    this.legend.forEach((item) => {
      item.classList.toggle("is-active", item.getAttribute("data-series-code") === code)
    })
  }
}
