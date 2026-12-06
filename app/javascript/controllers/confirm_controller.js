import { Controller } from "@hotwired/stimulus"

// Asks before submitting a form that Turbo doesn't handle (data-turbo="false"),
// where data-turbo-confirm does nothing. On the form:
//   data-controller="confirm" data-confirm-message-value="…" data-action="submit->confirm#ask"
export default class extends Controller {
  static values = { message: String }

  ask(event) {
    if (!window.confirm(this.messageValue)) event.preventDefault()
  }
}
