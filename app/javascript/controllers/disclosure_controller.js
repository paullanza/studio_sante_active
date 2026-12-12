import { Controller } from "@hotwired/stimulus"

// PROTOTYPE (throwaway branch): a button that shows or hides its panel
// (a table row, which <details> can't be).
export default class extends Controller {
  static targets = ["button", "panel"]

  toggle() {
    const open = this.panelTarget.hidden
    this.panelTarget.hidden = !open
    this.buttonTarget.setAttribute("aria-expanded", String(open))
  }
}
