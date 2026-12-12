import { Controller } from "@hotwired/stimulus"

// Shows or hides a panel from a button, for a panel <details> can't wrap
// (a table row: « Feuille de temps » opens a day's séances under it).
//   <tbody data-controller="disclosure">
//     <button aria-expanded="false" data-disclosure-target="button" data-action="disclosure#toggle">
//     <tr hidden data-disclosure-target="panel">
export default class extends Controller {
  static targets = ["button", "panel"]

  toggle() {
    const opening = this.panelTarget.hidden
    this.panelTarget.hidden = !opening
    this.buttonTarget.setAttribute("aria-expanded", String(opening))
  }
}
