module SessionsHelper
  OUTCOME_BADGE_CLASSES = { chargee: "badge--chargee", moins24: "badge--moins24", absence: "badge--absence" }.freeze

  # The badge modifier for a séance's outcome (Présent·e, -24h, Absence).
  def outcome_badge_class(session)
    OUTCOME_BADGE_CLASSES.fetch(session.outcome)
  end

  # What the shared séance card (sessions/_seance) shows on each page. The
  # Service page (no context) has the client and usage at its top; Saisir and
  # Confirmations list one trainer's séances; only Confirmations confirms.
  SEANCE_CARD_PARTS = {
    "service"       => { check: false, client: false, usage: false, trainer: true,  status: true },
    "saisir"        => { check: false, client: true,  usage: true,  trainer: false, status: false },
    "confirmations" => { check: true,  client: true,  usage: true,  trainer: false, status: false },
    "recentes"      => { check: false, client: true,  usage: true,  trainer: true,  status: true },
    "personnel"     => { check: false, client: true,  usage: true,  trainer: false, status: true }
  }.freeze

  def seance_card_parts(context)
    SEANCE_CARD_PARTS.fetch(context.presence || "service")
  end

  # « ven. 13/11/2026 · 17 h 00 », with French day names from config/locales/fr.yml.
  def seance_datetime(time)
    return "—" unless time

    l(time, format: "%a %d/%m/%Y · %H h %M")
  end

  # « Non confirmée » for a séance or consultation awaiting payroll, else
  # « Confirmée le dd/mm/yyyy ».
  def confirmation_status(record)
    unless record.confirmed
      return tag.span("Non confirmée", class: "text-unconfirmed")
    end

    label = record.confirmed_at ? "Confirmée le #{l(record.confirmed_at.to_date)}" : "Confirmée"
    tag.span(label, class: "text-muted")
  end

  # The « Durée » choices, [label, value].
  STANDARD_DURATION_CHOICES = [ [ "1 h", "1.0" ], [ "30 min", "0.5" ] ].freeze
  NINETY_MINUTES_CHOICE = [ "1 h 30", "1.5" ].freeze

  # A séance's edit card: only the durations its service allows
  # (Session#allowed_durations).
  def seance_duration_choices(session)
    session.ninety_minutes? ? [ NINETY_MINUTES_CHOICE ] : STANDARD_DURATION_CHOICES
  end

  # Saisir: all three durations, those the chosen service doesn't allow hidden
  # and disabled. seance_duration_controller.js swaps them when another
  # service is chosen.
  def booking_duration_choices(session)
    ninety = session.ninety_minutes?
    STANDARD_DURATION_CHOICES.map { |text, value| [ text, value, duration_option_html(false, ninety) ] } +
      [ [ *NINETY_MINUTES_CHOICE, duration_option_html(true, ninety) ] ]
  end

  SUBMIT_LABELS = { moins24: "Enregistrer : -24h, séance déduite" }.freeze

  # What the booking form shows above its button for the chosen service,
  # presence and duration: the outcome, the absences left after this one, and
  # whether the service has run out of what this séance needs. Mirrors
  # Session#set_session_type_and_duration and respect_quota_limits;
  # seance_outcome_controller.js does the same in the browser. Nil outcome
  # without a service. `editing: true` (the edit card) gives the séance's own
  # usage back, as Session#recalculate_type does.
  def seance_outcome_preview(session, editing: false)
    service = session.fliip_service
    return { outcome: nil, duration: 1.0, absences_after: nil, none_left: false, submit_label: "Enregistrer la séance" } unless service

    duration = session.allowed_durations.include?(session.duration.to_f) ? session.duration.to_f : session.default_duration
    free_left, paid_left = seance_left(session, editing:)
    outcome =
      if session.present then :chargee
      elsif free_left >= duration then :absence
      else :moins24
      end
    needed_left = outcome == :absence ? free_left : paid_left

    {
      outcome: outcome,
      duration: duration,
      free_left: free_left,
      paid_left: paid_left,
      absences_after: (free_left - duration if outcome == :absence),
      none_left: !service.allocation_to_define? && needed_left < duration,
      submit_label: SUBMIT_LABELS.fetch(outcome, editing ? "Enregistrer" : "Enregistrer la séance")
    }
  end

  def duration_option_html(ninety_option, ninety_service)
    { hidden: ninety_option != ninety_service, data: { seance_duration_target: "option", ninety_minutes: ninety_option } }
  end

  SEMI_PRIVE_SUBMIT_LABEL = "Enregistrer le semi-privé".freeze

  # One client of a semi-privé in the ticket and the confirmation dialog:
  # their name, service and outcome from that service's own counts, as
  # semi_prive_controller.js writes them in the browser. `service` may be nil
  # (not chosen yet).
  def semi_prive_ticket_line(name, service, present:, duration:)
    preview = seance_outcome_preview(Session.new(fliip_service: service, present: present, duration: duration))
    detail =
      if preview[:none_left] then "Plus de séances disponibles sur ce service."
      elsif preview[:outcome] == :absence then absence_use_line(preview[:duration], preview[:absences_after])
      elsif preview[:outcome] == :moins24 then "Aucune absence restante : séance déduite (-24h)."
      end
    {
      name: name, service_name: service&.service_name.presence || (service ? "Service" : "Service à choisir"),
      outcome: preview[:outcome], label: Session::OUTCOME_LABELS[preview[:outcome]] || "—",
      detail: detail, none_left: preview[:none_left]
    }
  end

  # [absences left, paid séances left] for the preview. With the allocation
  # still « à définir » there are no absences and no paid limit (the model
  # charges the séance and skips the quota check).
  def seance_left(session, editing:)
    service = session.fliip_service
    return [ 0.0, Float::INFINITY ] if service.allocation_to_define?
    return [ session.free_left_excluding_self, session.paid_left_excluding_self ] if editing

    [ service.remaining_free_sessions.to_f, service.remaining_paid_sessions.to_f ]
  end

  # « Utilise 1 absence · 1 restante après celle-ci ».
  def absence_use_line(duration, absences_after)
    left = absences_after.to_f
    "Utilise #{format_count(duration)} absence · #{format_count(left)} #{left < 2 ? 'restante' : 'restantes'} après celle-ci"
  end

  # The ticket's day, « mar. 24 nov. », from an ISO date (form_summary_controller.js
  # writes the same). Blank when the date can't be read.
  def ticket_day(iso_date)
    l(Date.iso8601(iso_date.to_s), format: "%a %-d %b")
  rescue Date::Error
    ""
  end

  # « 17 h 00 » from « 17:00 ».
  def ticket_time(hhmm)
    hhmm.to_s.sub(":", " h ")
  end

  def default_time_slot_str(now: Time.zone.now)
    now   = now.change(sec: 0)
    mins  = now.min >= 30 ? 30 : 0
    slot  = now.change(min: mins)

    day_start = now.change(hour: 6,  min: 0)
    day_last  = now.change(hour: 20, min: 30)

    slot = day_start if slot < day_start
    slot = day_last  if slot > day_last

    slot.strftime("%H:%M")
  end

  def sessions_modal_primary_label
    "Continuer"
  end

  def sessions_modal_secondary_label
    "Annuler"
  end

  # Asked before saving a séance where the client was absent.
  def sessions_modal_absence_title
    "Confirmer l'absence"
  end

  def sessions_modal_absence_body
    "Cette séance sera enregistrée comme une absence."
  end

  def sessions_modal_moins24_body
    "Aucune absence restante : cette séance sera enregistrée comme -24h et déduite du forfait."
  end

  # A semi-privé marked absent: every client, each with their outcome, follows.
  def sessions_modal_group_absence_body
    "Personne n'est venu : chaque client·e est enregistré·e selon son service."
  end

  def sessions_modal_absence_confirm_label
    "Confirmer l'absence"
  end

  def sessions_modal_absence_cancel_label
    "Revenir"
  end

  def sessions_modal_before_start_title
    "Séance avant le début du service"
  end

  def sessions_modal_before_start_body
    "La date choisie est avant la date de début du service. Veux-tu vraiment continuer?"
  end

  def sessions_modal_after_end_title
    "Séance après la fin du service"
  end

  def sessions_modal_after_end_body
    "La date choisie est après la date de fin du service. Veux-tu vraiment continuer?"
  end
end
