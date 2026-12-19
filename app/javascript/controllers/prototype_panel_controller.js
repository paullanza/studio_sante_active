import { Controller } from "@hotwired/stimulus"

// PROTOTYPE (ENG-243, throwaway branch): one panel shown at a time, picked
// by a trigger's data-key (a day, or « corrections »). Clicking the open one
// again closes it; Escape closes it.
//   <div data-controller="prototype-panel">
//     <tr data-action="click->prototype-panel#show" data-key="2026-12-07">
//     <section data-prototype-panel-target="panel" data-key="2026-12-07" hidden>
export default class extends Controller {
  static targets = ["panel", "trigger", "empty"]
  static values = { open: String }

  connect() {
    this.onKey = (event) => { if (event.key === "Escape") this.openValue = "" }
    window.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    window.removeEventListener("keydown", this.onKey)
  }

  show(event) {
    if (event.target.closest("input, textarea, select, a, form")) return
    const key = event.currentTarget.dataset.key
    this.openValue = this.openValue === key ? "" : key
  }

  close() {
    this.openValue = ""
  }

  openValueChanged() {
    const key = this.openValue
    this.panelTargets.forEach((panel) => { panel.hidden = panel.dataset.key !== key })
    this.triggerTargets.forEach((trigger) => trigger.classList.toggle("is-selected", trigger.dataset.key === key))
    if (this.hasEmptyTarget) this.emptyTarget.hidden = key !== ""
    this.element.classList.toggle("has-open-panel", key !== "")
  }
}
