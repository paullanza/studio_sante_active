require "rails_helper"

RSpec.describe "Synchronisation Fliip", type: :request do
  %i[admin super_admin].each do |role|
    context "as #{role == :admin ? 'an admin' : 'the super admin'}" do
      before { sign_in create(:user, role) }

      it "shows both sync jobs and the way to Tâches" do
        get sync_path

        expect(response).to have_http_status(:ok)
        cards = Nokogiri::HTML(response.body).css(".sync-job")
        expect(cards.map { |card| card["id"] }).to eq(%w[fliip-recent-sync-job fliip-full-sync-job])
        expect(response.body).to include(mission_control_jobs_path)
      end

      it "enqueues a full sync instead of running it in the request" do
        expect { post sync_path }.to have_enqueued_job(FliipFullSyncJob)

        expect(response).to redirect_to(sync_path)
        expect(flash[:notice]).to eq("Synchronisation Fliip lancée en arrière-plan.")
      end
    end
  end

  context "while a full sync waits" do
    before do
      row = SolidQueue::Job.insert!({ queue_name: "default", class_name: "FliipFullSyncJob" }, returning: :id)
      SolidQueue::ReadyExecution.create!(job_id: row.first["id"])
      sign_in create(:user, :admin)
    end

    it "turns the button off" do
      get sync_path

      expect(Nokogiri::HTML(response.body).at_css(".sync-manual__open")["disabled"]).to be_present
    end

    it "refuses a second one" do
      expect { post sync_path }.not_to have_enqueued_job(FliipFullSyncJob)

      expect(response).to redirect_to(sync_path)
      expect(flash[:alert]).to eq("Une synchronisation complète est déjà en cours ou en attente.")
    end
  end

  %i[employee manager].each do |role|
    context "as a#{'n' if role == :employee} #{role}" do
      before { sign_in role == :employee ? create(:user) : create(:user, role) }

      it "refuses the page and the full sync" do
        get sync_path
        expect(flash[:alert]).to be_present

        expect { post sync_path }.not_to have_enqueued_job(FliipFullSyncJob)
        expect(flash[:alert]).to be_present
      end
    end
  end

  it "sends signed-out visitors to sign-in" do
    get sync_path

    expect(response).to redirect_to(new_user_session_path)
  end

  it "shows a failing job's error and state" do
    allow(SyncStatus).to receive(:call).and_return([
      SyncStatus::Entry.new(job_class: "FliipRecentSyncJob", last_finished_at: 2.hours.ago,
                            last_failure: SyncStatus::Failure.new(at: 1.hour.ago, message: "FliipApi::PartialSync : 2 échecs"),
                            state: :running),
      SyncStatus::Entry.new(job_class: "FliipFullSyncJob", last_finished_at: nil, last_failure: nil, state: nil)
    ])
    sign_in create(:user, :admin)

    get sync_path

    recent = Nokogiri::HTML(response.body).at_css("#fliip-recent-sync-job")
    expect(recent.css(".badge").map(&:text)).to eq([ "En cours", "En échec" ])
    expect(recent.at_css(".sync-job__error").text).to eq("FliipApi::PartialSync : 2 échecs")
  end
end
