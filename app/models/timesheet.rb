# A staff member's timesheet (« feuille de temps », GLOSSARY.md) for one pay
# period: 14 days of hours by column, a subtotal per week and a total for the
# period. Stored, one per staff member per period from PayPeriod::FIRST_KEPT,
# so later tickets can hang entered hours, notes and a status on it.
#
# Computed hours (« heures calculées ») come from the staff member's séances
# and consultations as they stand, confirmed or not, each day counted in
# Eastern time:
# - a séance counts its duration in its allocation's pay category, Présent
#   when the client was present, Absent otherwise (Absence and -24h alike);
# - a consultation counts 1 h in Entraînement privé, Présent or Absent by the
#   prospect's presence;
# - a semi-privé group (SemiPriveGroup) counts once, at its duration, in
#   its pay category, Présent or Absent by the group's presence. Semi-privé
#   séances logged one at a time, outside a group (before group booking, or
#   while it is switched off), count one by one like any séance.
# Entered hours (Admin, CEG, Comptoir, Dossiers) are what the staff member
# typed (TimesheetEntry), up to the end of the Sunday after the period.
#
# Status (« statut », GLOSSARY.md), stored, changes only through the
# transitions below, each one logged (TimesheetLogEntry, kind « status »):
# - Ouverte → Fermée: automatic, from Monday 00:00 after the period (#close!);
# - Fermée → Vérifiée: an admin (#verify!);
# - Vérifiée → Fermée, « Rouvrir »: an admin (#reopen!);
# - Fermée or Vérifiée → Transmise: an admin, or automatic from 16:00 on the
#   Tuesday after the period, closing an Ouverte one first (#transmit!).
# Transmise is final. At Transmise the computed hours are saved
# (TimesheetSavedFigure, ADR 0004) and shown from then on. TimesheetStatusJob
# runs the automatic ones every hour (Timesheet.close_due!, .transmit_due!).
# The one exception is a super admin's change (#change_transmitted).
#
# Hours corrections (TimesheetCorrection, ADR 0004) make up for hours missed
# or wrong in an earlier period: they belong to the timesheet where they are
# paid, count in its period total and pay category totals, and go in week 1
# of the payroll CSV (#payroll_weeks). They are not part of any day or week.
#
# Automatic corrections (ADR 0004, .correct_late_changes!): a séance or
# consultation logged, changed or deleted after its timesheet became
# Transmise leaves that timesheet as it was paid; the difference goes on the
# staff member's current timesheet as automatic corrections instead.
class Timesheet < ApplicationRecord
  belongs_to :user
  has_many :entries, class_name: "TimesheetEntry", dependent: :delete_all
  # Day notes (TimesheetNote), several per day.
  has_many :notes, class_name: "TimesheetNote", inverse_of: :timesheet, dependent: :destroy
  # The log (TimesheetLogEntry): changes someone made to another person's
  # timesheet.
  has_many :log_entries, class_name: "TimesheetLogEntry", dependent: :delete_all
  # The computed hours saved when it became Transmise.
  has_many :saved_figures, class_name: "TimesheetSavedFigure", dependent: :delete_all
  # Hours corrections paid on this timesheet.
  has_many :corrections, class_name: "TimesheetCorrection", inverse_of: :timesheet, dependent: :delete_all
  # Once Transmise: the automatic corrections made for it, wherever they are
  # paid (#correct_late_change!). They are pay owed, so the timesheet can't
  # be deleted under them.
  has_many :automatic_corrections_made, class_name: "TimesheetCorrection", foreign_key: :transmitted_timesheet_id,
                                        inverse_of: :transmitted_timesheet, dependent: :restrict_with_exception

  # Ordinals are stored: never renumber. Only the transitions below change
  # it, so the enum's own bang methods are left out.
  enum :status, { ouverte: 0, fermee: 1, verifiee: 2, transmise: 3 }, instance_methods: false, validate: true

  STATUS_LABELS = { "ouverte" => "Ouverte", "fermee" => "Fermée", "verifiee" => "Vérifiée", "transmise" => "Transmise" }.freeze

  # Each transition: the statuses it starts from, and where it goes.
  TRANSITIONS = {
    close: [ %w[ouverte], "fermee" ],
    verify: [ %w[fermee], "verifiee" ],
    reopen: [ %w[verifiee], "fermee" ],
    transmit: [ %w[fermee verifiee], "transmise" ]
  }.freeze

  # The grid's columns, in display order. The first four are entered hours,
  # the rest computed.
  ENTERED_COLUMNS = %i[admin ceg comptoir dossiers].freeze
  COMPUTED_COLUMNS = %i[prive_present prive_absent semi_present semi_absent speciaux_present speciaux_absent].freeze
  COLUMNS = (ENTERED_COLUMNS + COMPUTED_COLUMNS).freeze

  # The column prefix for each allocation pay category. A séance whose
  # allocation has no category (none can be booked since ENG-47) counts in
  # Entraînement privé, the category most kinds of service fall in.
  CATEGORY_PREFIXES = { "entrainement_prive" => :prive, "semi_prive" => :semi, "services_speciaux" => :speciaux }.freeze
  DEFAULT_PREFIX = :prive

  CONSULTATION_HOURS = 1.0

  # Pay category totals (the spreadsheet's Total row, the period page and the
  # payroll CSV): each category and the columns it adds up.
  PAY_CATEGORIES = {
    admin: %i[admin],
    ceg: %i[ceg],
    comptoir: %i[comptoir],
    entrainement_prive: %i[dossiers prive_present prive_absent],
    semi_prive: %i[semi_present semi_absent],
    services_speciaux: %i[speciaux_present speciaux_absent]
  }.freeze

  # Hours by column, with the total across them. Missing columns are 0.
  class Hours
    def self.sum(list)
      list.reduce(new) { |memo, hours| memo + hours }
    end

    def initialize(by_column = {})
      @by_column = by_column.to_h
    end

    def [](column)
      @by_column.fetch(column, 0.0)
    end

    def total
      COLUMNS.sum { |column| self[column] }
    end

    def +(other)
      self.class.new(COLUMNS.index_with { |column| self[column] + other[column] })
    end

    # Hours by pay category (PAY_CATEGORIES), in that order.
    def by_category
      PAY_CATEGORIES.transform_values { |columns| columns.sum { |column| self[column] } }
    end
  end

  # A semi-privé group's séances on a day: one line of the day's detail and
  # one count in the hours. Its séances share trainer, time, duration and
  # presence (SemiPriveGroup), so the first one speaks for the group.
  Group = Data.define(:sessions) do
    def first = sessions.first
    def occurred_at = first.occurred_at
    def duration = first.duration
    def duration_short = first.duration_short
    def present = first.present
    def id = first.id

    # Each client's outcome (Présent·e, Absence or -24h) once, in order.
    def outcomes
      sessions.uniq(&:outcome)
    end
  end

  # One day of the timesheet: its hours and the séances and consultations
  # behind them, oldest first. `sessions` lists every séance, a group's one
  # by one; `items` shows each group as one line.
  Day = Data.define(:date, :hours, :sessions, :consultations) do
    def items?
      sessions.any? || consultations.any?
    end

    # Ungrouped séances, semi-privé groups (Group) and consultations
    # together, in time order.
    def items
      (lines + consultations).sort_by { |item| [ item.occurred_at, item.is_a?(Consultation) ? 1 : 0, item.id ] }
    end

    # Each ungrouped séance, and each semi-privé group once (Group).
    def lines
      sessions.group_by { |s| s.semi_prive_group_id || [ :seance, s.id ] }.values
              .map { |list| list.first.semi_prive_group_id ? Group.new(sessions: list) : list.first }
    end
  end

  # Week 1 (days 1–7) or week 2 (days 8–14) and its subtotal.
  Week = Data.define(:number, :days) do
    def hours
      Hours.sum(days.map(&:hours))
    end
  end

  validates :starts_on, presence: true, uniqueness: { scope: :user_id }
  validate :starts_on_a_kept_period

  # ---------------------------------------------------------------------
  # Periods
  # ---------------------------------------------------------------------

  def self.first_period
    PayPeriod.new(PayPeriod::FIRST_KEPT)
  end

  # The period the timesheet opens on: the current one, or the first kept
  # period while today is before it.
  def self.default_period(today: Date.current)
    current = PayPeriod.current(today: today)
    current.starts_on < PayPeriod::FIRST_KEPT ? first_period : current
  end

  # The period from a `?periode=` param, kept between the first kept period
  # and the default one. Bad or missing input gives the default.
  def self.period_from_param(value, today: Date.current)
    return default_period(today: today) if value.blank?

    period = PayPeriod.from_param(value, today: today)
    return first_period if period.starts_on < PayPeriod::FIRST_KEPT
    return default_period(today: today) if period.starts_on > default_period(today: today).starts_on

    period
  end

  # Every period with timesheets, the default one first, back to the first
  # kept period.
  def self.periods(today: Date.current)
    first = default_period(today: today)
    count = ((first.starts_on - PayPeriod::FIRST_KEPT).to_i / PayPeriod::LENGTH) + 1
    Array.new(count) { |i| PayPeriod.new(first.starts_on - (i * PayPeriod::LENGTH)) }
  end

  # The period before `period`, or nil at the first kept period.
  def self.period_before(period)
    previous = period.previous
    previous unless previous.starts_on < PayPeriod::FIRST_KEPT
  end

  # The period after `period`, or nil once at the default period.
  def self.period_after(period, today: Date.current)
    following = period.next
    following unless following.starts_on > default_period(today: today).starts_on
  end

  # The staff a period has timesheets for (« Feuilles de temps »): everyone
  # who was an active staff member at any time during it, and anyone with
  # séances or consultations in it, even if deactivated since. Someone
  # deactivated before the period, or whose account came after it, is left
  # out unless they have work in it. An account deactivated before
  # User#deactivated_at existed has no date, so it stays listed: nobody is
  # dropped from a period on a guess.
  def self.staff_in(period)
    starts_at = period.starts_on.in_time_zone
    ends_at = period.ends_on.in_time_zone.end_of_day
    users = User.arel_table
    active_then = User.where(created_at: ..ends_at)
                      .where(users[:active].eq(true).or(users[:deactivated_at].eq(nil)).or(users[:deactivated_at].gteq(starts_at)))
    with_work = User.where(id: Session.in_period(period).select(:user_id))
                    .or(User.where(id: Consultation.in_period(period).select(:user_id)))
    active_then.or(with_work)
  end

  # The period's timesheets (Timesheet.staff_in), created for those who have
  # none yet, in the period page's order: by last name, then first name.
  def self.for_staff_in(period)
    staff_ids = staff_in(period).pluck(:id)
    now = Time.current
    rows = staff_ids.map { |id| { user_id: id, starts_on: period.starts_on, created_at: now, updated_at: now } }
    insert_all(rows, unique_by: %i[user_id starts_on]) if rows.any?
    where(starts_on: period.starts_on, user_id: staff_ids).joins(:user)
      .order(User.arel_table[:last_name], User.arel_table[:first_name], User.arel_table[:id])
  end

  # The staff member's timesheet for the period, created on first use.
  def self.for(user, period)
    find_or_create_by!(user: user, starts_on: period.starts_on)
  rescue ActiveRecord::RecordNotUnique
    find_by!(user: user, starts_on: period.starts_on)
  end

  def period
    PayPeriod.new(starts_on)
  end

  # The period before, or nil at the first kept period.
  def previous_period
    self.class.period_before(period)
  end

  # The period after, or nil once at the default period.
  def next_period(today: Date.current)
    self.class.period_after(period, today: today)
  end

  # The lock for the owner and managers: while the timesheet is Ouverte, and
  # never past the end of the Sunday after the period (Eastern time), even
  # before the hourly job has closed it (or while `timesheet_transmission`
  # keeps the job off). While open they type their entered hours
  # (TimesheetPolicy#enter_hours?) and add, edit and delete their notes
  # (TimesheetNotePolicy). Admins go on until Transmise.
  def open_until
    self.class.closes_at(period) - 1.second
  end

  def open?(now: Time.current)
    ouverte? && now <= open_until
  end

  # ---------------------------------------------------------------------
  # Status
  # ---------------------------------------------------------------------

  STATUS_LABELS.each_key do |name|
    define_method(:"#{name}?") { status == name }
  end

  def status_label
    STATUS_LABELS.fetch(status)
  end

  # Monday 00:00 after the period (Eastern time): Ouverte becomes Fermée.
  def self.closes_at(period)
    (period.ends_on + 2).in_time_zone
  end

  # 16:00 on the Tuesday after the period: anything not yet Transmise
  # becomes Transmise.
  def self.transmits_at(period)
    (period.ends_on + 3).in_time_zone.change(hour: 16)
  end

  def closes_at
    self.class.closes_at(period)
  end

  def transmits_at
    self.class.transmits_at(period)
  end

  def can_verify?
    TRANSITIONS.fetch(:verify).first.include?(status)
  end

  def can_reopen?
    TRANSITIONS.fetch(:reopen).first.include?(status)
  end

  def can_transmit?
    TRANSITIONS.fetch(:transmit).first.include?(status)
  end

  # Automatic, once its Monday 00:00 has passed. Returns whether it changed.
  def close!(now: Time.current)
    return false if now < closes_at

    change_status!(:close, by: nil)
  end

  def verify!(by:)
    change_status!(:verify, by: by)
  end

  def reopen!(by:)
    change_status!(:reopen, by: by)
  end

  # By an admin (`by`), from Fermée or Vérifiée; or automatic (no `by`)
  # once its Tuesday 16:00 has passed, closing it first if still Ouverte.
  # Saves the computed hours. Returns whether it changed.
  def transmit!(by: nil, now: Time.current)
    if by.nil?
      return false if now < transmits_at

      close!(now: now)
    end
    change_status!(:transmit, by: by, now: now)
  end

  # Every Ouverte timesheet whose Monday 00:00 has passed becomes Fermée,
  # created first for anyone on a due period's list who has none
  # (Timesheet.for_staff_in). Idempotent: a missed run catches up on the
  # next. Returns how many changed.
  def self.close_due!(now: Time.current)
    due = periods_due(now) { |period| closes_at(period) }
    return 0 if due.empty?

    done = transmitted_period_starts
    due.each { |period| for_staff_in(period) unless done.include?(period.starts_on) }
    where(status: :ouverte, starts_on: ..due.last.starts_on).order(:starts_on, :id).to_a.count { |t| t.close!(now: now) }
  end

  # Every timesheet not yet Transmise whose Tuesday 16:00 has passed becomes
  # Transmise. Idempotent. Returns how many changed.
  def self.transmit_due!(now: Time.current)
    due = periods_due(now) { |period| transmits_at(period) }
    return 0 if due.empty?

    where.not(status: :transmise).where(starts_on: ..due.last.starts_on).order(:starts_on, :id).to_a
         .count { |t| t.transmit!(now: now) }
  end

  # « Feuilles de temps » opens here: the oldest period, up to the default
  # one, with a timesheet not yet Transmise; the default period when there
  # is none (every period Transmise, or no timesheets yet).
  def self.oldest_not_transmitted_period(today: Date.current)
    default = default_period(today: today)
    oldest = where.not(status: :transmise).where(starts_on: PayPeriod::FIRST_KEPT..default.starts_on).minimum(:starts_on)
    oldest ? PayPeriod.new(oldest) : default
  end

  # Periods whose timesheets are all Transmise (and that have some).
  def self.transmitted_period_starts
    distinct.pluck(:starts_on).to_set - where.not(status: :transmise).distinct.pluck(:starts_on)
  end

  # Kept periods, oldest first, whose deadline (the block) has passed.
  def self.periods_due(now)
    due = []
    period = first_period
    while yield(period) <= now
      due << period
      period = period.next
    end
    due
  end
  private_class_method :periods_due

  # ---------------------------------------------------------------------
  # Notes
  # ---------------------------------------------------------------------

  # The day's notes, oldest first, with their authors and editors.
  def notes_on(date)
    notes_by_day.fetch(date, [])
  end

  # ---------------------------------------------------------------------
  # Hours
  # ---------------------------------------------------------------------

  # Each day's hours: entered hours, plus the computed hours from the
  # séances as they are now, or, once Transmise, the saved figures. The
  # day's detail always lists the séances as they are now.
  def days
    @days ||= begin
      entered_by_day = entered_hours_by_day
      saved_by_day = saved_hours_by_day if transmise?
      live_days.map do |day|
        computed = saved_by_day ? saved_by_day.fetch(day.date, Hours.new) : day.hours
        day.with(hours: computed + entered_by_day.fetch(day.date, Hours.new))
      end
    end
  end

  # For pages that read only the hours (« Feuilles de temps »): skips loading
  # the clients the days' detail names and the corrections' authors.
  def totals_only!
    @totals_only = true
    @days = nil
    self
  end

  # Forgets the hours read so far, after a change.
  def reload(*)
    @days = @corrections_list = @corrections_hours = @notes_by_day = nil
    super
  end

  def weeks
    days.each_slice(7).with_index(1).map { |week_days, number| Week.new(number: number, days: week_days) }
  end

  # The period's hours: its days, plus its hours corrections.
  def hours
    Hours.sum(days.map(&:hours)) + corrections_hours
  end

  # What the payroll CSV and « Feuilles de temps » show: each week's hours,
  # week 1 then week 2, with the hours corrections added to week 1, since the
  # payroll software only takes week 1 or 2. The period file adds these two
  # up, so it gets them too.
  def payroll_weeks
    first, second = weeks.map(&:hours)
    [ first + corrections_hours, second ]
  end

  # ---------------------------------------------------------------------
  # Hours corrections
  # ---------------------------------------------------------------------

  # The corrections, oldest day worked first, with their authors (and
  # this timesheet as theirs, for their policy), and an automatic one's
  # source. Pages that read only the hours (#totals_only!) skip them.
  def corrections_list
    @corrections_list ||= (@totals_only ? corrections.chronological : corrections.chronological.includes(:author, :transmitted_timesheet, :source)).to_a
  end

  # The corrections added up by column (the sheet's « Corrections » row).
  def corrections_hours
    @corrections_hours ||= Hours.sum(corrections_list.map { |c| Hours.new(c.column.to_sym => c.hours.to_f) })
  end

  def corrections?
    corrections_list.any?
  end

  # The staff member's current timesheet: the one for the period holding
  # today (the first kept period while today is before it). The owner and
  # managers add hours corrections only there (TimesheetPolicy).
  def current?(today: Date.current)
    starts_on == self.class.default_period(today: today).starts_on
  end

  # ---------------------------------------------------------------------
  # Automatic corrections (ADR 0004)
  # ---------------------------------------------------------------------

  # What caused a late change (TimesheetCorrection#source): a séance, a
  # consultation, or a semi-privé group, which counts once and so is one
  # source for all its séances. By type and id, so it still names a deleted
  # séance. `noun` and `feminine` make the correction's note.
  LATE_SOURCE_NOUNS = { "Session" => [ "Séance", true ], "Consultation" => [ "Consultation", true ],
                        "SemiPriveGroup" => [ "Semi-privé", false ] }.freeze

  LateSource = Data.define(:type, :id) do
    def noun = LATE_SOURCE_NOUNS.fetch(type).first
    def feminine? = LATE_SOURCE_NOUNS.fetch(type).last
  end

  # What a late change did, for the correction's note (masculine forms; an
  # « e » is added for a séance or consultation).
  LATE_CHANGE_WORDS = { created: "enregistré", updated: "modifié", destroyed: "supprimé" }.freeze

  # A séance, consultation or semi-privé group (`source`, a LateSource) was
  # logged, changed or deleted (`event`: :created, :updated or :destroyed).
  # `touched` lists each staff member and day it counted on, before and after
  # the change, as [user_id, date] pairs: a séance moved to another trainer
  # or day touches both. For each one whose day falls in a Transmise
  # timesheet, from the first kept period on, the difference is corrected
  # (#correct_late_change!). Nothing while the `timesheet_corrections` switch
  # is off. Returns the corrections made or changed.
  #
  # Called from Session's and Consultation's after_commit, so a semi-privé
  # group's séances, saved together, are all in place when the first one's
  # call corrects the group once; the others' find nothing left.
  def self.correct_late_changes!(touched, source:, event:, today: Date.current)
    days = touched.uniq.select { |user_id, date| user_id && date && date >= PayPeriod::FIRST_KEPT }
    transmitted = days.filter_map do |user_id, date|
      timesheet = find_by(user_id: user_id, starts_on: PayPeriod.containing(date).starts_on, status: :transmise)
      [ timesheet, date ] if timesheet
    end
    return [] if transmitted.empty? || !FeatureSwitch.on?(:timesheet_corrections)

    transmitted.flat_map { |timesheet, date| timesheet.correct_late_change!(date, source: source, event: event, today: today) }
  end

  # On a Transmise timesheet: compares one day's computed hours, worked out
  # again from the séances as they are now, with its saved figures plus the
  # automatic corrections already made for that day, wherever they are. Each
  # column's difference is then corrected, the séance being the only control:
  # - while the same source already has an unpaid automatic correction for
  #   this day and column (on a timesheet not yet Transmise), that one takes
  #   the difference: its hours change, or it goes away at 0, and its note
  #   now names this change;
  # - otherwise (none yet, or it is paid already), a new automatic correction
  #   goes on the staff member's current timesheet (.paying_timesheet),
  #   linked to `source`, dated to the day worked, with a generated note.
  # Either way the timesheet that pays it logs it, « Automatique »
  # (« automatic_correction_changed »). Afterwards the day's hours now equal its saved figures plus its automatic
  # corrections, so running it again does nothing. Under a lock on this
  # timesheet, so two changes at once can't both correct the same
  # difference. Returns the corrections made or changed.
  def correct_late_change!(date, source:, event:, today: Date.current)
    return [] unless transmise? && period.range.cover?(date)

    # Found (or created) before the lock: a race creating it would abort the
    # locked transaction.
    paying = self.class.paying_timesheet(user, after: period, today: today)
    with_lock do
      late_differences(date).map do |column, hours|
        note = late_change_note(source, date, event)
        unpaid = unpaid_correction(date, column, source)
        if unpaid
          absorb!(unpaid, hours, note)
        else
          correction = paying.corrections.create!(column: column.to_s, hours: hours, worked_on: date, note: note,
                                                  transmitted_timesheet: self, source_type: source.type, source_id: source.id)
          log_automatic!(correction, before: 0, after: correction.hours)
          correction
        end
      end
    end
  end

  # Where a staff member's automatic corrections are paid: their current
  # timesheet, or, if an admin has already transmitted it early, the first
  # one after it that isn't Transmise; always after the `after` period.
  def self.paying_timesheet(user, after:, today: Date.current)
    period = default_period(today: today)
    period = after.next if period.starts_on <= after.starts_on
    loop do
      timesheet = self.for(user, period)
      return timesheet unless timesheet.transmise?

      period = period.next
    end
  end

  # ---------------------------------------------------------------------
  # Entered hours
  # ---------------------------------------------------------------------

  # Entered hours are typed while the timesheet is open (#open?).

  # A day hours can be entered for: in the period, and today or before.
  def enterable_day?(date, today: Date.current)
    period.range.cover?(date) && date <= today
  end

  # Sets one day's hours in one entered column (« 1,5 », « 0.25 »). Blank or
  # zero clears the cell. Returns the entry, with its errors when refused.
  # A change `by` someone other than the owner goes in the log.
  def enter_hours(worked_on:, column:, hours:, by: nil)
    entry = entries.find_or_initialize_by(worked_on: worked_on, column: column.to_s)
    before = entry.persisted? ? entry.hours : BigDecimal(0)
    entry.hours = hours.presence || "0"
    return entry unless entry.valid?

    transaction do
      entry.hours.zero? ? (entry.destroy! if entry.persisted?) : entry.save!
      if entry.hours != before
        TimesheetLogEntry.record!(timesheet: self, by: by, kind: :hours, day: worked_on, column: column,
                                  before: before.to_d.to_s("F"), after: entry.hours.to_d.to_s("F"))
      end
    end
    @days = nil
    entry
  rescue ActiveRecord::RecordNotUnique
    retry # the same cell saved twice at once: update the row that won
  end

  # ---------------------------------------------------------------------
  # A super admin's change to a Transmise timesheet
  # ---------------------------------------------------------------------

  # The one exception to « a Transmise timesheet never changes » (ADR 0004):
  # when the transmitted figures themselves were wrong, a super admin sets one
  # day's hours in one column, entered hours or a saved computed figure
  # (TimesheetSavedFigure), with a reason. The status stays Transmise and no
  # hours correction is made. Each change is logged (TimesheetLogEntry, kind
  # « transmitted_change ») and shown at the top of the timesheet.
  # Who may is TimesheetPolicy#change_transmitted?.
  #
  # Returns the log entry: saved, or with its errors when refused (no reason,
  # bad hours, a day outside the period, the value it already has, or a
  # timesheet that isn't Transmise).
  def change_transmitted(worked_on:, column:, hours:, reason:, by:)
    typed = hours.to_s.strip.tr(",", ".").presence || "0"
    change = TimesheetLogEntry.new(timesheet: self, author: by, kind: "transmitted_change", day: worked_on,
                                   column: column.to_s, after: typed, reason: reason)
    change.validate
    hours_error = TimesheetEntry.hours_error(typed)
    change.errors.add(:after, hours_error) if hours_error
    return change if change.errors.any?

    after = BigDecimal(typed)
    with_lock do
      next change.errors.add(:base, "Seule une feuille de temps transmise se modifie ainsi.") unless transmise?

      before = transmitted_value(worked_on, change.column)
      next change.errors.add(:after, "est déjà la valeur enregistrée") if before == after

      write_transmitted_value!(worked_on, change.column, after)
      change.before = before.to_s("F")
      change.after = after.to_s("F")
      change.save!
    end
    @days = nil
    change
  end

  # The timesheet's super admin changes (TimesheetLogEntry), newest first.
  def transmitted_changes
    log_entries.transmitted_changes.newest_first.includes(:author)
  end

  private

  # Each computed column's hours on `date` not yet paid or corrected:
  # the hours now, less the saved figures and the automatic corrections made
  # for that day. Rounded to the hundredth; zero columns left out.
  def late_differences(date)
    now = live_day(date).hours
    saved = saved_hours_by_day.fetch(date, Hours.new)
    made = automatic_corrections_made.where(worked_on: date).group(:column).sum(:hours)
    COMPUTED_COLUMNS.filter_map do |column|
      difference = (now[column].to_d - saved[column].to_d - made.fetch(column.to_s, 0).to_d).round(2)
      [ column, difference ] unless difference.zero?
    end
  end

  # « Séance du 11 déc. enregistrée après transmission », « Semi-privé du
  # 11 déc. modifié après transmission ».
  def late_change_note(source, date, event)
    done = "#{LATE_CHANGE_WORDS.fetch(event)}#{'e' if source.feminine?}"
    "#{source.noun} du #{date.day} #{PayPeriod::MONTHS[date.month - 1]} #{done} après transmission"
  end

  # The source's automatic correction for this day and column that isn't
  # paid yet (its timesheet not Transmise), if any.
  def unpaid_correction(date, column, source)
    automatic_corrections_made.joins(:timesheet).where.not(timesheets: { status: :transmise })
                              .find_by(worked_on: date, column: column.to_s, source_type: source.type, source_id: source.id)
  end

  # An unpaid automatic correction takes `difference`: new hours, or gone at
  # 0, and the note of the change that caused it (`note`).
  def absorb!(correction, difference, note)
    before = correction.hours
    after = before + difference
    correction.note = note
    after.zero? ? correction.destroy! : correction.update!(hours: after)
    log_automatic!(correction, before: before, after: after)
    correction
  end

  # Logs an automatic correction made or changed, on the timesheet that pays
  # it, « Automatique »: the hours before and after (« 0 » when it was just
  # made, or once gone), and its note.
  def log_automatic!(correction, before:, after:)
    TimesheetLogEntry.create!(timesheet: correction.timesheet, kind: "automatic_correction_changed", day: correction.worked_on,
                              column: correction.column, before: before.to_d.to_s("F"), after: after.to_d.to_s("F"),
                              reason: correction.note)
  end

  # One day's computed hours from its séances and consultations as they are
  # now (Eastern time, as Session.in_period counts them).
  def live_day(date)
    range = date.in_time_zone.all_day
    day_sessions = Session.where(user_id: user_id, occurred_at: range)
                          .includes(fliip_service: :service_definition).order(:occurred_at, :id).to_a
    day_consultations = Consultation.where(user_id: user_id, occurred_at: range).order(:occurred_at, :id).to_a
    build_day(date, day_sessions, day_consultations)
  end

  # One day's hours in one column as the Transmise timesheet shows them.
  def transmitted_value(date, column)
    record = transmitted_record(date, column)
    record.persisted? ? record.hours.to_d : BigDecimal(0)
  end

  def write_transmitted_value!(date, column, hours)
    record = transmitted_record(date, column)
    if hours.zero?
      record.destroy! if record.persisted?
    else
      record.update!(hours: hours)
    end
  end

  def transmitted_record(date, column)
    model = ENTERED_COLUMNS.include?(column.to_sym) ? TimesheetEntry : TimesheetSavedFigure
    model.find_or_initialize_by(timesheet_id: id, worked_on: date, column: column.to_s)
  end

  # The period's days with their computed hours from the séances and
  # consultations as they are now, whatever the status.
  def live_days
    sessions_by_day = sessions.group_by { |s| s.occurred_at.to_date }
    consultations_by_day = consultations.group_by { |c| c.occurred_at.to_date }
    period.range.map do |date|
      build_day(date, sessions_by_day.fetch(date, []), consultations_by_day.fetch(date, []))
    end
  end

  def saved_hours_by_day
    TimesheetSavedFigure.where(timesheet_id: id).group_by(&:worked_on).transform_values do |figures|
      Hours.new(figures.to_h { |figure| [ figure.column.to_sym, figure.hours.to_f ] })
    end
  end

  # One transition (TRANSITIONS), under a row lock so the job and an admin
  # can't both make it: refused (false) unless the status, read again under
  # the lock, is one it starts from. Logged, `by` nil for « automatique ».
  def change_status!(transition, by:, now: Time.current)
    from_statuses, to = TRANSITIONS.fetch(transition)
    changed = with_lock do
      from = status
      next false unless from_statuses.include?(from)

      save_figures!(now) if to == "transmise"
      update!(status: to, transmitted_at: (now if to == "transmise"))
      TimesheetLogEntry.record_status!(timesheet: self, by: by, from: from, to: to)
      true
    end
    @days = nil
    changed
  end

  # The computed hours per day and column, as they stand, for Transmise.
  def save_figures!(now)
    rows = live_days.flat_map do |day|
      COMPUTED_COLUMNS.filter_map do |column|
        hours = day.hours[column]
        next if hours.zero?

        { timesheet_id: id, worked_on: day.date, column: column.to_s, hours: hours.round(2), created_at: now, updated_at: now }
      end
    end
    TimesheetSavedFigure.where(timesheet_id: id).delete_all
    TimesheetSavedFigure.insert_all!(rows) if rows.any?
  end

  def notes_by_day
    @notes_by_day ||= notes.chronological.includes(:author, :editor).group_by(&:day)
  end

  # Read from the table, not the association, which may hold a refused entry.
  def entered_hours_by_day
    TimesheetEntry.where(timesheet_id: id).group_by(&:worked_on).transform_values do |day_entries|
      Hours.new(day_entries.to_h { |entry| [ entry.column.to_sym, entry.hours.to_f ] })
    end
  end

  # The period's séances and consultations, oldest first, with what the grid
  # and the days' detail read (Session.in_period: Sunday 00:00 to Saturday
  # 23:59:59, Eastern time).
  def sessions
    relation = Session.where(user_id: user_id).in_period(period)
                      .includes(fliip_service: :service_definition).order(:occurred_at, :id)
    (@totals_only ? relation : relation.includes(:fliip_user)).to_a
  end

  def consultations
    Consultation.where(user_id: user_id).in_period(period).order(:occurred_at, :id).to_a
  end

  def build_day(date, sessions, consultations)
    by_column = Hash.new(0.0)
    consultations.each do |consultation|
      by_column[consultation.present == false ? :prive_absent : :prive_present] += CONSULTATION_HOURS
    end
    day = Day.new(date: date, hours: Hours.new, sessions: sessions, consultations: consultations)
    # A group's line counts once, at the shared duration and presence.
    day.lines.each { |line| by_column[column_for(line)] += line.duration.to_f }
    day.with(hours: Hours.new(by_column))
  end

  # The column for a séance or a semi-privé group (its first séance's
  # service: every séance in a group is on a Semi-privé allocation).
  def column_for(line)
    session = line.is_a?(Group) ? line.first : line
    category = session.fliip_service&.service_definition&.pay_category
    prefix = CATEGORY_PREFIXES.fetch(category, DEFAULT_PREFIX)
    :"#{prefix}_#{line.present ? 'present' : 'absent'}"
  end

  def starts_on_a_kept_period
    return if starts_on.blank?

    errors.add(:starts_on, "doit être le premier jour d'une période de paie") unless PayPeriod.containing(starts_on).starts_on == starts_on
    errors.add(:starts_on, "doit être le #{PayPeriod::FIRST_KEPT.strftime('%d/%m/%Y')} ou après") if starts_on < PayPeriod::FIRST_KEPT
  end
end
