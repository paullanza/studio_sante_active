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
# - correction_added, correction_removed: an hours correction
#   (TimesheetCorrection) on someone else's timesheet: the day worked (`day`,
#   before the period), its `column`, its signed hours (`after` when added,
#   `before` when removed) and its note (`reason`).
# - automatic_correction_changed: the app made, changed or dropped an
#   automatic hours correction (ENG-229) on the timesheet that pays it: the
#   day worked (`day`), its `column`, its signed hours `before` and `after`
#   (« 0 » before when just made, after when gone) and its note (`reason`).
#   No `author`: « Automatique ». Logged whoever owns the timesheet.
# - transmitted_correction_added, transmitted_correction_removed: the same, by
#   a super admin on a Transmise timesheet, with their required `reason`.
#   Logged whoever owns the timesheet, and shown at the top of it with the
#   transmitted changes.
class TimesheetLogEntry < ApplicationRecord
  KINDS = %w[hours note_added note_edited note_deleted status transmitted_change
             correction_added correction_removed automatic_correction_changed
             transmitted_correction_added transmitted_correction_removed].freeze
  # A super admin's changes to a Transmise timesheet (ADR 0004).
  TRANSMITTED_KINDS = %w[transmitted_change transmitted_correction_added transmitted_correction_removed].freeze
  CORRECTION_KINDS = %w[correction_added correction_removed automatic_correction_changed
                        transmitted_correction_added transmitted_correction_removed].freeze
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
  with_options if: -> { CORRECTION_KINDS.include?(kind) } do
    validates :column, inclusion: { in: Timesheet::COLUMNS.map(&:to_s) }
    validates :day, presence: true
  end
  with_options if: -> { TRANSMITTED_KINDS.include?(kind) && kind != "transmitted_change" } do
    validates :author, presence: true
    validates :reason, presence: true, length: { maximum: REASON_MAX_LENGTH }
  end

  normalizes :reason, with: ->(reason) { reason.strip }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :transmitted_changes, -> { where(kind: TRANSMITTED_KINDS) }

  # Logs a change `by` someone to `timesheet`, unless they own it. Returns the
  # entry, or nil when nothing was logged.
  def self.record!(timesheet:, by:, kind:, day: nil, column: nil, before: nil, after: nil, reason: nil)
    return if by.nil? || by.id == timesheet.user_id

    create!(timesheet: timesheet, author: by, kind: kind.to_s, day: day, column: column&.to_s,
            before: before&.to_s, after: after&.to_s, reason: reason)
  end

  # Logs a super admin's change to a Transmise timesheet (`by`, with a
  # `reason`), whoever owns it.
  def self.record_transmitted!(timesheet:, by:, kind:, reason:, day: nil, column: nil, before: nil, after: nil)
    create!(timesheet: timesheet, author: by, kind: kind.to_s, day: day, column: column&.to_s,
            before: before&.to_s, after: after&.to_s, reason: reason)
  end

  def correction?
    CORRECTION_KINDS.include?(kind)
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
