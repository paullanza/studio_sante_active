# « Feuille de temps » (timesheets/show): the grid's column groups, the top
# bar's pay categories, and how hours and days read.
module TimesheetsHelper
  # The grid's header: each group with its columns, in Timesheet::COLUMNS
  # order, as [column, short label, full label]. A group of one column has no
  # sub-label.
  TIMESHEET_GROUPS = [
    [ "Admin", [ [ :admin, nil, nil ] ] ],
    [ "CEG", [ [ :ceg, nil, nil ] ] ],
    [ "Comptoir", [ [ :comptoir, nil, nil ] ] ],
    [ "Ent. privé", [ [ :dossiers, "Doss.", "Dossiers" ], [ :prive_present, "Prés.", "Présent" ], [ :prive_absent, "Abs.", "Absent (-24h)" ] ] ],
    [ "Semi-privé", [ [ :semi_present, "Prés.", "Présent" ], [ :semi_absent, "Abs.", "Absent (-24h)" ] ] ],
    [ "Serv. spéciaux", [ [ :speciaux_present, "Prés.", "Présent" ], [ :speciaux_absent, "Abs.", "Absent (-24h)" ] ] ]
  ].freeze

  # The top bar's tiles, in Timesheet::PAY_CATEGORIES order.
  TIMESHEET_CATEGORY_LABELS = {
    admin: "Admin",
    ceg: "CEG",
    comptoir: "Comptoir",
    entrainement_prive: "Ent. privé",
    semi_prive: "Semi-privé",
    services_speciaux: "Serv. spéciaux"
  }.freeze

  # A séance's pay category in a day's detail, short.
  TIMESHEET_ITEM_CATEGORIES = {
    "entrainement_prive" => "Privé",
    "semi_prive" => "Semi-privé",
    "services_speciaux" => "Spéciaux"
  }.freeze

  # The entered columns' names, for a cell's label and its errors.
  TIMESHEET_ENTERED_LABELS = { admin: "Admin", ceg: "CEG", comptoir: "Comptoir", dossiers: "Dossiers" }.freeze

  # Every column's name in full, for a super admin's change to a Transmise
  # timesheet (its form and its message), in Timesheet::COLUMNS order.
  TIMESHEET_COLUMN_LABELS = TIMESHEET_ENTERED_LABELS.merge(
    prive_present: "Ent. privé, Présent",
    prive_absent: "Ent. privé, Absent",
    semi_present: "Semi-privé, Présent",
    semi_absent: "Semi-privé, Absent",
    speciaux_present: "Serv. spéciaux, Présent",
    speciaux_absent: "Serv. spéciaux, Absent"
  ).freeze

  # Ids the Turbo Streams of TimesheetEntriesController replace: an entered
  # cell, and a day's total.
  def timesheet_cell_id(date, column)
    "ts-cell-#{date.iso8601}-#{column}"
  end

  def timesheet_day_total_id(date)
    "ts-total-#{date.iso8601}"
  end

  # « Admin, lun. 21/12 »: an entered cell's label for screen readers, and
  # what a refused value's message starts with.
  def timesheet_cell_label(column, date)
    name = TIMESHEET_COLUMN_LABELS.fetch(column.to_s.to_sym, "Heures")
    date ? "#{name}, #{timesheet_weekday(date)} #{timesheet_short_date(date)}" : name
  end

  # Hours French style (timesheet_decimal_hours), with the same hours as
  # hh:mm (timesheet_hhmm) on a smaller line under them for those who see it
  # (TimesheetPolicy#show_hhmm?, behind the `timesheet_hhmm` switch): « 1,1 »
  # over « 1h06 ». Zero reads « 0 » alone, or « 0 » over « 0h00 » with
  # `zero_hhmm: true` (the top bar's tiles, which keep one shape), or nothing
  # with `blank_zero: true` (a day's cells). Inputs show
  # timesheet_decimal_hours only: entry stays decimal.
  def timesheet_hours(value, blank_zero: false, zero_hhmm: false)
    return "" if blank_zero && value.to_f.zero?

    decimal = timesheet_decimal_hours(value)
    return decimal if (value.to_f.zero? && !zero_hhmm) || !timesheet_hhmm?

    safe_join([ decimal, tag.span(timesheet_hhmm(value), class: "ts-hhmm") ])
  end

  # Hours French style: 1.5 → « 1,5 », 2.0 → « 2 », 0.25 → « 0,25 ».
  def timesheet_decimal_hours(value)
    format_count(value)
  end

  # Hours and minutes, to the nearest minute, with no spaces: 1.1 → « 1h06 »,
  # 0.25 → « 0h15 », -1.5 → « -1h30 » (an hours correction).
  def timesheet_hhmm(value)
    minutes = (value.to_f * 60).round
    sign = minutes.negative? ? "-" : ""
    hours, rest = minutes.abs.divmod(60)
    "#{sign}#{hours}h#{rest.to_s.rjust(2, '0')}"
  end

  # Whether hours get their hh:mm line, once per request.
  def timesheet_hhmm?
    return @timesheet_hhmm if defined?(@timesheet_hhmm)

    @timesheet_hhmm = policy(Timesheet).show_hhmm?
  end

  # « dim. » and « 20/12 », for the date column.
  def timesheet_weekday(date)
    l(date, format: "%a")
  end

  def timesheet_short_date(date)
    l(date, format: "%d/%m")
  end

  # The owner's reminder of when entries close (Timesheet#open_until, the
  # end of the Sunday after the period): « Vous avez jusqu'au dimanche
  # 17 janvier à minuit pour entrer vos heures et vos notes. »
  def timesheet_deadline_note(timesheet)
    "Vous avez jusqu'au #{l(timesheet.open_until.to_date, format: '%A %-d %B')} à minuit " \
      "pour entrer vos heures et vos notes."
  end

  # The id of a day's Notes cell, which TimesheetNotesController draws again.
  def timesheet_notes_cell_id(date)
    "notes-#{date.iso8601}"
  end

  # A timesheet's page for a period: « Feuille de temps », with
  # `?personnel=` when it isn't the viewer's own. `jour` opens a panel on it
  # (a day's date, or « ajustements »).
  def timesheet_page_path(timesheet, period = timesheet.period, jour: nil)
    timesheet_person_path(timesheet.user_id, period, jour: jour)
  end

  # The same for a staff member by user id, e.g. the pager's neighbours.
  def timesheet_person_path(user_id, period, jour: nil)
    personnel = user_id unless user_id == current_user&.id
    timesheet_path({ periode: period&.to_param, personnel: personnel, jour: jour }.compact)
  end

  # What a super admin's change to a Transmise timesheet changed, for the
  # message at its top: a cell's hours before → after, or a correction
  # added or removed.
  def timesheet_transmitted_change_what(entry)
    case entry.kind
    when "transmitted_correction_added" then "Ajustement ajouté : #{timesheet_logged_correction(entry)}"
    when "transmitted_correction_removed" then "Ajustement supprimé : #{timesheet_logged_correction(entry)}"
    else timesheet_hours_change(entry)
    end
  end

  # « CEG, +1,5 pour le jeu. 10/12/2026 »: a correction as its log line
  # kept it (TimesheetLogEntry: the signed hours in `after` when added,
  # `before` when removed).
  def timesheet_logged_correction(entry)
    "#{TIMESHEET_COLUMN_LABELS.fetch(entry.column.to_s.to_sym, entry.column)}, " \
      "#{timesheet_signed_hours(entry.after || entry.before)} pour le #{timesheet_day_worked(entry.day)}"
  end

  # Hours with their sign, French style: « +1,5 », « -0,25 ».
  def timesheet_signed_hours(value)
    number = value.to_d
    "#{'+' if number.positive?}#{timesheet_decimal_hours(number)}"
  end

  # « jeu. 10/12/2026 »: a correction's day worked, which may be in another
  # year than the timesheet.
  def timesheet_day_worked(date)
    return "—" unless date

    "#{timesheet_weekday(date)} #{l(date)}"
  end

  # An automatic correction's link (ADR 0004): what caused it, « Séance :
  # Jean Tremblay », « Semi-privé : Jean Tremblay, Léa Roy » or
  # « Consultation : Léa Roy » (« Séance supprimée »… once deleted), opening
  # the Transmise timesheet it makes up for, where that day's detail lists it.
  SOURCE_LABELS = { "Session" => "Séance", "SemiPriveGroup" => "Semi-privé", "Consultation" => "Consultation" }.freeze

  def timesheet_correction_source(correction)
    source = correction.source
    label = case source
    when Session then "Séance : #{source.fliip_user&.full_name || 'client·e inconnu·e'}"
    when SemiPriveGroup then "Semi-privé : #{source.sessions.map { |s| s.fliip_user&.full_name }.compact.join(', ')}"
    when Consultation then "Consultation : #{source.full_name}"
    else "#{SOURCE_LABELS.fetch(correction.source_type, 'Séance')} supprimé#{'e' unless correction.source_type == 'SemiPriveGroup'}"
    end
    link_to label, timesheet_page_path(correction.transmitted_timesheet), class: "ts-adjustment__source"
  end

  # The column choices of the correction form: those the viewer may correct
  # (TimesheetPolicy#correction_columns), named in full.
  def timesheet_correction_column_choices(columns)
    columns.map { |column| [ TIMESHEET_COLUMN_LABELS.fetch(column), column.to_s ] }
  end

  # « Admin, lun. 21/12 : 1,5 → 2 »: one cell's hours before and after.
  def timesheet_hours_change(entry)
    "#{timesheet_cell_label(entry.column, entry.day)} : #{timesheet_decimal_hours(entry.before)} → #{timesheet_decimal_hours(entry.after)}"
  end

  # The choices of a super admin's change to a Transmise timesheet: its 14
  # days (« lun. 21/12/2026 ») and every column.
  def timesheet_change_day_choices(timesheet)
    timesheet.period.range.map { |date| [ "#{timesheet_weekday(date)} #{l(date)}", date.iso8601 ] }
  end

  def timesheet_change_column_choices
    Timesheet::COLUMNS.map { |column| [ TIMESHEET_COLUMN_LABELS.fetch(column), column.to_s ] }
  end

  # Each status's badge colour (docs/ui.md « Badges »): Ouverte blue,
  # Fermée orange (waiting for an admin), Vérifiée green, Transmise grey.
  TIMESHEET_STATUS_BADGES = {
    "ouverte" => "badge--planned",
    "fermee" => "badge--warning",
    "verifiee" => "badge--chargee",
    "transmise" => "badge--neutral"
  }.freeze

  def timesheet_status_label(status)
    Timesheet::STATUS_LABELS.fetch(status.to_s, status.to_s)
  end

  # A timesheet's status as a badge, always with its label.
  def timesheet_status_badge(timesheet)
    tag.span(timesheet.status_label, class: [ "badge", TIMESHEET_STATUS_BADGES.fetch(timesheet.status) ])
  end

  # What the status means for this timesheet, in one line: until when it is
  # open, when it transmits on its own, or when it was transmitted.
  def timesheet_status_hint(timesheet)
    transmits = "Transmission automatique le #{timesheet_weekday(timesheet.transmits_at.to_date)} " \
                "#{timesheet_short_date(timesheet.transmits_at.to_date)} à #{l(timesheet.transmits_at, format: '%H:%M')}."
    case timesheet.status
    when "ouverte"
      last_day = timesheet.open_until.to_date
      "Ouverte jusqu'au #{timesheet_weekday(last_day)} #{timesheet_short_date(last_day)} inclus. #{transmits}"
    when "fermee" then "Seuls les admins la modifient. #{transmits}"
    when "verifiee" then "Vérifiée par un·e admin. #{transmits}"
    when "transmise"
      at = timesheet.transmitted_at
      "Transmise#{" le #{l(at, format: '%d/%m/%Y à %H:%M')}" if at}. Les heures calculées sont celles enregistrées à la transmission."
    end
  end

  # The category a séance counts in, for a day's detail. A séance whose
  # allocation has no category counts in Entraînement privé; only those who
  # can set the category (show_to_define, TimesheetPolicy) see « À définir ».
  def timesheet_item_category(session, show_to_define:)
    category = session.fliip_service.service_definition&.pay_category
    TIMESHEET_ITEM_CATEGORIES[category] || (show_to_define ? "À définir" : TIMESHEET_ITEM_CATEGORIES.fetch("entrainement_prive"))
  end

  # ---------------------------------------------------------------------
  # The top bar's cards (timesheets/_totals)
  # ---------------------------------------------------------------------

  # One card: a pay category (or the total), its period hours, its two
  # weeks as payroll enters them, and the ajustements counted in week 1.
  TotalCard = Data.define(:key, :label, :hours, :weeks, :corrections) do
    def total? = key == :total
    def empty? = hours.zero? && corrections.zero?
  end

  # Every pay category, then the total. The weeks come from
  # Timesheet#payroll_weeks (week 1 includes the ajustements), so they add up
  # to the period. `corrections` is 0 for those who don't see ajustements
  # (TimesheetPolicy#show_corrections?).
  def timesheet_total_cards(timesheet, show_corrections:)
    weeks = timesheet.payroll_weeks
    corrections = timesheet.corrections_hours
    pickers = TIMESHEET_CATEGORY_LABELS.map { |key, label| [ key, label, ->(hours) { hours.by_category.fetch(key) } ] }
    pickers << [ :total, "Total", ->(hours) { hours.total } ]
    pickers.map do |key, label, pick|
      TotalCard.new(key: key, label: label, hours: pick.call(timesheet.hours), weeks: weeks.map(&pick),
                    corrections: show_corrections ? pick.call(corrections) : 0.0)
    end
  end

  # « (dont +1,5 ajust.) »: the ajustements in a week 1 figure.
  def timesheet_corrections_share(hours)
    "(dont #{timesheet_signed_hours(hours)} ajust.)"
  end

  # One cell of « Feuilles de temps »: the hours (blank for 0), and when
  # they include ajustements (week 1), a « ± » whose title says how much.
  def timesheet_payroll_cell(hours, corrections = 0.0)
    return "" if hours.zero? && corrections.zero?

    mark = unless corrections.zero?
      share = "dont #{timesheet_signed_hours(corrections)} ajust."
      safe_join([ tag.span("±", class: "timesheet-period__adj", title: share, aria: { hidden: true }),
                  tag.span(" (#{share})", class: "visually-hidden") ])
    end
    hhmm = tag.span(timesheet_hhmm(hours), class: "ts-hhmm") if timesheet_hhmm? && !hours.zero?
    safe_join([ timesheet_decimal_hours(hours), mark, hhmm ].compact)
  end

  # ---------------------------------------------------------------------
  # The day panel (timesheets/_day_panel)
  # ---------------------------------------------------------------------

  # A pay category in a day's mix, short.
  TIMESHEET_MIX_LABELS = {
    admin: "Admin",
    ceg: "CEG",
    comptoir: "Comptoir",
    entrainement_prive: "Privé",
    semi_prive: "Semi",
    services_speciaux: "Spéciaux"
  }.freeze

  # « Privé 2 · Semi 1 »: a day's pay categories with hours, in order.
  def timesheet_day_mix(hours)
    hours.by_category.reject { |_key, value| value.zero? }
         .map { |key, value| "#{TIMESHEET_MIX_LABELS.fetch(key)} #{timesheet_decimal_hours(value)}" }.join(" · ")
  end

  # « Mardi 5 janvier »: a day panel's title.
  def timesheet_day_title(date)
    l(date, format: "%A %-d %B").upcase_first
  end

  # Ids the Turbo Streams replace in a day's grid row and its panel: the
  # date cell's marks (séances, ✎), and the panel's total and mix.
  def timesheet_marks_id(date)
    "ts-marks-#{date.iso8601}"
  end

  def timesheet_day_summary_id(date)
    "ts-day-summary-#{date.iso8601}"
  end

  # ---------------------------------------------------------------------
  # « Journal des modifications » (timesheets/_log), as a feed
  # ---------------------------------------------------------------------

  # Each kind's tag: its label and its tone (.ts-log--<tone>).
  TIMESHEET_LOG_TAGS = {
    "hours" => [ "Heures", "hours" ],
    "note_added" => [ "Note", "note" ],
    "note_edited" => [ "Note", "note" ],
    "note_deleted" => [ "Note", "note" ],
    "status" => [ "Statut", "status" ],
    "correction_added" => [ "Ajustement", "adjust" ],
    "correction_removed" => [ "Ajustement", "adjust" ],
    "automatic_correction_changed" => [ "Ajustement auto.", "adjust" ]
  }.merge(TimesheetLogEntry::TRANSMITTED_KINDS.index_with { [ "Après transmission", "warning" ] }).freeze

  # The entries (newest first) grouped by the day the change was made:
  # [[« Aujourd'hui », entries], [« Hier », entries], [« Lundi 4 janvier », entries]].
  def timesheet_log_days(entries, today: Date.current)
    entries.group_by { |entry| entry.created_at.in_time_zone.to_date }.map do |date, list|
      heading = if date == today then "Aujourd'hui"
      elsif date == today - 1 then "Hier"
      else
        l(date, format: date.year == today.year ? "%A %-d %B" : "%A %-d %B %Y").upcase_first
      end
      [ heading, list ]
    end
  end

  def timesheet_log_tag(entry)
    TIMESHEET_LOG_TAGS.fetch(entry.kind, [ "Modification", "status" ])
  end

  # The day an entry is about: « mar. 05/01 », « pour le jeu. 10/12/2026 »
  # (an ajustement's day worked), or nil (a status change).
  def timesheet_log_about(entry)
    return unless entry.day
    return "pour le #{timesheet_day_worked(entry.day)}" if entry.correction?

    "#{timesheet_weekday(entry.day)} #{timesheet_short_date(entry.day)}"
  end

  # The change itself: « Admin 0 h → 2 h » (the old hours struck),
  # « Ent. privé, Présent +1 h », « Note modifiée », or the status badges.
  def timesheet_log_what(entry)
    case entry.kind
    when "hours", "transmitted_change"
      safe_join([ tag.span(timesheet_log_column(entry), class: "ts-log__col"),
                  tag.del("#{timesheet_decimal_hours(entry.before.to_d)} h", class: "ts-log__before"),
                  tag.span("→", class: "ts-log__arrow", aria: { hidden: true }),
                  tag.strong("#{timesheet_decimal_hours(entry.after.to_d)} h") ], " ")
    when "note_added" then "Note ajoutée"
    when "note_edited" then "Note modifiée"
    when "note_deleted" then "Note supprimée"
    when "status"
      safe_join([ timesheet_status_tag(entry.before), tag.span("→", class: "ts-log__arrow", aria: { hidden: true }),
                  timesheet_status_tag(entry.after) ], " ")
    when "automatic_correction_changed" then timesheet_log_automatic_what(entry)
    else
      return entry.kind unless entry.correction?

      removed = entry.kind.end_with?("removed")
      hours = "#{timesheet_signed_hours(entry.after || entry.before)} h"
      safe_join([ tag.span(timesheet_log_column(entry), class: "ts-log__col"),
                  removed ? tag.del(hours, class: "ts-log__hours") : tag.span(hours, class: "ts-log__hours"),
                  (tag.span("supprimé", class: "ts-log__removed") if removed) ].compact, " ")
    end
  end

  # Why, on its own line: a reason after « Raison », an ajustement's note, a
  # note's text (the old text struck when edited or deleted), or nil.
  def timesheet_log_why(entry)
    case entry.kind
    when "note_added" then entry.after
    when "note_edited" then safe_join([ tag.del(entry.before, class: "ts-log__before"), tag.br, entry.after ])
    when "note_deleted" then tag.del(entry.before, class: "ts-log__before")
    when *TimesheetLogEntry::TRANSMITTED_KINDS
      safe_join([ tag.span("Raison", class: "ts-log__why-label"), " ", entry.reason ])
    when "correction_added", "correction_removed", "automatic_correction_changed" then entry.reason.presence
    end
  end

  # Who made it: their name, or « Automatique » (the app itself).
  def timesheet_log_author(entry)
    entry.author&.full_name || "Automatique"
  end

  private

  # An automatic correction made (« +1 h »), changed (« +1 h → +0,5 h ») or
  # dropped (« +1 h » struck, « retiré »), after its column.
  def timesheet_log_automatic_what(entry)
    before = entry.before.to_d
    after = entry.after.to_d
    change = if before.zero? then [ tag.span("#{timesheet_signed_hours(after)} h", class: "ts-log__hours") ]
    elsif after.zero? then [ tag.del("#{timesheet_signed_hours(before)} h", class: "ts-log__hours"), tag.span("retiré", class: "ts-log__removed") ]
    else
      [ tag.del("#{timesheet_signed_hours(before)} h", class: "ts-log__before"), tag.span("→", class: "ts-log__arrow", aria: { hidden: true }),
        tag.span("#{timesheet_signed_hours(after)} h", class: "ts-log__hours") ]
    end
    safe_join([ tag.span(timesheet_log_column(entry), class: "ts-log__col"), *change ], " ")
  end

  def timesheet_log_column(entry)
    TIMESHEET_COLUMN_LABELS.fetch(entry.column.to_s.to_sym, entry.column.to_s)
  end

  def timesheet_status_tag(status)
    tag.span(timesheet_status_label(status), class: [ "badge", TIMESHEET_STATUS_BADGES.fetch(status.to_s, "badge--neutral") ])
  end
end
