# A calendar month, first to last day (« Personnel » shows its figures by
# month). A plain value object, not stored. Like PayPeriod it answers
# starts_on and ends_on, so StaffOverview takes either.
class CalendarMonth
  MONTHS = %w[janvier février mars avril mai juin juillet août septembre octobre novembre décembre].freeze

  attr_reader :starts_on

  def self.containing(date)
    new(date.to_date.beginning_of_month)
  end

  def self.current(today: Date.current)
    containing(today)
  end

  # The last month that can be picked: next month, for its upcoming renewals.
  def self.latest(today: Date.current)
    current(today: today).next
  end

  # From a `?mois=2026-12` param. Bad or missing input gives the current
  # month; a month past next month gives next month.
  def self.from_param(value, today: Date.current)
    match = /\A(\d{4})-(\d{2})\z/.match(value.to_s)
    month = match && Date.valid_date?(match[1].to_i, match[2].to_i, 1) ? new(Date.new(match[1].to_i, match[2].to_i, 1)) : current(today: today)
    [ month, latest(today: today) ].min_by(&:starts_on)
  end

  def initialize(starts_on)
    @starts_on = starts_on
  end

  def ends_on
    starts_on.end_of_month
  end

  def range
    starts_on..ends_on
  end

  def previous
    self.class.new(starts_on.prev_month)
  end

  def next
    self.class.new(starts_on.next_month)
  end

  def to_param
    starts_on.strftime("%Y-%m")
  end

  # « décembre 2026 ».
  def label
    "#{MONTHS[starts_on.month - 1]} #{starts_on.year}"
  end

  def ==(other)
    other.is_a?(CalendarMonth) && other.starts_on == starts_on
  end
  alias eql? ==

  def hash
    starts_on.hash
  end
end
