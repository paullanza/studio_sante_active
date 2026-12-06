# The active services a dashboard follows, each with the flags that say it
# needs attention (GLOSSARY.md « Flags »), soonest end date first, so services
# past their end date but still active come first. A plain object, not stored:
# a fixed number of queries whatever the number of services.
#
#   watch = ServiceWatch.for_user(current_user)
#   watch.lines              # every line
#   watch.lines("retard")    # only the lines the « En retard » tile keeps
#   watch.count("retard")
class ServiceWatch
  ENDING_WITHIN_DAYS = 30
  # Séances used trailing time elapsed by this many points: ProgressHelper's yellow.
  BEHIND_POINTS = 15
  QUIET_AFTER_DAYS = 14
  LOW_REMAINING = 2

  FLAGS = %i[ended ending behind quiet low used_up].freeze

  # What each count tile keeps (?filtre=), by the flags it matches.
  FILTERS = {
    "termines" => %i[ended],
    "retard" => %i[behind],
    "fin" => %i[ending],
    "silence" => %i[quiet],
    "epuises" => %i[low used_up]
  }.freeze

  # One active service and what the dashboard shows of it. The percentages are
  # nil without dates or a set allocation, remaining is nil until the
  # allocation is set.
  Line = Data.define(:service, :time_percent, :used_percent, :remaining, :days_left,
                     :last_session_at, :flags) do
    def flagged?(*any) = flags.intersect?(any)

    # Séances a week still needed to use the rest by the end date; nil once
    # nothing is left or the end date has passed.
    def needed_per_week
      return nil if remaining.to_f.zero? || days_left.to_i.zero?

      (remaining / [ days_left / 7.0, 1 ].max).round(1)
    end
  end

  def self.for_user(user, today: Date.current)
    new(FliipService.worked_on_by(user), today: today)
  end

  # A filter key from the URL, or nil when it isn't one.
  def self.filter_key(param)
    param.to_s if FILTERS.key?(param.to_s)
  end

  attr_reader :today

  # services: a FliipService relation; only its active services still in Fliip are watched.
  def initialize(services, today: Date.current)
    @services = services
    @today = today
  end

  def lines(filter = nil)
    return all_lines unless FILTERS.key?(filter)

    all_lines.select { |line| line.flagged?(*FILTERS[filter]) }
  end

  def count(filter = nil)
    lines(filter).size
  end

  private

  def all_lines
    @all_lines ||= begin
      services = @services.active.present_in_fliip.includes(:fliip_user, :service_definition).to_a
      FliipService.preload_usage(services)
      last = Session.where(fliip_service_id: services.map(&:id), occurred_at: ..Time.current)
                    .group(:fliip_service_id).maximum(:occurred_at)
      services.map { |service| line_for(service, last[service.id]) }
              .sort_by { |line| [ line.service.expire_date ? 0 : 1, line.service.expire_date || Date.new, line.service.id ] }
    end
  end

  def line_for(service, last_session_at)
    set = !service.allocation_to_define? && service.paid_allowed_total.positive?
    line = Line.new(
      service: service,
      time_percent: service.time_progress_percent(today: today),
      used_percent: (service.paid_progress_percent if set),
      remaining: (service.remaining_paid_sessions if set),
      days_left: service.days_left(today),
      last_session_at: last_session_at,
      flags: []
    )
    line.with(flags: flags_for(line))
  end

  def flags_for(line)
    expire = line.service.expire_date
    flags = []
    flags << :ended if expire && expire < today
    flags << :ending if expire && expire >= today && line.days_left <= ENDING_WITHIN_DAYS
    flags << :behind if line.time_percent && line.used_percent && line.time_percent - line.used_percent >= BEHIND_POINTS
    flags << :quiet if quiet?(line)
    if line.remaining && line.remaining <= LOW_REMAINING
      flags << (line.remaining.zero? ? :used_up : :low)
    end
    flags
  end

  # No séance by anyone for more than QUIET_AFTER_DAYS, counted from the
  # start date while there's none yet, so a new service isn't flagged.
  def quiet?(line)
    since = line.last_session_at&.to_date || line.service.start_date
    since.nil? || (today - since).to_i > QUIET_AFTER_DAYS
  end
end
