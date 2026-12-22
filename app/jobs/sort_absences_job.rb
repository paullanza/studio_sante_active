# Puts one service's Absences and -24h back in date order
# (FliipService#sort_absences!). Queued after a missed séance or an absence
# adjustment is saved or deleted. Idempotent, and a service deleted since is
# skipped.
class SortAbsencesJob < ApplicationJob
  queue_as :default

  def perform(fliip_service_id)
    FliipService.find_by(id: fliip_service_id)&.sort_absences!
  end
end
