# Automatic hours corrections (ADR 0004) for a model whose rows count in
# timesheets' computed hours (Session, Consultation): after one is logged,
# changed in a way that moves its hours, or deleted, Timesheet
# .correct_late_changes! makes up any difference on a Transmise timesheet.
#
# The including model lists the attributes that move hours in
# HOURS_ATTRIBUTES. Each touched staff member and day, before and after the
# change, is checked: a séance moved to another trainer or day corrects both.
#
# Runs inline, after commit: only a change whose day is in a Transmise
# timesheet goes past one small lookup. A failure is reported and logged, not
# raised, since the séance itself is already saved; the next change on that
# day makes up for it, as the calculation only adds what isn't corrected yet.
module CorrectsTransmittedHours
  extend ActiveSupport::Concern

  included do
    after_commit :correct_transmitted_hours, on: %i[create update destroy]
  end

  private

  def correct_transmitted_hours
    event = transmitted_hours_event
    return unless event

    Timesheet.correct_late_changes!(transmitted_hours_touched(event), source: transmitted_hours_source, event: event)
  rescue StandardError => e
    Rails.logger.error("Automatic hours correction failed for #{self.class.name} ##{id}: #{e.class}: #{e.message}")
    Rails.error.report(e, handled: true, context: { model: self.class.name, id: id })
  end

  # What the corrections link to (Timesheet::LateSource): this record. A
  # model may name something else (a séance in a semi-privé names its group).
  def transmitted_hours_source
    Timesheet::LateSource.new(type: self.class.name, id: id)
  end

  # :created, :updated (only when an attribute that moves hours changed) or
  # :destroyed; nil when nothing moved.
  def transmitted_hours_event
    if destroyed? then :destroyed
    elsif previously_new_record? then :created
    elsif (saved_changes.keys & self.class::HOURS_ATTRIBUTES).any? then :updated
    end
  end

  # [user_id, date] before and after the change.
  def transmitted_hours_touched(event)
    now = [ user_id, occurred_at&.to_date ]
    return [ now ] unless event == :updated

    before = [ attribute_previously_was(:user_id), attribute_previously_was(:occurred_at)&.in_time_zone&.to_date ]
    [ before, now ]
  end
end
