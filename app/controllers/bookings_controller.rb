# « Saisir »: log a séance (or a consultation) on one page with two tabs.
class BookingsController < ApplicationController
  include BookingPage

  before_action :authenticate_user!

  def new
    authorize :booking

    prepare_booking_page(client_id: params[:fliip_user_id], tab: params[:tab],
                         service_id: params[:fliip_service_id], trainer_id: params[:trainer_id])
  end

  # One of a semi-privé's other clients on Saisir, in its own frame: the
  # client search, or the chosen client and their semi-privé services.
  def member
    authorize :booking

    index = params[:index].to_i.clamp(SEMI_PRIVE_EXTRA_ROWS.min, SEMI_PRIVE_EXTRA_ROWS.max)
    client = params[:fliip_user_id].present? ? FliipUser.find_by(id: params[:fliip_user_id]) : nil
    render partial: "bookings/semi_prive_member", locals: { row: semi_prive_row(index, client) }
  end
end
