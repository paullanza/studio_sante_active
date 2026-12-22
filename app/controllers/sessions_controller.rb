class SessionsController < ApplicationController
  include BookingPage
  include StaffActivityStreams

  before_action :authenticate_user!
  before_action :set_session, only: [:destroy, :destroy_group, :edit, :update, :row]
  before_action :load_staff,  only: [:edit, :update, :destroy]

  OWNER_REQUIRED_MESSAGE = "Veuillez choisir un·e employé·e.".freeze

  def create
    authorize Session

    @session = Session.new(permitted_attributes(Session))
    @session.user       = chosen_creator_for_create
    @session.created_by = current_user
    @session.occurred_at = parsed_occurred_at_from_params
    @session.confirmed   = false
    @session.present     = params.dig(:session, :present) == "1"
    @session.duration    = submitted_duration
    @session.semi_prive_group_required = policy(Session).book_semi_prive_group?
    return create_semi_prive_group if @session.fliip_service&.semi_prive? && @session.semi_prive_group_required?

    if @session.user.present? && @session.save
      redirect_to new_seance_path, notice: "Séance enregistrée."
    else
      @session.errors.add(:base, OWNER_REQUIRED_MESSAGE) if @session.user.nil?
      explain_allocation_to_define(@session)

      prepare_booking_page(client_id: @session.fliip_user_id, tab: "session")
      render "bookings/new", status: :unprocessable_content
    end
  end

  def edit
    authorize @session
    render_edit_card
  end

  # The séance's card (« Annuler » in the edit card).
  def row
    authorize @session
    render_frame_card
  end

  # Session#recalculate_type picks the outcome again when presence or duration
  # changed. A séance in a semi-privé takes its group with it: the trainer,
  # time, duration and presence change on every séance of the group, all or
  # nothing (Session#save_with_group). The pages answer with Turbo Streams; a
  # plain HTML request is sent back where it came from.
  def update
    authorize @session

    @session.note        = params.dig(:session, :note).to_s
    @session.present     = params.dig(:session, :present) == "1"
    @session.duration    = submitted_duration
    @session.occurred_at = parsed_occurred_at_from_params

    uid = permitted_attributes(@session)[:user_id]
    if uid.present? && uid.to_i != @session.user_id
      @session.user = User.selectable.find_by(id: uid)
      @session.created_by = current_user
    end

    saved = @session.user.present? && @session.save_with_group
    @session.errors.add(:base, OWNER_REQUIRED_MESSAGE) if @session.user.nil?

    if request.format.turbo_stream?
      return render_edit_card(status: :unprocessable_content) unless saved

      render turbo_stream: refreshed_lists
    elsif saved
      redirect_back fallback_location: new_seance_path, notice: "Séance modifiée."
    else
      redirect_back fallback_location: new_seance_path, alert: @session.errors.full_messages.to_sentence
    end
  end

  # One séance, or one client taken out of a semi-privé of 3 or 4. A
  # semi-privé of 2 refuses (Session#keep_semi_prive_of_two): the edit card
  # comes back with the reason and « Supprimer le groupe ».
  def destroy
    authorize @session

    partners = @session.semi_prive_partners
    return refuse_destroy unless @session.destroy

    respond_to do |format|
      format.turbo_stream { render turbo_stream: [ *(removed_row_streams || refreshed_lists), *related_cards(partners) ] }
      format.html { redirect_back fallback_location: confirmations_path, notice: "Séance supprimée." }
    end
  end

  # « Supprimer le groupe »: the séance's semi-privé and all its séances.
  def destroy_group
    authorize @session

    removed = @session.semi_prive_group.sessions.to_a
    @session.semi_prive_group.destroy!
    respond_to do |format|
      format.turbo_stream { render turbo_stream: [ *(removed_row_streams(removed) || refreshed_lists), *related_cards([], sessions: removed) ] }
      format.html { redirect_back fallback_location: confirmations_path, notice: "Semi-privé supprimé : #{removed.size} séances." }
    end
  end

  def refresh_clients
    authorize Session

    summary = FliipApi::NewClients.new(client: FliipApi::Client.new).call
    redirect_to new_seance_path, notice: new_clients_notice(summary)
  rescue FliipApi::Unavailable => e
    Rails.logger.error("[Fliip] refresh_clients failed: #{e.message}")
    redirect_to new_seance_path, alert: "Fliip ne répond pas, réessayez plus tard."
  end

  private

  # A semi-privé service: the chosen client and the other clients' rows are
  # saved as one group, all or nothing (SemiPriveGroup), each client's séance
  # with that client's own note. On failure each row shows its own séance's
  # errors, and the group's errors show above them.
  def create_semi_prive_group
    first_note = params.dig(:semi_prive, :first_note).to_s
    clients = [ { fliip_user_id: @session.fliip_user_id, fliip_service_id: @session.fliip_service_id, note: first_note },
                *semi_prive_member_params ]
    group = SemiPriveGroup.build_from(@session, clients)

    if @session.user.present? && group.save
      return redirect_to new_seance_path, notice: "Semi-privé enregistré : #{group.sessions.size} séances."
    end

    group.validate if @session.user.nil?
    @session, *@semi_prive_members = group.sessions.to_a
    group.sessions.each { |session| explain_allocation_to_define(session) }
    # The group's own errors and the shared ones (time, duration, trainer)
    # show once, at the top of the group; each client's show on their row.
    @semi_prive_errors = group.errors[:base] + BookingPage.semi_prive_shared_errors(@session)
    @semi_prive_errors << OWNER_REQUIRED_MESSAGE if @session.user.nil?

    prepare_booking_page(client_id: @session.fliip_user_id, tab: "session")
    render "bookings/new", status: :unprocessable_content
  end

  # The other clients' rows on Saisir; rows with no client chosen are left out.
  def semi_prive_member_params
    members = params.fetch(:semi_prive, {}).permit(members: %i[fliip_user_id fliip_service_id note]).fetch(:members, {})
    members.values.filter_map do |member|
      next if member[:fliip_user_id].blank?

      { fliip_user_id: member[:fliip_user_id].to_i, fliip_service_id: member[:fliip_service_id].presence&.to_i, note: member[:note].to_s }
    end
  end

  # Where the séance is shown: Saisir's latest séances, Confirmations, or the
  # Service page.
  def saisir_context?
    params[:context] == "saisir"
  end

  def confirmations_context?
    params[:context] == "confirmations"
  end

  # Pages whose séance stays one row after an edit: nothing else on them shows it.
  def listed_context?
    %w[confirmations recentes personnel].include?(params[:context])
  end

  def refuse_destroy
    respond_to do |format|
      format.turbo_stream { render_edit_card(status: :unprocessable_content) }
      format.html { redirect_back fallback_location: confirmations_path, alert: @session.errors.full_messages.to_sentence }
    end
  end

  # The service's default (1 h, or 1 h 30 on a 90-minute service) unless the
  # form sends another duration.
  def submitted_duration
    duration = params.dig(:session, :duration)
    duration.present? ? duration.to_f : @session.default_duration
  end

  def render_edit_card(status: :ok)
    locals = { session: @session, context: params[:context], trainer_id: params[:trainer_id] }
    if request.format.turbo_stream?
      render turbo_stream: turbo_stream.replace(helpers.dom_id(@session), partial: "sessions/edit_card", locals: locals), status: status
    else
      render partial: "sessions/edit_card", locals: locals, status: status
    end
  end

  # The séance's card in its frame (sessions/_seance), as its page shows it:
  # Saisir's latest séances, Confirmations, Séances récentes, or the Service
  # page with its number.
  def render_frame_card
    render partial: "sessions/seance", locals: frame_card_locals
  end

  def frame_card_locals(session = @session)
    context = params[:context].presence
    locals = { session: session, context: context, trainer_id: params[:trainer_id] }
    locals[:number] = Session.numbers_for([ session ])[session.id] unless saisir_context? || personnel_context?
    locals
  end

  # The other cards an edit or a removal changed, drawn again on a list that
  # shows each séance alone (Confirmations, Séances récentes, Activité): the
  # semi-privé's other séances, and the services' other missed séances, which
  # it can turn from Absence to -24h or back (FliipService#sort_absences!). A
  # card not on the page is left alone.
  # Saisir draws its whole list again, and the Service page shows one client.
  def related_cards(partners, sessions: [ @session ])
    return [] unless listed_context?

    services = [ *sessions, *partners ].map(&:fliip_service_id).uniq
    related = Session.where(id: partners.map(&:id)).or(Session.where(fliip_service_id: services, present: [ false, nil ]))
    related.with_associations.where.not(id: @session.id).map do |session|
      turbo_stream.replace(helpers.dom_id(session), partial: "sessions/seance", locals: frame_card_locals(session))
    end
  end

  # After an edit or a delete: the lists, counts and bars that show the séance.
  # A changed date can reorder the Service page's séances and their numbers, so
  # the whole list is drawn again.
  def refreshed_lists
    if listed_context?
      cards = [ turbo_stream.replace(helpers.dom_id(@session), partial: "sessions/seance", locals: frame_card_locals), *related_cards(@session.semi_prive_partners) ]
      return personnel_context? ? [ *cards, *activity_totals_stream(listed_trainer, listed_at) ] : cards
    end

    if saisir_context?
      trainer = recent_trainer
      return turbo_stream.replace("recent_sessions", partial: "bookings/recent_sessions",
                                                     locals: { trainer: trainer, sessions: latest_sessions_of(trainer) })
    end

    service = FliipService.includes(:service_definition, :service_usage_adjustments).find(@session.fliip_service_id)
    numbered = service.numbered_sessions
    ActiveRecord::Associations::Preloader.new(records: numbered.map(&:first), associations: %i[user created_by]).call
    [
      turbo_stream.replace(helpers.dom_id(service, :summary), partial: "fliip_services/summary", locals: { service: service }),
      turbo_stream.replace(helpers.dom_id(service, :sessions), partial: "fliip_services/sessions", locals: { service: service, numbered_sessions: numbered }),
      turbo_stream.update(helpers.dom_id(service, :sessions_count), numbered.size.to_s)
    ]
  end

  # Séances deleted from a list that shows each alone (Confirmations, Séances
  # récentes, Activité): their rows go. On Confirmations their trainer's count
  # drops too, and the trainer's section goes once nothing is left to confirm. Nil
  # elsewhere. A semi-privé's séances share one trainer and time.
  def removed_row_streams(removed = [ @session ])
    rows = removed.map { |session| turbo_stream.remove(helpers.dom_id(session, :item)) }
    return rows if params[:context] == "recentes"
    return [ *rows, *activity_totals_stream(@session.user, @session.occurred_at) ] if personnel_context?
    return unless confirmations_context?

    left = ConfirmationList.left_for(@session.user, PayPeriod.containing(@session.occurred_at.to_date))
    return [ turbo_stream.remove(helpers.dom_id(@session.user, :confirm_section)) ] if left.zero?

    [ *rows, turbo_stream.update(helpers.dom_id(@session.user, :confirm_count), helpers.confirmations_count(left)) ]
  end

  # The staff page the séance was listed on (only one the viewer may see), and
  # when it was, before this edit moved it.
  def listed_trainer
    page_user = User.find_by(id: params[:trainer_id])
    page_user && policy(page_user).show? ? page_user : @session.user
  end

  def listed_at
    @session.occurred_at_before_last_save || @session.occurred_at
  end

  # Saisir lists one trainer's séances: an admin's chosen trainer, else mine.
  def recent_trainer
    chosen = policy(Session).change_owner? && params[:trainer_id].present? ? User.selectable.find_by(id: params[:trainer_id]) : nil
    chosen || current_user
  end

  def new_clients_notice(summary)
    notice = summary.synced.zero? ? "Aucun·e nouveau·elle client·e dans Fliip." : "#{summary.synced} client·e(s) ajouté·e(s) depuis Fliip."
    summary.failed.any? ? "#{notice} #{summary.failed.size} en échec, réessayez plus tard." : notice
  end

  def load_staff
    @staff = policy(Session).change_owner? ? User.selectable.order(:last_name, :first_name) : []
    # The super admin is not selectable, so must pick an employee.
    @owner_required = @staff.any? && @staff.none? { |u| u.id == current_user.id }
  end

  # Keeps this controller's existing response formats.
  def user_not_authorized
    respond_to do |format|
      format.turbo_stream { head :forbidden }
      format.json { head :forbidden }
      format.html { redirect_back fallback_location: confirmations_path, alert: "Non autorisé·e." }
    end
  end

  # Nil when the owner is not selectable, such as a super admin who left
  # the employee blank.
  def chosen_creator_for_create
    return current_user unless policy(Session).change_owner?

    id = params.dig(:session, :user_id).presence || current_user.id
    User.selectable.find_by(id: id)
  end

  def set_session
    @session = Session.includes(semi_prive_group: { sessions: %i[fliip_user fliip_service] }).find(params[:id])
  end

  def parsed_occurred_at_from_params
    d = params.dig(:session, :date).to_s.strip
    t = params.dig(:session, :time).to_s.strip
    return nil if d.blank? || t.blank?

    begin
      date = Date.parse(d)
      if /\A\d{1,2}:\d{2}\z/ === t
        h, m = t.split(":").map(&:to_i)
        Time.zone.local(date.year, date.month, date.day, h, m)
      else
        Time.zone.parse("#{d} #{t}")
      end
    rescue ArgumentError
      nil
    end
  end

  # Someone who can't set allocations is told to contact an admin; admins
  # keep the plain message (they fix it on the Allocations page).
  def explain_allocation_to_define(session)
    return unless session.errors.of_kind?(:base, :allocation_to_define)
    return if policy(ServiceDefinition).bulk_update?

    session.errors.delete(:base, :allocation_to_define)
    session.errors.add(:base, :allocation_to_define, message: Session::ALLOCATION_TO_DEFINE_CONTACT_MESSAGE)
  end
end
