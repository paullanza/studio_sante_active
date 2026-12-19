import { Controller } from "@hotwired/stimulus"

// « Feuille de temps » (timesheets/show): the panel beside the grid. One
// panel open at a time, picked by a row's data-key (a day's date, or
// « ajustements »); with none open, the journal shows. Clicking the open row
// again, « Fermer » or Escape closes it. The open key goes in the URL
// (`?jour=`), so a reload opens it again; the server renders it open.
//   <div data-controller="timesheet-panel" data-timesheet-panel-open-value="">
//     <tr data-timesheet-panel-target="trigger" data-key="2027-01-05" data-action="click->timesheet-panel#rowClick">
//       <a href="?jour=2027-01-05" aria-controls="jour-2027-01-05" data-key="2027-01-05" data-action="timesheet-panel#toggle">
//     <div data-timesheet-panel-target="journal">
//     <section data-timesheet-panel-target="panel" data-key="2027-01-05" hidden>
export default class extends Controller {
  static targets = ["panel", "trigger", "journal"]
  static values = { open: String }

  connect() {
    this.onKeydown = (event) => {
      if (event.key !== "Escape" || !this.openValue) return
      if (event.target.closest("input, textarea, select")) return
      this.close()
    }
    document.addEventListener("keydown", this.onKeydown)
    this.ready = true
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKeydown)
    this.ready = false
  }

  // The date link (or « Ajustements »): opens its panel, or closes it when open.
  toggle(event) {
    event.preventDefault()
    this.#open(event.currentTarget.dataset.key)
  }

  // Anywhere else on the row, except its inputs and links.
  rowClick(event) {
    if (event.target.closest("a, button, input, textarea, select, label, form")) return
    this.#open(event.currentTarget.dataset.key)
  }

  close(event) {
    event?.preventDefault()
    const key = this.openValue
    this.openValue = ""
    this.#triggerFor(key)?.querySelector("a[aria-controls]")?.focus({ preventScroll: true })
  }

  openValueChanged(key) {
    this.panelTargets.forEach((panel) => { panel.hidden = panel.dataset.key !== key })
    this.triggerTargets.forEach((trigger) => this.#mark(trigger))
    if (this.hasJournalTarget) this.journalTarget.hidden = key !== ""
    this.element.classList.toggle("has-open-panel", key !== "")
    // The first call, on load, shows what the server rendered.
    if (!this.ready) return

    this.#syncUrl(key)
    if (key) this.panelTargets.find((panel) => panel.dataset.key === key)?.focus({ preventScroll: true })
  }

  // A row drawn again by a Turbo Stream (« Ajustements ») keeps its state.
  triggerTargetConnected(trigger) {
    this.#mark(trigger)
  }

  #open(key) {
    this.openValue = this.openValue === key ? "" : key
  }

  #mark(trigger) {
    const open = trigger.dataset.key === this.openValue
    trigger.classList.toggle("is-selected", open)
    trigger.querySelector("a[aria-controls]")?.setAttribute("aria-expanded", String(open))
  }

  #triggerFor(key) {
    return this.triggerTargets.find((trigger) => trigger.dataset.key === key)
  }

  #syncUrl(key) {
    const url = new URL(window.location.href)
    if (key) {
      url.searchParams.set("jour", key)
    } else {
      url.searchParams.delete("jour")
    }
    window.history.replaceState(window.history.state, "", url)
  }
}
