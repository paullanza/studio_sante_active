import { Controller } from "@hotwired/stimulus"

// Saisir: a 90-minute service (ServiceDefinition#ninety_minutes?) is logged
// only as « 1 h 30 », any other service as « 1 h » or « 30 min ». Shows the
// Durée options the chosen service allows (SessionsHelper#booking_duration_choices
// renders the same on the server) and keeps one of them checked; hidden ones
// are disabled, so they don't submit. The server still validates
// (Session#duration_fits_service). Listed first in the page's data-action, so
// seance-outcome and form-summary read the duration it leaves checked.
export default class extends Controller {
  static targets = ["option"]

  update() {
    const service = this.element.querySelector('input[name="session[fliip_service_id]"]:checked')
    if (!service || this.optionTargets.length === 0) return

    const ninety = service.dataset.ninetyMinutes === "true"
    const shown = []
    this.optionTargets.forEach((option) => {
      const input = option.querySelector("input")
      const show = (option.dataset.ninetyMinutes === "true") === ninety
      option.hidden = !show
      input.disabled = !show
      if (show) shown.push(input)
      else input.checked = false
    })

    if (!shown.some((input) => input.checked)) shown[0].checked = true
  }
}
