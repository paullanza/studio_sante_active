# One line of a timesheet's log (« journal », Timesheet project): a change
# someone made to another person's timesheet, with what it was before and
# after, who made it and when. The owner's own changes aren't logged
# (TimesheetLogEntry.record! skips them). Shown on the timesheet, newest first.
#
# Kinds so far:
# - hours: one day's entered hours in one column (`day`, `column`, and the
#   hours `before` and `after` as decimals, « 0 » for an empty cell);
# - note_added, note_edited, note_deleted: a day note (`day`, and its text
#   `before` and `after`).
# - status: a status change (Timesheet::TRANSITIONS), the status `before`
#   and `after`, by an admin or by the app itself (no `author`: « Automatique »).
#   Logged whoever made it, the owner included.
class TimesheetLogEntry < ApplicationRecord
  KINDS = %w[hours note_added note_edited note_deleted status].freeze

  belongs_to :timesheet
  belongs_to :author, class_name: "User", optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :column, inclusion: { in: Timesheet::ENTERED_COLUMNS.map(&:to_s) }, if: -> { kind == "hours" }
  validates :before, :after, inclusion: { in: Timesheet::STATUS_LABELS.keys }, if: -> { kind == "status" }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # Logs a change `by` someone to `timesheet`, unless they own it. Returns the
  # entry, or nil when nothing was logged.
  def self.record!(timesheet:, by:, kind:, day: nil, column: nil, before: nil, after: nil)
    return if by.nil? || by.id == timesheet.user_id

    create!(timesheet: timesheet, author: by, kind: kind.to_s, day: day, column: column&.to_s,
            before: before&.to_s, after: after&.to_s)
  end

  # Logs a status change `by` an admin, or by the app when `by` is nil.
  def self.record_status!(timesheet:, by:, from:, to:)
    create!(timesheet: timesheet, author: by, kind: "status", before: from.to_s, after: to.to_s)
  end
end
