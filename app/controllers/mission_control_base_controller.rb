# Base class for Mission Control's controllers (/jobs): signed-in admins and
# above only, through the sync policy.
class MissionControlBaseController < ApplicationController
  before_action :authenticate_user!
  before_action { authorize :sync, :jobs? }
end
