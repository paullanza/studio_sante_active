# An hours correction (« correction d'heures », GLOSSARY.md, ADR 0004): hours
# added to or taken off the timesheet where they are paid, for a day worked
# in an earlier pay period, instead of changing that earlier timesheet. It
# holds:
# - the column it adds to (any of Timesheet::COLUMNS; who may use a computed
#   one is TimesheetCorrectionPolicy's call);
# - signed hours, at most two decimals (« 1,5 », « -0,25 »), never 0;
# - the day worked (`worked_on`), before the timesheet's period;
# - a required note saying why;
# - its author, or, for an automatic correction (« Automatique », ADR 0004,
#   Timesheet.correct_late_changes!), none: instead, the Transmise timesheet
#   whose hours it makes up for (`transmitted_timesheet`) and the séance or
#   consultation that caused it (`source`, nil once that is deleted).
#
# An admin's removal of an automatic correction only marks it removed
# (`removed_at`): it no longer counts on the timesheet, but still counts as
# made for its Transmise timesheet, so the next change there doesn't bring it
# back.
#
# They count in the timesheet's period total and its pay category totals,
# and in week 1 of the payroll CSV (Timesheet#payroll_weeks).
#
# Added and removed through #add and #remove, which log a change made on
# someone else's timesheet (TimesheetLogEntry). On a Transmise timesheet only
# a super admin's change does either (TimesheetPolicy#change_transmitted?),
# with a `reason`, logged and shown at the top of the timesheet whoever owns it.
class TimesheetCorrection < ApplicationRecord
  NOTE_MAX_LENGTH = 1000
  # Enough for a whole missed week in one correction.
  MAX_HOURS = 100
  # After a comma became a point: « 2 », « -1.5 », « +0.25 », « .5 ».
  HOURS_FORMAT = /\A[+-]?(\d+(\.\d{1,2})?|\.\d{1,2})\z/

  belongs_to :timesheet
  belongs_to :author, class_name: "User", optional: true
  belongs_to :transmitted_timesheet, class_name: "Timesheet", optional: true
  belongs_to :source, polymorphic: true, optional: true

  # The reason for a super admin's change to a Transmise timesheet (#add,
  # #remove): logged, not stored on the correction.
  attribute :reason, :string

  # Oldest day worked first, then in the order they were added.
  scope :chronological, -> { order(:worked_on, :created_at, :id) }
  # Not removed by an admin: those count on the timesheet.
  scope :kept, -> { where(removed_at: nil) }

  normalizes :note, with: ->(note) { note.strip }

  validates :column, inclusion: { in: Timesheet::COLUMNS.map(&:to_s) }
  validates :worked_on, presence: true
  validates :note, presence: true, length: { maximum: NOTE_MAX_LENGTH }
  validates :hours, presence: true
  # A correction by hand has its author; an automatic one has none.
  validates :author, presence: true, unless: :automatic?
  validate :hours_typed_as_signed_hours
  validate :worked_on_before_the_period

  # Accepts « 1,5 » as well as « 1.5 ».
  def hours=(value)
    super(value.is_a?(String) ? value.strip.tr(",", ".") : value)
  end

  # Made by the app for a late change to a Transmise timesheet (ADR 0004).
  def automatic?
    transmitted_timesheet_id.present?
  end

  def computed_column?
    Timesheet::COMPUTED_COLUMNS.include?(column.to_s.to_sym)
  end

  # Saves it `by` its author. Logged when the timesheet is someone else's;
  # on a Transmise timesheet it needs a `reason` and is always logged, as a
  # super admin's change. Returns whether it saved.
  def add(by:, reason: nil)
    self.reason = reason
    transaction do
      timesheet.lock!
      transmitted = timesheet.transmise?
      next false unless reason_given?(transmitted) && save

      log!(transmitted ? :transmitted_correction_added : :correction_added, by: by, after: hours)
      true
    end
  end

  # Deletes it, with the same rules as #add. An automatic correction is only
  # marked removed (see the top of this file), and its removal is logged
  # whoever owns the timesheet. Returns whether it was removed.
  def remove(by:, reason: nil)
    self.reason = reason
    transaction do
      timesheet.lock!
      transmitted = timesheet.transmise?
      next false unless reason_given?(transmitted)

      automatic? ? update!(removed_at: Time.current) : destroy!
      log!(removal_kind(transmitted), by: by, before: hours)
      true
    end
  end

  private

  def removal_kind(transmitted)
    return :transmitted_correction_removed if transmitted

    automatic? ? :automatic_correction_removed : :correction_removed
  end

  def reason_given?(transmitted)
    errors.clear
    return true unless transmitted

    errors.add(:reason, :blank) if reason.to_s.strip.blank?
    errors.add(:reason, :too_long, count: TimesheetLogEntry::REASON_MAX_LENGTH) if reason.to_s.strip.length > TimesheetLogEntry::REASON_MAX_LENGTH
    errors.none?
  end

  # A correction's log line keeps what it was: the day worked, the column and
  # the signed hours, with the note as its `reason`; on a Transmise timesheet,
  # the super admin's reason instead (the note stays on the correction).
  def log!(kind, by:, before: nil, after: nil)
    attributes = { timesheet: timesheet, by: by, kind: kind, day: worked_on, column: column,
                   before: before&.to_d&.to_s("F"), after: after&.to_d&.to_s("F") }
    if kind.to_s.start_with?("transmitted_")
      TimesheetLogEntry.record_transmitted!(**attributes, reason: reason.to_s.strip)
    elsif kind == :automatic_correction_removed
      TimesheetLogEntry.create!(timesheet: timesheet, author: by, kind: kind.to_s, day: worked_on, column: column,
                                before: attributes[:before], reason: note)
    else
      TimesheetLogEntry.record!(**attributes, reason: note)
    end
  end

  def hours_typed_as_signed_hours
    raw = hours_before_type_cast
    return if raw.blank?

    if raw.is_a?(String) && !raw.match?(HOURS_FORMAT)
      return errors.add(:hours, "doivent être un nombre d'heures avec au plus deux décimales (ex. 1,25 ou -0,5)")
    end

    value = BigDecimal(raw.to_s)
    if value.zero?
      errors.add(:hours, "ne peuvent pas être 0")
    elsif value.abs > MAX_HOURS
      errors.add(:hours, "ne peuvent pas dépasser #{MAX_HOURS} h")
    end
  end

  def worked_on_before_the_period
    return if worked_on.blank? || timesheet.nil?
    return if worked_on < timesheet.starts_on

    errors.add(:worked_on, "doit être avant la période de cette feuille de temps (avant le #{I18n.l(timesheet.starts_on)})")
  end
end
