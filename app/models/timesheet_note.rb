# A note on one day of a timesheet (« note », Timesheet project « Day notes »).
# A day holds as many as its staff member needs, each with its author and
# when it was written, so explanations never overwrite one another. Who may
# add or delete one, and until when, is TimesheetNotePolicy's call.
class TimesheetNote < ApplicationRecord
  BODY_MAX_LENGTH = 1000

  belongs_to :timesheet
  belongs_to :author, class_name: "User"

  # A day's notes, oldest first.
  scope :chronological, -> { order(:created_at, :id) }

  normalizes :body, with: ->(body) { body.strip }

  validates :day, presence: true
  validates :body, presence: true, length: { maximum: BODY_MAX_LENGTH }
  validate :day_in_timesheet_period

  private

  def day_in_timesheet_period
    return if day.blank? || timesheet.nil?

    errors.add(:day, "doit être dans la période de la feuille de temps") unless timesheet.period.range.cover?(day)
  end
end
