# The « Feuille de temps » grid (timesheets/show): its column groups and how
# hours read.
module TimesheetsHelper
  # The grid's header: each group with its columns, in Timesheet::COLUMNS
  # order. A group of one column has no sub-label.
  TIMESHEET_GROUPS = [
    [ "Admin", [ [ :admin, nil ] ] ],
    [ "CEG", [ [ :ceg, nil ] ] ],
    [ "Comptoir", [ [ :comptoir, nil ] ] ],
    [ "Entraînement privé", [ [ :dossiers, "Dossiers" ], [ :prive_present, "Présent" ], [ :prive_absent, "Absent" ] ] ],
    [ "Semi-privé", [ [ :semi_present, "Présent" ], [ :semi_absent, "Absent" ] ] ],
    [ "Services spéciaux", [ [ :speciaux_present, "Présent" ], [ :speciaux_absent, "Absent" ] ] ]
  ].freeze

  # Each column with its full label, for the phone cards
  # (« Entraînement privé · Présent »).
  TIMESHEET_COLUMN_LABELS = TIMESHEET_GROUPS.flat_map do |group, columns|
    columns.map { |column, sub| [ column, [ group, sub ].compact.join(" · ") ] }
  end.to_h.freeze

  # Hours French style: 1.5 → « 1,5 », 2.0 → « 2 », 0.25 → « 0,25 ».
  # Zero reads « 0 », or nothing with `blank_zero: true` (a day's cells).
  def timesheet_hours(value, blank_zero: false)
    return "" if blank_zero && value.to_f.zero?

    format_count(value)
  end

  # « dim. 20/12 »
  def timesheet_day_label(date)
    l(date, format: "%a %d/%m")
  end

  # PROTOTYPE: the spreadsheet's Total row, by pay category.
  TIMESHEET_CATEGORY_TOTALS = [
    [ "Admin", %i[admin] ],
    [ "CEG", %i[ceg] ],
    [ "Comptoir", %i[comptoir] ],
    [ "Ent. privé", %i[dossiers prive_present prive_absent] ],
    [ "Semi-privé", %i[semi_present semi_absent] ],
    [ "Serv. spéciaux", %i[speciaux_present speciaux_absent] ]
  ].freeze

  # [[label, hours], …] for one Timesheet::Hours, the total last.
  def timesheet_category_totals(hours)
    TIMESHEET_CATEGORY_TOTALS.map { |label, columns| [ label, columns.sum { |c| hours[c] } ] } + [ [ "Total", hours.total ] ]
  end

  # PROTOTYPE: « Ent. privé », « Semi-privé »… for a séance's column.
  def timesheet_item_category(session, show_to_define:)
    short = { "entrainement_prive" => "Privé", "semi_prive" => "Semi-privé", "services_speciaux" => "Spéciaux" }
    short[session.fliip_service.service_definition&.pay_category] || (show_to_define ? "À définir" : "Privé")
  end

  # PROTOTYPE: « mer. » / « mercredi »
  def timesheet_weekday(date, long: false)
    l(date, format: long ? "%A" : "%a")
  end
end
