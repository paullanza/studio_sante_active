import { Controller } from "@hotwired/stimulus"

// Opens and closes a native <dialog> (.dialog). Escape closes it too.
//   <div data-controller="dialog">
//     <button data-action="dialog#open">…</button>
//     <dialog class="dialog" data-dialog-target="dialog">
//       <button data-action="dialog#close">Annuler</button> …
export default class extends Controller {
  static targets = ["dialog"]

  open() {
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  disconnect() {
    if (this.dialogTarget.open) this.dialogTarget.close()
  }
}
