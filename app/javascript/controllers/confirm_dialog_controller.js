import { Controller } from "@hotwired/stimulus"

// Saisir: asks before saving a séance, in a native <dialog>, one question at a
// time: first when the date is outside the service's dates, then when the
// client is absent (an absence is used, or -24h: a séance is deducted). The
// texts come from SessionsHelper, as data attributes on the dialog; the
// absence wording is read from the ticket so it matches what it shows.
// In a séance's edit card (fixedService) only the absence is asked, and only
// when the edit makes a present séance absent (wasAbsent false).
// For a semi-privé every client's service dates are checked, and the dialog
// lists every client with their service and outcome (the ticket's lines,
// written by semi_prive_controller.js).
export default class extends Controller {
  static targets = ["form", "dialog", "title", "body", "list", "confirmButton", "cancelButton", "date"]
  static values = { fixedService: Boolean, wasAbsent: Boolean }

  check(event) {
    if (this.confirmed) {
      this.confirmed = false
      return
    }

    this.pending = [this.#outsideServiceDates(), this.#absence()].filter(Boolean)
    if (this.pending.length === 0) return

    event.preventDefault()
    this.submitter = event.submitter
    this.#ask(this.pending.shift())
  }

  confirm() {
    this.dialogTarget.close()
    if (this.pending && this.pending.length > 0) {
      this.#ask(this.pending.shift())
      return
    }
    this.confirmed = true
    const form = this.hasFormTarget ? this.formTarget : this.element
    form.requestSubmit(this.submitter)
  }

  cancel() {
    this.pending = []
    this.dialogTarget.close()
  }

  #ask({ title, body, lines = [], confirmLabel, cancelLabel }) {
    this.titleTarget.textContent = title
    this.bodyTarget.textContent = body
    if (this.hasListTarget) {
      this.listTarget.replaceChildren(...lines.map(text => {
        const li = document.createElement("li")
        li.textContent = text
        return li
      }))
      this.listTarget.hidden = lines.length === 0
    }
    this.confirmButtonTarget.textContent = confirmLabel
    this.cancelButtonTarget.textContent = cancelLabel
    this.dialogTarget.showModal()
  }

  // ISO dates compare as strings. A semi-privé checks every client's service
  // and names the clients whose dates are passed.
  #outsideServiceDates() {
    const date = this.hasDateTarget ? this.dateTarget.value : ""
    if (!date) return null

    const outside = this.#services().map(({ name, service }) => {
      const { startDate, endDate } = service.dataset
      if (startDate && date < startDate) return { name, key: "beforeStart", service }
      if (endDate && date > endDate) return { name, key: "afterEnd", service }
      return null
    }).filter(Boolean)
    if (outside.length === 0) return null

    const d = this.dialogTarget.dataset
    const key = outside[0].key
    const lines = this.#group() ? outside.map(o => `${o.name} · ${o.service.dataset.summaryLabel || "Service"}`) : []
    return { title: d[`${key}Title`], body: d[`${key}Body`], lines, confirmLabel: d.continueLabel, cancelLabel: d.cancelLabel }
  }

  // The chosen services: the séance's, and in a semi-privé each other
  // client's (rows shown, with a service chosen).
  #services() {
    const first = this.#checked("session[fliip_service_id]")
    const list = first ? [{ name: this.#firstName(), service: first }] : []
    if (!this.#group()) return list

    this.element.querySelectorAll("[data-semi-prive-target='slot']:not([hidden])").forEach(slot => {
      const client = slot.querySelector('input[name$="[fliip_user_id]"]')
      const service = slot.querySelector('input[name$="[fliip_service_id]"]:checked')
      if (client && service) list.push({ name: client.dataset.clientName, service })
    })
    return list
  }

  #firstName() {
    return this.element.querySelector("[data-semi-prive-target='firstClient']")?.dataset.clientName || ""
  }

  // The semi-privé lines in the ticket, when the group is open.
  #group() {
    const ticket = this.element.querySelector("[data-semi-prive-target='groupTicket']")
    return ticket && !ticket.hidden ? ticket : null
  }

  #absence() {
    if (this.#checked("session[present]")?.value !== "0") return null
    if (this.fixedServiceValue) {
      if (this.wasAbsentValue) return null
    } else if (!this.#checked("session[fliip_service_id]")) {
      return null
    }

    const d = this.dialogTarget.dataset
    const group = this.#group()
    if (group) {
      const lines = [...group.querySelectorAll("[data-dialog-line]")].map(li => li.dataset.dialogLine)
      return { title: d.absenceTitle, body: d.groupAbsenceBody, lines, confirmLabel: d.absenceConfirmLabel, cancelLabel: d.absenceCancelLabel }
    }

    const moins24 = this.element.querySelector("[data-seance-outcome-target='moins24Alert']")
    const body = moins24 && !moins24.hidden
      ? d.moins24Body
      : `${d.absenceBody} ${this.element.querySelector("[data-seance-outcome-target='absenceLine']")?.textContent.trim() || ""}`.trim()

    return { title: d.absenceTitle, body, confirmLabel: d.absenceConfirmLabel, cancelLabel: d.absenceCancelLabel }
  }

  #checked(name) {
    return this.element.querySelector(`input[name="${name}"]:checked`)
  }
}
