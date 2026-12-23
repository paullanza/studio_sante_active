import { Controller } from "@hotwired/stimulus"

// The eye button in a password field: shows or hides what was typed. The
// button is hidden in the HTML, since it does nothing without JavaScript.
// The password is hidden again when the form submits, so the browser treats it
// as a password, and before Turbo caches the page: Turbo only blanks
// type="password" inputs in its snapshots.
export default class extends Controller {
  static targets = ["input", "button"]

  connect() {
    this.buttonTarget.hidden = false
  }

  toggle() {
    this.setVisible(this.inputTarget.type === "password")
  }

  hide() {
    this.setVisible(false)
  }

  setVisible(visible) {
    this.inputTarget.type = visible ? "text" : "password"
    this.buttonTarget.setAttribute("aria-pressed", visible)
  }
}
