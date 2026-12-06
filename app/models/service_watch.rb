# The active services a dashboard follows, each with the flags that say it
# needs attention (GLOSSARY.md « Flags »), soonest end date first, so services
# past their end date but still active come first. A plain object, not stored:
# a fixed number of queries whatever the number of services.
#
#   watch = ServiceWatch.for_user(current_user)
#   watch.lines              # every line
#   watch.lines("retard")    # only the lines the « En retard » tile keeps
#   watch.count("retard")
#   ServiceWatch.for_team.counts_by_trainer   # the team cards
class ServiceWatch
  ENDING_WITHIN_DAYS = 30
  # Séances used trailing time elapsed by this many points: ProgressHelper's yellow.
  BEHIND_POINTS = FliipService::BEHIND_PACE_POINTS
  QUIET_AFTER_DAYS = 14
  LOW_REMAINING = 2
  # The studio-wide count under the team cards.
  UNATTENDED_AFTER_DAYS = 30

  FLAGS = %i[ended ending behind quiet low used_up].freeze

  # What each count tile keeps (?filtre=), by the flags it matches.
  FILTERS = {
    "termines" => %i[ended],
    "retard" => %i[behind],
    "fin" => %i[ending],
    "silence" => %i[quiet],
    "epuises" => %i[low used_up]
  }.freeze

  # One active service and what the dashboard shows of it. Its client isn't
  # loaded: preload it for the lines on screen (ServiceWatch.preload_clients). The percentages are
  # nil without dates or a set allocation, remaining is nil until the
  # allocation is set. trainer_ids: the staff with a séance or an adjustment on it.
  Line = Data.define(:service, :trainer_ids, :time_percent, :used_percent, :remaining, :days_left,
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

  # Loads the clients of the lines shown, in one query.
  def self.preload_clients(lines)
    ActiveRecord::Associations::Preloader.new(records: lines.map(&:service), associations: :fliip_user).call
    lines
  end

  # Every service any staff member works on: the team's.
  def self.for_team(today: Date.current)
    new(FliipService.where(id: Session.select(:fliip_service_id))
                    .or(FliipService.where(id: ServiceUsageAdjustment.select(:fliip_service_id))), today: today)
  end

  # Active services that allow séances where nobody has logged one for
  # UNATTENDED_AFTER_DAYS, across the whole studio.
  def self.unattended_count(today: Date.current)
    since = (today - UNATTENDED_AFTER_DAYS).beginning_of_day
    FliipService.active.present_in_fliip
                .joins(:service_definition).where("service_definitions.paid_sessions > 0")
                .where.not(id: Session.where(occurred_at: since..).select(:fliip_service_id))
                .count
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

  # { user id => { services:, behind:, ending:, quiet: } } over the lines each
  # staff member works on (the team cards' figures).
  def counts_by_trainer
    @counts_by_trainer ||= by_trainer.transform_values do |lines|
      { services: lines.size,
        behind: lines.count { |l| l.flagged?(:behind) },
        ending: lines.count { |l| l.flagged?(:ending) },
        quiet: lines.count { |l| l.flagged?(:quiet) } }
    end
  end

  # A staff member's services split by the first that applies: behind,
  # ending (or ended), quiet, else on time. The parts add up to their services.
  def health_of(user_id)
    lines = by_trainer.fetch(user_id, [])
    health = { behind: 0, ending: 0, quiet: 0, ok: 0 }
    lines.each do |line|
      key = if line.flagged?(:behind) then :behind
      elsif line.flagged?(:ending, :ended) then :ending
      elsif line.flagged?(:quiet) then :quiet
      else :ok
      end
      health[key] += 1
    end
    health
  end

  private

  def by_trainer
    @by_trainer ||= all_lines.each_with_object(Hash.new { |h, k| h[k] = [] }) do |line, acc|
      line.trainer_ids.each { |id| acc[id] << line }
    end
  end

  def all_lines
    @all_lines ||= begin
      services = @services.active.present_in_fliip.includes(:service_definition).to_a
      FliipService.preload_usage(services)
      ids = services.map(&:id)
      last = Session.where(fliip_service_id: ids, occurred_at: ..Time.current)
                    .group(:fliip_service_id).maximum(:occurred_at)
      trainers = trainer_ids_by_service(ids)
      services.map { |service| line_for(service, last[service.id], trainers[service.id]) }
              .sort_by { |line| [ line.service.expire_date ? 0 : 1, line.service.expire_date || Date.new, line.service.id ] }
    end
  end

  # { service id => [user ids] }: who has a séance or an adjustment on each.
  def trainer_ids_by_service(ids)
    pairs = Session.where(fliip_service_id: ids).distinct.pluck(:fliip_service_id, :user_id) +
            ServiceUsageAdjustment.where(fliip_service_id: ids).distinct.pluck(:fliip_service_id, :user_id)
    pairs.uniq.group_by(&:first).transform_values { |list| list.map(&:last) }
  end

  def line_for(service, last_session_at, trainer_ids)
    set = !service.allocation_to_define? && service.paid_allowed_total.positive?
    line = Line.new(
      service: service,
      trainer_ids: trainer_ids || [],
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
