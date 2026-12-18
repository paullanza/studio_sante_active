import { Controller } from "@hotwired/stimulus"

// Saisir: a semi-privé service opens the group's other client rows (2 to 4
// clients in all), stacked right under the first client in one block. Each
// row is a <fieldset> holding a Turbo Frame (bookings/_semi_prive_member); a
// hidden row is disabled, so its inputs don't submit. « Ajouter un client »
// shows the next hidden row, « Retirer » hides one and loads it back empty.
//
// The ticket then lists every client with their service and outcome, each
// from that service's own counts (as SessionsHelper#semi_prive_ticket_line
// renders them on the server); confirm_dialog_controller.js reads those lines
// for its dialog. The server decides from the chosen service and checks the
// group (SemiPriveGroup); this only shows what will be saved.
export default class extends Controller {
  static targets = ["group", "heading", "firstTitle", "firstClient", "section", "slot", "add",
                    "single", "groupTicket", "ticketClients", "firstNote", "sharedNote"]

  static LABELS = { chargee: "Présent·e", absence: "Absence", moins24: "-24h" }
  static SUBMIT = "Enregistrer le semi-privé"

  connect() {
    this.toggle()
  }

  // A service radio, the presence or the duration changed: open or close the
  // group for the first client's service, and redraw the ticket.
  toggle() {
    if (!this.hasSectionTarget) return

    const open = this.#firstService()?.dataset.semiPrive === "true"
    this.sectionTarget.hidden = !open
    this.sectionTarget.disabled = !open
    if (this.hasGroupTarget) this.groupTarget.classList.toggle("client-group--semi-prive", open)
    this.headingTargets.forEach(el => { el.hidden = !open })
    this.firstTitleTargets.forEach(el => { el.hidden = !open })
    // A semi-privé takes one note per client: the first client's note shows
    // in their block, and the séance's own note is off (disabled: not sent).
    this.firstNoteTargets.forEach(el => { el.hidden = !open; el.disabled = !open })
    this.sharedNoteTargets.forEach(el => { el.hidden = open; el.disabled = open })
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

  // « Ajouter » and the ticket, after a row, a client or a choice changed
  // (also on each row's turbo:frame-load).
  refresh() {
    if (!this.hasSectionTarget) return

    const open = !this.sectionTarget.hidden
    if (this.hasAddTarget) this.addTarget.hidden = !this.slotTargets.some(s => s.hidden)
    this.singleTargets.forEach(el => { el.hidden = open })
    if (this.hasGroupTicketTarget) this.groupTicketTarget.hidden = !open
    if (!open) return

    const lines = this.#clients().map(client => this.#line(client))
    if (this.hasTicketClientsTarget) this.ticketClientsTarget.replaceChildren(...lines.map(line => this.#item(line)))
    this.#submit(lines)
  }

  // The first client and each shown row with a client: name and chosen service radio.
  #clients() {
    const first = { name: this.hasFirstClientTarget ? this.firstClientTarget.dataset.clientName : "", service: this.#firstService() }
    const others = this.slotTargets.filter(slot => !slot.hidden).flatMap(slot => {
      const client = slot.querySelector('input[name$="[fliip_user_id]"]')
      if (!client) return []
      return [{ name: client.dataset.clientName, service: slot.querySelector('input[name$="[fliip_service_id]"]:checked') }]
    })
    return [first, ...others]
  }

  // Mirrors SessionsHelper#semi_prive_ticket_line.
  #line({ name, service }) {
    const present = this.#checked("session[present]")?.value !== "0"
    const duration = parseFloat(this.#checked("session[duration]")?.value || "1")
    if (!service) return { name, serviceName: "Service à choisir", outcome: null, label: "—", detail: null, noneLeft: false }

    const free = parseFloat(service.dataset.freeRemaining || "0")
    const paid = parseFloat(service.dataset.paidRemaining || "0")
    const outcome = present ? "chargee" : (free >= duration ? "absence" : "moins24")
    const noneLeft = (outcome === "absence" ? free : paid) < duration
    let detail = null
    if (noneLeft) detail = "Plus de séances disponibles sur ce service."
    else if (outcome === "absence") {
      const left = free - duration
      detail = `Utilise ${this.#count(duration)} absence · ${this.#count(left)} ${left < 2 ? "restante" : "restantes"} après celle-ci`
    } else if (outcome === "moins24") detail = "Aucune absence restante : séance déduite (-24h)."

    return { name, serviceName: service.dataset.summaryLabel || "Service", outcome, label: this.constructor.LABELS[outcome], detail, noneLeft }
  }

  // Same markup as bookings/_ticket_client.
  #item(line) {
    const li = document.createElement("li")
    li.className = "ticket-client"
    li.dataset.dialogLine = [line.name, line.serviceName, line.label].join(" · ")

    const who = this.#span("ticket-client__who")
    const name = document.createElement("strong")
    name.className = "ticket-client__name"
    name.textContent = line.name
    who.append(name, this.#span("ticket-client__service", line.serviceName))

    const badge = this.#span(`badge ${line.outcome ? `badge--${line.outcome}` : "badge--neutral"}`, line.label)
    li.append(who, badge)
    if (line.detail) {
      li.append(this.#span(`ticket-client__detail${line.noneLeft ? " ticket-client__detail--none" : ""}`, line.detail))
    }
    return li
  }

  // The gold button: one label for the group, off while a client has nothing left.
  #submit(lines) {
    const submit = this.element.querySelector("[data-seance-outcome-target='submit']")
    const label = this.element.querySelector("[data-seance-outcome-target='submitLabel']")
    if (label) label.textContent = this.constructor.SUBMIT
    if (submit) submit.disabled = lines.some(line => line.noneLeft)
  }

  #span(className, text = null) {
    const span = document.createElement("span")
    span.className = className
    if (text !== null) span.textContent = text
    return span
  }

  // « 1 », « 0,5 » (CountsHelper#format_count).
  #count(value) {
    return String(Math.round(value * 100) / 100).replace(".", ",")
  }

  #firstService() {
    return this.#checked("session[fliip_service_id]")
  }

  #checked(name) {
    return this.element.querySelector(`input[name="${name}"]:checked`)
  }
}
