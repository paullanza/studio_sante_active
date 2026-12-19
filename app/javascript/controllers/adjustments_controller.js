import { Controller } from "@hotwired/stimulus"

// The « Ajustements » row of « Feuille de temps » (timesheets/_adjustments):
// its label shows or hides the list of hours corrections under it, like a
// day's séances (disclosure_controller.js), and « + » shows or hides the add
// form under it, focusing its first field.
//   <tbody data-controller="adjustments">
//     <button aria-expanded="false" data-adjustments-target="toggle" data-action="adjustments#toggleList">
//     <button aria-expanded="false" data-adjustments-target="add" data-action="adjustments#toggleForm">
//     <tr hidden data-adjustments-target="list">
//     <tr hidden data-adjustments-target="form">
export default class extends Controller {
  static targets = ["toggle", "add", "list", "form"]

  toggleList() {
    if (!this.hasListTarget) return
    this.#flip(this.listTarget, this.hasToggleTarget ? this.toggleTarget : null)
  }

  toggleForm() {
    if (!this.hasFormTarget) return
    const opening = this.#flip(this.formTarget, this.hasAddTarget ? this.addTarget : null)
    if (opening) this.formTarget.querySelector("select, input:not([type=hidden]), textarea")?.focus()
  }

  closeForm() {
    if (!this.hasFormTarget || this.formTarget.hidden) return
    this.#flip(this.formTarget, this.hasAddTarget ? this.addTarget : null)
  }

  #flip(panel, button) {
    const opening = panel.hidden
    panel.hidden = !opening
    button?.setAttribute("aria-expanded", String(opening))
    return opening
  }
}
