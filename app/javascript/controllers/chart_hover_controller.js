import { Controller } from "@hotwired/stimulus"

// Недельный график переводов: подсвечивает серию, выбранную в легенде или на самом
// графике, а остальные притушивает. Цифры у вершин показываем только при наведении
// на линию — при наведении на строку легенды достаточно подсветки.
export default class extends Controller {
  connect() {
    this.series = Array.from(this.element.querySelectorAll(".dash-chart__series"))
    this.legend = Array.from(this.element.querySelectorAll(".dash-chart__legend-row"))
  }

  showLegend(event) {
    this.highlight(event.currentTarget.getAttribute("data-series-code"), false)
  }

  showSeries(event) {
    this.highlight(event.currentTarget.getAttribute("data-series-code"), true)
  }

  hide() {
    this.highlight(null, false)
  }

  highlight(code, showValues) {
    const active = Boolean(code)

    this.element.classList.toggle("is-highlighting", active)
    this.element.classList.toggle("is-values", active && showValues)

    this.series.forEach((item) => {
      item.classList.toggle("is-active", item.getAttribute("data-series-code") === code)
    })
    this.legend.forEach((item) => {
      item.classList.toggle("is-active", item.getAttribute("data-series-code") === code)
    })
  }
}
