require "csv"

# The payroll downloads on « Feuilles de temps » (admins only,
# TimesheetPolicy#download?): one pay period's timesheets, in the period
# page's order, as plain CSV (commas, decimal points) for the payroll
# software. Hours come from Timesheet#payroll_weeks, never recomputed here.
#
# - weekly: two rows per staff member, week 1 then week 2, each with its
#   start and end dates.
# - period: one row per staff member with the period's totals, for a payroll
#   software that takes two-week totals.
#
# Pay categories are Timesheet::PAY_CATEGORIES (Entraînement privé is
# Dossiers + Présent + Absent). Dates are ISO (2026-12-20), hours have two
# decimals (1.50).
class TimesheetPayrollCsv
  CATEGORY_HEADERS = {
    admin: "Admin",
    ceg: "CEG",
    comptoir: "Comptoir",
    entrainement_prive: "Entraînement privé",
    semi_prive: "Semi-privé",
    services_speciaux: "Services spéciaux"
  }.freeze

  KINDS = { weekly: "semaines", period: "periode" }.freeze

  # `timesheets` in the order the rows go in.
  def initialize(period, timesheets)
    @period = period
    @timesheets = timesheets
  end

  def weekly
    rows([ "Nom", "Semaine", "Début", "Fin" ]) do |timesheet|
      timesheet.payroll_weeks.each_with_index.map do |hours, index|
        starts_on = @period.starts_on + (index * 7)
        [ timesheet.user.full_name, index + 1, starts_on.iso8601, (starts_on + 6).iso8601, *figures(hours), timesheet.status_label ]
      end
    end
  end

  def period
    rows([ "Nom", "Début", "Fin" ]) do |timesheet|
      hours = Timesheet::Hours.sum(timesheet.payroll_weeks)
      [ [ timesheet.user.full_name, @period.starts_on.iso8601, @period.ends_on.iso8601, *figures(hours), timesheet.status_label ] ]
    end
  end

  # feuilles-de-temps-semaines-2026-12-20-au-2027-01-02.csv
  def filename(kind)
    "feuilles-de-temps-#{KINDS.fetch(kind)}-#{@period.starts_on.iso8601}-au-#{@period.ends_on.iso8601}.csv"
  end

  private

  def rows(leading_headers)
    CSV.generate do |csv|
      csv << [ *leading_headers, *CATEGORY_HEADERS.values, "Total", "Statut" ]
      @timesheets.each do |timesheet|
        timesheet.totals_only!
        yield(timesheet).each { |row| csv << row }
      end
    end
  end

  def figures(hours)
    by_category = hours.by_category
    [ *CATEGORY_HEADERS.keys.map { |key| decimal(by_category.fetch(key)) }, decimal(hours.total) ]
  end

  def decimal(value)
    rounded = value.to_f.round(2)
    format("%.2f", rounded.zero? ? 0 : rounded) # never « -0.00 »
  end
end
