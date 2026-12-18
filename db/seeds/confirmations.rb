# Development only (db/seeds.rb loads it in development, never on Render):
# unconfirmed séances, a semi-privé group and consultations in the current pay
# period, so « Confirmations » (ENG-239) has a mix to confirm as a@a.a. Goes
# after db/seeds/semi_prive.rb and db/seeds/timesheet.rb, whose clients and
# services it uses. Idempotent: written once per pay period. Remove with:
#   SemiPriveGroup.where(id: Session.where(note: "[seed confirmations]").select(:semi_prive_group_id)).destroy_all
#   Session.where(note: "[seed confirmations]").delete_all
#   Consultation.where(note: "[seed confirmations]").delete_all
module ConfirmationsSeed
  SEED_NOTE = "[seed confirmations]".freeze
  TRAINERS = %w[a@a.a c@c.c d@d.d].freeze

  # [day of the period (0–13), hour, pay category, duration, outcome]
  SEANCES = [
    [ 1, 9, :entrainement_prive, 1.0, :present ],
    [ 2, 11, :services_speciaux, 0.5, :present ],
    [ 3, 10, :entrainement_prive, 1.0, :absence ],
    [ 8, 8, :entrainement_prive, 1.0, :moins24 ]
  ].freeze

  # [day of the period, hour, present, first name, last name]
  CONSULTATIONS = [
    [ 2, 14, true, "Laurence", "Pelletier" ],
    [ 7, 16, false, "Olivier", "Bergeron" ]
  ].freeze

  # A semi-privé of 3 for c@c.c: [day of the period, hour]
  GROUP = [ 3, 17 ].freeze

  module_function

  def run
    period = PayPeriod.current
    return puts("Confirmations seed: already there for #{period.label}") if Session.in_period(period).exists?(note: SEED_NOTE)

    trainers = User.where(email: TRAINERS).to_a
    services = TimesheetSeed.pick_services
    return puts("Confirmations seed: skipped, no dev accounts or services") if trainers.empty? || services.size < 3

    now = Time.current
    sessions = []
    consultations = []
    trainers.each_with_index do |user, t|
      SEANCES.each do |offset, hour, category, duration, outcome|
        service = services.fetch(category)
        sessions << { user_id: user.id, created_by_id: user.id, fliip_service_id: service.id, fliip_user_id: service.fliip_user_id,
                      session_type: (outcome == :absence ? 1 : 0), present: (outcome == :present), duration: duration,
                      occurred_at: TimesheetSeed.at(period, offset, hour + t), confirmed: false, note: SEED_NOTE,
                      created_at: now, updated_at: now }
      end
      CONSULTATIONS.each_with_index do |(offset, hour, present, first_name, last_name), i|
        consultations << { user_id: user.id, created_by_id: user.id, first_name: first_name, last_name: last_name,
                           phone_number: "51455502#{i}#{t}", present: present,
                           occurred_at: TimesheetSeed.at(period, offset, hour + t), confirmed: false, note: SEED_NOTE,
                           created_at: now, updated_at: now }
      end
    end
    Session.insert_all!(sessions)
    Consultation.insert_all!(consultations)
    puts "Confirmations seed: #{sessions.size} séances and #{consultations.size} consultations in #{period.label}"

    seed_group(period, now)
  end

  # Written row by row like db/seeds/timesheet.rb's groups.
  def seed_group(period, now)
    trainer = User.find_by(email: "c@c.c")
    services = FliipService.where(remote_purchase_id: SEMI_PRIVE_SEED_PURCHASES).order(:remote_purchase_id).first(3)
    return puts("Confirmations group seed: skipped, no c@c.c or semi-privé seed clients") if trainer.nil? || services.size < 3

    SemiPriveGroup.transaction do
      group_id = SemiPriveGroup.insert!({ created_at: now, updated_at: now }, returning: :id).rows.first.first
      Session.insert_all!(services.map do |service|
        { semi_prive_group_id: group_id, user_id: trainer.id, created_by_id: trainer.id, fliip_service_id: service.id,
          fliip_user_id: service.fliip_user_id, session_type: 0, present: true, duration: 1.0,
          occurred_at: TimesheetSeed.at(period, *GROUP), confirmed: false, note: SEED_NOTE, created_at: now, updated_at: now }
      end)
    end
    puts "Confirmations group seed: a semi-privé of 3 for c@c.c"
  end
end

ConfirmationsSeed.run
