# The short label for a record's `duration` in hours (Session, Consultation).
module DurationLabel
  # « 1 h », « 30 min », « 1 h 30 ».
  def duration_short
    hours, minutes = (duration.to_f * 60).round.divmod(60)
    return "#{minutes} min" if hours.zero?

    minutes.zero? ? "#{hours} h" : "#{hours} h #{minutes}"
  end
end
