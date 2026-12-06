require "rails_helper"

RSpec.describe SyncStatus do
  before { travel_to Time.zone.local(2026, 12, 6, 12, 0) }

  # Inserted without callbacks: creating a SolidQueue::Job would dispatch it.
  def job(class_name, finished_at: nil, concurrency_key: nil)
    row = SolidQueue::Job.insert!({ queue_name: "default", class_name: class_name, finished_at: finished_at,
                                    concurrency_key: concurrency_key }, returning: :id)
    SolidQueue::Job.find(row.first["id"])
  end

  def fail_job(job, at:, error: { "exception_class" => "FliipApi::PartialSync", "message" => "2 échecs\nligne 2" })
    SolidQueue::FailedExecution.create!(job: job, error: error, created_at: at)
  end

  def entry(job_class = "FliipRecentSyncJob")
    described_class.call.find { |e| e.job_class == job_class }
  end

  it "has one entry per sync job, recent first, and nothing to say when no job ran" do
    expect(described_class.call.map(&:job_class)).to eq(%w[FliipRecentSyncJob FliipFullSyncJob])
    expect(entry).to have_attributes(last_finished_at: nil, last_failure: nil, state: nil, failing?: false)
  end

  it "gives the latest finish of that job class only" do
    job("FliipRecentSyncJob", finished_at: 3.hours.ago)
    job("FliipRecentSyncJob", finished_at: 1.hour.ago)
    job("FliipFullSyncJob", finished_at: 10.minutes.ago)

    expect(entry.last_finished_at).to eq(1.hour.ago)
  end

  it "gives the latest failure with the error's class and first line" do
    fail_job(job("FliipFullSyncJob"), at: 2.days.ago)
    fail_job(job("FliipFullSyncJob"), at: 1.day.ago)

    failure = entry("FliipFullSyncJob").last_failure
    expect(failure.at).to eq(1.day.ago)
    expect(failure.message).to eq("FliipApi::PartialSync : 2 échecs")
  end

  it "is failing only when the failure is newer than the last success" do
    fail_job(job("FliipRecentSyncJob"), at: 2.hours.ago)
    job("FliipRecentSyncJob", finished_at: 1.hour.ago)
    expect(entry).not_to be_failing

    fail_job(job("FliipRecentSyncJob"), at: 10.minutes.ago)
    expect(entry).to be_failing
  end

  it "is running while a worker holds one" do
    # Inserted: a claimed execution's model requires a live worker process.
    SolidQueue::ClaimedExecution.insert!({ job_id: job("FliipRecentSyncJob").id })
    SolidQueue::ReadyExecution.create!(job: job("FliipRecentSyncJob"))

    expect(entry.state).to eq(:running)
  end

  it "is waiting when one is ready or blocked behind the other sync" do
    SolidQueue::ReadyExecution.create!(job: job("FliipRecentSyncJob"))
    SolidQueue::BlockedExecution.create!(job: job("FliipFullSyncJob", concurrency_key: "fliip_sync"), expires_at: 2.hours.from_now)

    expect(entry.state).to eq(:waiting)
    expect(entry("FliipFullSyncJob").state).to eq(:waiting)
  end
end
