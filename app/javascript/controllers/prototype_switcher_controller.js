import { Controller } from "@hotwired/stimulus"

// PROTOTYPE (throwaway branch): ←/→ cycle the ?variant= of the page, except
// while typing in a field.
export default class extends Controller {
  static values = { prev: String, next: String }

  key(event) {
    if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return
    const target = event.target
    if (target.closest("input, textarea, select, [contenteditable]")) return

    event.preventDefault()
    Turbo.visit(event.key === "ArrowLeft" ? this.prevValue : this.nextValue, { action: "replace" })
  }
}
