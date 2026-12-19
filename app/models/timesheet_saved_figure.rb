# A saved figure (ADR 0004): one day's computed hours in one computed column
# of a Transmise timesheet, copied when it became Transmise
# (Timesheet#transmit!). From then on the timesheet shows these, not the
# séances as they are now; automatic corrections (ENG-229) compare the
# séances against them. A cell with no hours has no row.
class TimesheetSavedFigure < ApplicationRecord
  belongs_to :timesheet

  validates :column, inclusion: { in: Timesheet::COMPUTED_COLUMNS.map(&:to_s) }
  validates :worked_on, presence: true, uniqueness: { scope: %i[timesheet_id column] }
  validates :hours, presence: true
end
