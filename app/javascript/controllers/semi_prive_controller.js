import { Controller } from "@hotwired/stimulus"

// Saisir: a semi-privé service opens the group's other client rows (2 to 4
// clients in all). Each row is a <fieldset> holding a Turbo Frame
// (bookings/_semi_prive_member); a hidden row is disabled, so its inputs don't
// submit. « Ajouter un client » shows the next hidden row, « Retirer » hides
// one and loads it back empty. The server decides from the chosen service and
// checks the group (SemiPriveGroup); this only shows and hides rows.
export default class extends Controller {
  static targets = ["section", "slot", "add", "ticketNote", "ticketCount"]

  connect() {
    this.toggle()
  }

  // A service radio changed: open the section for a semi-privé service.
  toggle() {
    if (!this.hasSectionTarget) return

    const chosen = this.element.querySelector('input[name="session[fliip_service_id]"]:checked')
    const open = chosen?.dataset.semiPrive === "true"
    this.sectionTarget.hidden = !open
    this.sectionTarget.disabled = !open
    this.ticketNoteTargets.forEach(note => { note.hidden = !open })
    this.refresh()
  }

  add() {
    const slot = this.slotTargets.find(s => s.hidden)
    if (!slot) return

    slot.hidden = false
    slot.disabled = false
    slot.querySelector('input[type="search"]')?.focus()
    this.refresh()
  }

  remove(event) {
    const slot = event.target.closest('[data-semi-prive-target="slot"]')
    if (!slot) return

    slot.hidden = true
    slot.disabled = true
    const frame = slot.querySelector("turbo-frame")
    if (frame) {
      frame.removeAttribute("src") // so the same URL loads again
      frame.src = slot.dataset.blankUrl
    }
    this.refresh()
  }

  // The « Ajouter » button and the ticket's « + N » after a row or a client
  // changed (also on each row's turbo:frame-load).
  refresh() {
    if (!this.hasSectionTarget) return

    if (this.hasAddTarget) this.addTarget.hidden = !this.slotTargets.some(s => s.hidden)

    const open = !this.sectionTarget.hidden
    const others = this.slotTargets.filter(s => !s.hidden)
      .filter(s => s.querySelector('input[name$="[fliip_user_id]"]')).length
    this.ticketCountTargets.forEach(count => {
      count.hidden = !open || others === 0
      count.textContent = ` + ${others} autre${others > 1 ? "s" : ""}`
    })
  }
}
