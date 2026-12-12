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
end
