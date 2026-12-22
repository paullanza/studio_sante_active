require "rails_helper"

# The rule is FliipService#sort_absences! (spec/models/fliip_service_spec.rb).
RSpec.describe SortAbsencesJob, type: :job do
  include ActiveJob::TestHelper

  let(:service) { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 12, free_sessions: 2)) }

  def missed(days_ago)
    create(:session, fliip_service: service, present: false, occurred_at: days_ago.days.ago.change(min: 0))
  end

  it "makes an older missed séance logged late the Absence, and the newest one the -24h" do
    perform_enqueued_jobs do
      second, third = missed(5), missed(3)
      first = missed(8)

      expect([ first, second, third ].map { |session| session.reload.outcome }).to eq(%i[absence absence moins24])
    end
  end

  it "skips a service deleted since" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end
end
