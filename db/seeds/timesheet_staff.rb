# Development only (db/seeds.rb loads it in development, never on Render):
# « Feuilles de temps » (ENG-82). Séances and consultations for b@b.b
# (manager), d@d.d and e@e.e (employees) in every kept period up to the one
# the timesheets open on, so the period page lists several staff with hours
# beside c@c.c and a@a.a (db/seeds/timesheet.rb), and a note b@b.b added to
# c@c.c's timesheet, so its log shows. Past periods leave a few séances out
# and are confirmed. Idempotent: the séances are written once per period and
# the note only while b@b.b has none there. Remove with:
#   Session.where(note: "[seed timesheet staff]").delete_all
#   Consultation.where(note: "[seed timesheet staff]").delete_all
#   TimesheetLogEntry.delete_all; TimesheetNote.where(author: User.find_by(email: "b@b.b")).delete_all
module TimesheetStaffSeed
  SEED_NOTE = "[seed timesheet staff]".freeze

  # email => [[day of the period (0–13), hour, pay category, duration, outcome]]
  SEANCES = {
    "b@b.b" => [
      [ 0, 8, :entrainement_prive, 1.0, :present ], [ 1, 8, :entrainement_prive, 1.0, :present ],
      [ 2, 10, :services_speciaux, 1.0, :present ], [ 8, 9, :entrainement_prive, 1.0, :absence ],
      [ 9, 17, :semi_prive, 1.0, :present ]
    ],
    "d@d.d" => [
      [ 1, 6, :entrainement_prive, 1.0, :present ], [ 1, 7, :entrainement_prive, 1.0, :present ],
      [ 3, 12, :entrainement_prive, 0.5, :moins24 ], [ 4, 18, :semi_prive, 1.0, :present ],
      [ 8, 6, :entrainement_prive, 1.0, :present ], [ 10, 7, :entrainement_prive, 1.0, :present ],
      [ 11, 18, :semi_prive, 1.0, :absence ], [ 12, 9, :services_speciaux, 1.0, :present ]
    ],
    "e@e.e" => [
      [ 2, 9, :services_speciaux, 1.0, :present ], [ 2, 10, :services_speciaux, 1.0, :present ],
      [ 5, 11, :entrainement_prive, 1.0, :present ], [ 9, 9, :services_speciaux, 0.5, :present ]
    ]
  }.freeze

  # email => [[day of the period, hour, present]]
  CONSULTATIONS = {
    "d@d.d" => [ [ 3, 15, true ] ],
    "e@e.e" => [ [ 9, 13, false ], [ 10, 14, true ] ]
  }.freeze

  module_function

  def run
    seed_hours
    seed_note
  end

  def seed_hours
    users = User.where(email: SEANCES.keys).index_by(&:email)
    return puts("Timesheet staff seed: no dev accounts or services") if users.empty? || TimesheetSeed.service_pool.size < 3

    Timesheet.periods.each_with_index { |period, age| seed_period(period, age, users) }
  end

  def seed_period(period, age, users)
    return puts("Timesheet staff seed: already there for #{period.label}") if Session.in_period(period).exists?(note: SEED_NOTE)

    now = Time.current
    confirmed = age.positive?
    sessions = users.flat_map do |email, user|
      SEANCES.fetch(email).each_with_index.filter_map do |(offset, hour, category, duration, outcome), i|
        next unless TimesheetSeed.keep?(i, age)

        service = TimesheetSeed.service(category, i + age + 3)
        { user_id: user.id, created_by_id: user.id, fliip_service_id: service.id, fliip_user_id: service.fliip_user_id,
          session_type: (outcome == :absence ? 1 : 0), present: (outcome == :present), duration: duration,
          occurred_at: TimesheetSeed.at(period, offset, hour), confirmed: confirmed, confirmed_at: (now if confirmed),
          note: SEED_NOTE, created_at: now, updated_at: now }
      end
    end
    consultations = users.flat_map do |email, user|
      CONSULTATIONS.fetch(email, []).each_with_index.map do |(offset, hour, present), i|
        { user_id: user.id, created_by_id: user.id, first_name: "Prospect", last_name: "#{email[0].upcase}#{i + 1}",
          phone_number: "51455502#{i}#{user.id % 10}", present: present, occurred_at: TimesheetSeed.at(period, offset, hour),
          confirmed: confirmed, confirmed_at: (now if confirmed), note: SEED_NOTE, created_at: now, updated_at: now }
      end
    end

    Session.insert_all!(sessions)
    Consultation.insert_all!(consultations) if consultations.any?
    puts "Timesheet staff seed: #{sessions.size} séances, #{consultations.size} consultations " \
         "for #{users.keys.join(', ')} in #{period.label}"
  end

  # A note by b@b.b (manager) on c@c.c's timesheet, written through
  # TimesheetNote#add so it is logged.
  def seed_note
    manager = User.find_by(email: "b@b.b")
    owner = User.find_by(email: "c@c.c")
    return puts("Timesheet staff note seed: no b@b.b or c@c.c") unless manager && owner

    timesheet = Timesheet.for(owner, Timesheet.default_period)
    return puts("Timesheet staff note seed: already there") if timesheet.notes.exists?(author: manager)

    note = timesheet.notes.build(author: manager, day: timesheet.starts_on + 2, body: "Vu avec Alex : CEG de 13 h à 14 h.")
    note.add(by: manager)
    puts "Timesheet staff note seed: a note by b@b.b on c@c.c's timesheet, logged"
  end
end

TimesheetStaffSeed.run
