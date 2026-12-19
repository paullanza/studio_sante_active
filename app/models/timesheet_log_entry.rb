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
# - transmitted_change: a super admin's change to a Transmise timesheet
#   (Timesheet#change_transmitted, ADR 0004): one day's hours in one column,
#   entered or computed (`day`, `column`, the hours `before` and `after`), and
#   the required `reason`. Logged whoever owns the timesheet, and shown as a
#   message at the top of it (.transmitted_changes).
class TimesheetLogEntry < ApplicationRecord
  KINDS = %w[hours note_added note_edited note_deleted status transmitted_change].freeze
  REASON_MAX_LENGTH = 1000

  belongs_to :timesheet
  belongs_to :author, class_name: "User", optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :column, inclusion: { in: Timesheet::ENTERED_COLUMNS.map(&:to_s) }, if: -> { kind == "hours" }
  validates :before, :after, inclusion: { in: Timesheet::STATUS_LABELS.keys }, if: -> { kind == "status" }
  with_options if: -> { kind == "transmitted_change" } do
    validates :column, inclusion: { in: Timesheet::COLUMNS.map(&:to_s) }
    validates :day, :author, presence: true
    validates :reason, presence: true, length: { maximum: REASON_MAX_LENGTH }
    validate :day_in_timesheet_period
  end

  normalizes :reason, with: ->(reason) { reason.strip }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :transmitted_changes, -> { where(kind: "transmitted_change") }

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

  private

  def day_in_timesheet_period
    return if day.blank? || timesheet.nil?

    errors.add(:day, "doit être dans la période de la feuille de temps") unless timesheet.period.range.cover?(day)
  end
end
