# « Confirmations » (admins): before payroll, an admin checks each séance and
# consultation of a pay period against the signature sheet and confirms it.
# One page lists the period's unconfirmed séances, semi-privé groups and
# consultations by trainer (ConfirmationList); confirmed ones leave the list.
class ConfirmationsController < ApplicationController
  before_action :authenticate_user!

  def index
    authorize :admin, :confirmations?

    load_period_and_filters
    @list = ConfirmationList.new(@period, @filter_params)
    listed = @list.single_sessions
    FliipService.preload_usage(listed.map(&:fliip_service))
    @numbers = Session.numbers_for(listed)
    @earlier = @list.earlier
  end

  # « Confirmer (N) »: the checked séances, semi-privé groups (every séance in
  # each) and consultations, in one go.
  def confirm
    authorize :admin, :confirm?

    back = confirmations_path(params.permit(:periode, :employee_id, :q).to_h)
    session_ids = ids_param(:session_ids)
    group_ids = ids_param(:semi_prive_group_ids)
    consultation_ids = ids_param(:consultation_ids)
    if session_ids.empty? && group_ids.empty? && consultation_ids.empty?
      return redirect_to back, alert: "Rien de sélectionné."
    end

    counts = {
      sessions: Session.confirm(session_ids, by: current_user),
      groups: confirm_groups(group_ids),
      consultations: Consultation.confirm(consultation_ids, by: current_user)
    }
    if counts.values.sum.zero?
      redirect_to back, alert: "Rien à confirmer : la sélection est déjà confirmée."
    else
      redirect_to back, notice: confirmed_notice(counts)
    end
  end

  private

  def load_period_and_filters
    @period = PayPeriod.from_param(params[:periode])
    @periods = PayPeriod.recent
    @periods << @period unless @periods.include?(@period)
    @filter_params = { employee_id: params[:employee_id].presence, q: params[:q].presence }
    # A deactivated trainer stays in the list while their filter is on.
    @staff = User.selectable.or(User.where(id: @filter_params[:employee_id])).order(:first_name, :last_name)
  end

  def ids_param(name)
    Array(params[name]).compact_blank.map(&:to_i).uniq
  end

  # Every unconfirmed séance of each group. Returns how many groups had one.
  def confirm_groups(group_ids)
    return 0 if group_ids.empty?

    pending = Session.unconfirmed.where(semi_prive_group_id: group_ids)
    groups = pending.distinct.count(:semi_prive_group_id)
    Session.confirm(pending.ids, by: current_user)
    groups
  end

  # « 2 séance(s), 1 semi-privé(s) et 1 consultation(s) confirmé(s). »
  def confirmed_notice(counts)
    parts = []
    parts << "#{counts[:sessions]} séance(s)" if counts[:sessions].positive?
    parts << "#{counts[:groups]} semi-privé(s)" if counts[:groups].positive?
    parts << "#{counts[:consultations]} consultation(s)" if counts[:consultations].positive?
    "#{parts.to_sentence} confirmé(s)."
  end
end
