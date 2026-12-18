# Everything the « Saisir » page (bookings/new) needs. BookingsController#new
# renders it, and SessionsController#create and ConsultationsController#create
# re-render it when a save fails, so the three stay in step.
module BookingPage
  extend ActiveSupport::Concern

  BOOKING_TABS = %w[session consultation].freeze

  # Attributes every séance of a semi-privé shares (time, duration, trainer):
  # their errors show once, at the top of the group, not on each client's row.
  SEMI_PRIVE_SHARED_ATTRIBUTES = %i[occurred_at duration user user_id created_by created_by_id].freeze

  # One client's errors in a semi-privé, for their row: the service's first,
  # as « Service : … » (or left out with `service: false`, when the row shows
  # it under its services), then the others. Shared attributes are left out.
  def self.semi_prive_client_errors(session, service: true)
    return [] unless session

    own = session.errors.reject { |e| SEMI_PRIVE_SHARED_ATTRIBUTES.include?(e.attribute) }
    service_errors, others = own.partition { |e| e.attribute.to_s.start_with?("fliip_service") }
    lines = others.map(&:full_message)
    lines.unshift("Service : #{service_errors.first.message}") if service && service_errors.any?
    lines.uniq
  end

  # The shared attributes' errors, shown once at the top of the group.
  def self.semi_prive_shared_errors(session)
    return [] unless session

    # A missing trainer has its own message (SessionsController::OWNER_REQUIRED_MESSAGE).
    shown = SEMI_PRIVE_SHARED_ATTRIBUTES - %i[user user_id]
    session.errors.select { |e| shown.include?(e.attribute) }.map(&:full_message).uniq
  end

  # A semi-privé's other clients on Saisir, each in its own row (1 to 3: the
  # chosen client is the first of the group). `session` is the séance built
  # for the row when a save failed (its errors show on the row), else nil.
  SemiPriveRow = Data.define(:index, :client, :services, :chosen_service_id, :session) do
    def errors
      BookingPage.semi_prive_client_errors(session)
    end

    def chosen_service
      services.find { |service| service.id == chosen_service_id }
    end
  end
  SEMI_PRIVE_EXTRA_ROWS = (1..(SemiPriveGroup::SIZE.max - 1)).freeze

  private

  # Keeps an @session or @consultation the caller already built (a failed
  # save), so its values and errors show again. `trainer_id` is the admin's
  # trainer choice; the side list shows that trainer's latest séances.
  def prepare_booking_page(client_id:, tab:, service_id: nil, trainer_id: nil)
    @tab = BOOKING_TABS.include?(tab) ? tab : "session"
    chosen_trainer = chosen_booking_trainer(trainer_id)
    @client = client_id.present? ? FliipUser.find_by(id: client_id) : nil
    @services = @client ? @client.fliip_services.includes(:service_definition).order(Arel.sql("expire_date DESC NULLS LAST")).to_a : []
    @bookable = @services.reject(&:booking_blocked?)
    @session ||= Session.new(fliip_user: @client, fliip_service_id: chosen_service_id(service_id), present: true,
                             user: chosen_trainer).tap { |seance| seance.duration = seance.default_duration }
    @trainer = @session.user || current_user
    prepare_semi_prive_rows
    @recent_sessions = latest_sessions_of(@trainer)
    @consultation ||= Consultation.new(present: true)
    # The consultation tab lists my latest consultations under its ticket.
    @recent_consultations = @tab == "consultation" ? Consultation.where(user: current_user).includes(:user, :created_by, :fliip_service).order_by_occurred_at_desc.limit(10) : Consultation.none
    load_booking_staff
  end

  # The semi-privé section is open when the chosen service is semi-privé.
  # After a failed save, the other clients' rows come back with their
  # séances and errors; otherwise one empty row waits for a client.
  def prepare_semi_prive_rows
    # Whether a semi-privé service opens the group (SessionPolicy); otherwise
    # it books a single séance and the group block isn't drawn.
    @semi_prive_booking = policy(Session).book_semi_prive_group?
    chosen = @services.find { |service| service.id == @session.fliip_service_id }
    @semi_prive_active = @semi_prive_booking && (chosen&.semi_prive? || false)
    members = Array(@semi_prive_members)
    @semi_prive_rows = SEMI_PRIVE_EXTRA_ROWS.map do |index|
      member = members[index - 1]
      semi_prive_row(index, member&.fliip_user, chosen_service_id: member&.fliip_service_id, session: member)
    end
    @semi_prive_shown = [ members.size, 1 ].max
  end

  # One of the other clients' rows: the client, if chosen, and their
  # semi-privé services.
  def semi_prive_row(index, client, chosen_service_id: nil, session: nil)
    services = client ? client.fliip_services.includes(:service_definition).order(Arel.sql("expire_date DESC NULLS LAST")).select(&:semi_prive?) : []
    chosen_service_id ||= services.reject(&:booking_blocked?).then { |bookable| bookable.first.id if bookable.size == 1 }
    SemiPriveRow.new(index: index, client: client, services: services, chosen_service_id: chosen_service_id, session: session)
  end

  # Saisir's side list: the trainer's 10 latest séances, each showing its
  # service's usage, counted for the whole list at once.
  def latest_sessions_of(trainer)
    sessions = Session.where(user: trainer).includes(:fliip_user, fliip_service: %i[service_definition fliip_user], semi_prive_group: :sessions)
                      .order_by_occurred_at_desc.limit(10).to_a
    FliipService.preload_usage(sessions.map(&:fliip_service))
    sessions
  end

  # The requested service when it can be booked, else the only bookable one.
  def chosen_service_id(requested_id)
    requested = @bookable.find { |service| service.id.to_s == requested_id.to_s }
    return requested.id if requested

    @bookable.size == 1 ? @bookable.first.id : nil
  end

  # The trainer an admin picked (selectable staff only); nil otherwise.
  def chosen_booking_trainer(trainer_id)
    return nil if trainer_id.blank? || !policy(Session).change_owner?

    User.selectable.find_by(id: trainer_id)
  end

  # Admins pick the trainer. The super admin is not selectable, so must pick
  # an employee.
  def load_booking_staff
    @staff = policy(Session).change_owner? ? User.selectable.order(:first_name, :last_name).to_a : []
    @owner_required = @staff.any? && @staff.none? { |u| u.id == current_user.id }
  end
end
