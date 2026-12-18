# A note on one day of a timesheet (« note », Timesheet project « Day notes »).
# A day holds as many as its staff member needs, each with its author and
# when it was written, so explanations never overwrite one another. An edited
# note also keeps who last edited it and when. Who may add, edit or delete
# one, and until when, is TimesheetNotePolicy's call.
class TimesheetNote < ApplicationRecord
  BODY_MAX_LENGTH = 1000

  belongs_to :timesheet
  belongs_to :author, class_name: "User"
  # Who last edited the note; nil until its first edit.
  belongs_to :editor, class_name: "User", optional: true

  # A day's notes, oldest first.
  scope :chronological, -> { order(:created_at, :id) }

  normalizes :body, with: ->(body) { body.strip }

  validates :day, presence: true
  validates :body, presence: true, length: { maximum: BODY_MAX_LENGTH }
  validate :day_in_timesheet_period

  # Saves a new body. Marks the note edited, by `by` now, only when the text
  # actually changed (spaces around it don't count).
  def revise(body, by:)
    self.body = body
    if body_changed?
      self.editor = by
      self.edited_at = Time.current
    end
    save
  end

  def edited?
    edited_at.present?
  end

  private

  def day_in_timesheet_period
    return if day.blank? || timesheet.nil?

    errors.add(:day, "doit être dans la période de la feuille de temps") unless timesheet.period.range.cover?(day)
  end
end
