# « Feuille de temps »: the signed-in staff member's timesheet for a pay
# period, the current one by default (Timesheet.period_from_param keeps it
# between the first kept period and the current one).
class TimesheetsController < ApplicationController
  before_action :authenticate_user!

  def show
    # Checked before the timesheet is created, so a refused request stores nothing.
    authorize Timesheet, :mine?

    @timesheet = Timesheet.for(current_user, Timesheet.period_from_param(params[:periode]))
    authorize @timesheet
    @periods = Timesheet.periods
    # PROTOTYPE (throwaway branch): layout variants, development only.
    @variant = (params[:variant].presence_in(PROTOTYPE_VARIANTS.keys) || "A") if Rails.env.development?
  end

  # PROTOTYPE: ?variant= key => name shown in the switcher.
  PROTOTYPE_VARIANTS = { "A" => "Tableur continu", "B" => "Grille et tiroir", "C" => "Feuilles par semaine" }.freeze
end
