# Entered hours (« heures saisies », GLOSSARY.md): the hours a staff member
# types on their timesheet for one day in one entered column (Admin, CEG,
# Comptoir or Dossiers). Non-negative, at most two decimals (« 1,1 » for a
# 66-minute class), typed with a comma or a point, and only for a day of the
# timesheet's period that has happened, today included. A cell with no row
# reads 0; Timesheet#enter_hours deletes the row when the hours go back to 0.
class TimesheetEntry < ApplicationRecord
  belongs_to :timesheet

  # After a comma became a point: « 2 », « 1.5 », « 0.25 », « .5 ».
  HOURS_FORMAT = /\A(\d+(\.\d{1,2})?|\.\d{1,2})\z/
  MAX_HOURS = 24

  validates :column, inclusion: { in: Timesheet::ENTERED_COLUMNS.map(&:to_s) }
  validates :worked_on, presence: true, uniqueness: { scope: %i[timesheet_id column] }
  validates :hours, presence: true
  validate :hours_typed_as_decimal_hours
  validate :worked_on_a_day_that_happened

  # Accepts « 1,5 » as well as « 1.5 ».
  def hours=(value)
    super(value.is_a?(String) ? value.strip.tr(",", ".") : value)
  end

  private

  def hours_typed_as_decimal_hours
    raw = hours_before_type_cast
    return if raw.blank?

    if raw.is_a?(String) && !raw.match?(HOURS_FORMAT)
      errors.add(:hours, "doit être un nombre positif avec au plus deux décimales (ex. 1,25)")
    elsif hours > MAX_HOURS
      errors.add(:hours, "ne peut pas dépasser #{MAX_HOURS} h par jour")
    elsif hours.negative?
      errors.add(:hours, "ne peut pas être négatif")
    end
  end

  def worked_on_a_day_that_happened
    return if worked_on.blank? || timesheet.nil?

    if !timesheet.period.range.cover?(worked_on)
      errors.add(:worked_on, "doit être dans la période de la feuille de temps")
    elsif worked_on > Date.current
      errors.add(:worked_on, "ne peut pas être après aujourd'hui")
    end
  end
end
