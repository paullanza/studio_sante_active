import { Controller } from "@hotwired/stimulus"

// PROTOTYPE (ENG-243, throwaway branch): ←/→ cycle the page's ?variant=,
// except while typing in a field.
export default class extends Controller {
  static values = { prev: String, next: String }

  key(event) {
    if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return
    if (event.target.closest("input, textarea, select, [contenteditable]")) return

    event.preventDefault()
    Turbo.visit(event.key === "ArrowLeft" ? this.prevValue : this.nextValue, { action: "replace" })
  }
}
