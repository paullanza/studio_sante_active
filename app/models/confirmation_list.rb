# « Confirmations » (admins): what is left to confirm in a pay period, with
# the trainer and name filters. Unconfirmed séances and consultations
# together, grouped by trainer (by name), oldest first in each group. A
# semi-privé group (SemiPriveGroup) is one row (Timesheet::Group) listing all
# its clients, as it counts once on the timesheet: a name that matches one of
# its clients brings the whole group. A plain object, not stored.
class ConfirmationList
  attr_reader :period, :filters

  def initialize(period, filters = {})
    @period = period
    @filters = filters
  end

  # How many rows a trainer has left to confirm in a period, a semi-privé
  # group counting once: the count by their name.
  def self.left_for(user, period)
    sessions = Session.unconfirmed.in_period(period).where(user_id: user.id)
    sessions.where(semi_prive_group_id: nil).count +
      sessions.where.not(semi_prive_group_id: nil).distinct.count(:semi_prive_group_id) +
      Consultation.unconfirmed.in_period(period).where(user_id: user.id).count
  end

  # [[trainer, rows]]: each row a Session, a Timesheet::Group or a
  # Consultation.
  def groups
    @groups ||= rows.group_by { |row| row_trainer(row) }
                    .sort_by { |trainer, _| I18n.transliterate(trainer.full_name.to_s).downcase }
  end

  def empty?
    rows.empty?
  end

  # The séances listed one by one, for their numbers and usage bars.
  def single_sessions
    rows.grep(Session)
  end

  # Unconfirmed séances and consultations left in earlier periods (with the
  # same filters), and the period of the oldest one, for the notice above the
  # list. Nil when there are none.
  def earlier
    before = ...period.starts_on.beginning_of_day
    scopes = [ Session, Consultation ].map { |model| model.unconfirmed.where(occurred_at: before).apply_filters(filters) }
    count = scopes.sum(&:count)
    return if count.zero?

    oldest = scopes.filter_map { |scope| scope.minimum(:occurred_at) }.min
    { count: count, period: PayPeriod.containing(oldest.to_date) }
  end

  private

  def rows
    @rows ||= (session_rows + consultations).sort_by do |row|
      [ row.occurred_at, row.is_a?(Consultation) ? 1 : 0, row.id ]
    end
  end

  def session_rows
    sessions = Session.in_period(period).unconfirmed.apply_filters(filters).with_associations
                      .preload(semi_prive_group: { sessions: %i[user created_by fliip_user fliip_service] }).to_a
    sessions.group_by { |s| s.semi_prive_group_id || [ :seance, s.id ] }.values.map do |list|
      group = list.first.semi_prive_group
      group ? Timesheet::Group.new(sessions: group.sessions.to_a) : list.first
    end
  end

  def consultations
    Consultation.in_period(period).unconfirmed.apply_filters(filters).includes(:user, :created_by, :fliip_user, :fliip_service).to_a
  end

  def row_trainer(row)
    row.is_a?(Timesheet::Group) ? row.first.user : row.user
  end
end
