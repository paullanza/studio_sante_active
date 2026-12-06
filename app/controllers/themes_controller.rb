# The « Mode clair / Mode sombre » switch in the « Plus » menu. Saves the
# choice in a cookie, so it holds on this device; until it's used, the new
# layout follows the device's own setting (docs/ui.md, ENG-182).
class ThemesController < ApplicationController
  THEMES = %w[light dark].freeze

  before_action :authenticate_user!

  def update
    skip_authorization # a display preference, the same for every role

    theme = params[:theme].to_s.presence_in(THEMES)
    cookies.permanent[:theme] = { value: theme, same_site: :lax } if theme

    redirect_back_or_to authenticated_root_path
  end
end
