# The « Décimal / hh:mm » switch on « Feuille de temps » (ENG-231). Saves the
# choice in a cookie, so it holds on this device across pages and visits,
# like the « Plus » menu's theme switch. It changes only how hours read
# (TimesheetsHelper#timesheet_hours): entry and the CSV stay decimal.
class TimesheetHoursFormatsController < ApplicationController
  FORMATS = %w[decimal hhmm].freeze
  COOKIE = :timesheet_hours

  before_action :authenticate_user!

  def update
    authorize Timesheet, :choose_hours_format?

    format = params[:format_heures].to_s.presence_in(FORMATS)
    cookies.permanent[COOKIE] = { value: format, same_site: :lax } if format

    redirect_back_or_to timesheet_path
  end
end
