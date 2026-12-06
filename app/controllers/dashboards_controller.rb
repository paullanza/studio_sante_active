# The dashboard: every role's landing page. It shows the services to follow,
# each with its flags (ServiceWatch), the count tiles that filter them
# (?filtre=) and the last 4 weeks of séances against the 4 weeks before.
class DashboardsController < ApplicationController
  before_action :authenticate_user!
  layout "studio"

  WINDOW_DAYS = 28

  def show
    authorize :dashboard, :show?

    @filter = ServiceWatch.filter_key(params[:filtre])
    @watch = ServiceWatch.for_user(current_user)
    @lines = @watch.lines(@filter)

    window = StaffOverview::Window.last(WINDOW_DAYS)
    @activity = StaffOverview.new([ current_user ], window).rows.first
    @previous_activity = StaffOverview.new([ current_user ], window.previous, today: window.previous.ends_on).rows.first
  end
end
