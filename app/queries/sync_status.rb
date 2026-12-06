# What Solid Queue knows about each Fliip sync job (docs/adr/0001-fliip-sync-jobs.md):
# when one last finished, its last failure, and whether one is running or
# waiting now. Read straight from Solid Queue's tables, which share the app's
# database. Finished jobs are cleared after a day (SolidQueue.clear_finished_jobs_after,
# config/recurring.yml); failures stay until retried or discarded in Mission Control.
class SyncStatus
  JOBS = %w[FliipRecentSyncJob FliipFullSyncJob].freeze

  Failure = Data.define(:at, :message)

  # state: :running (claimed by a worker), :waiting (ready, or blocked behind
  # the other sync's concurrency key) or nil.
  Entry = Data.define(:job_class, :last_finished_at, :last_failure, :state) do
    # The latest run failed: its failure is newer than the last success.
    def failing?
      last_failure.present? && (last_finished_at.nil? || last_failure.at > last_finished_at)
    end
  end

  def self.call
    JOBS.map { |job_class| new(job_class).entry }
  end

  def initialize(job_class)
    @job_class = job_class
  end

  def entry
    Entry.new(job_class: @job_class, last_finished_at: last_finished_at, last_failure: last_failure, state: state)
  end

  private

  def jobs
    SolidQueue::Job.where(class_name: @job_class)
  end

  def last_finished_at
    jobs.maximum(:finished_at)
  end

  def last_failure
    failed = SolidQueue::FailedExecution.where(job_id: jobs.select(:id)).order(created_at: :desc).first
    return unless failed

    Failure.new(at: failed.created_at, message: first_line(failed))
  end

  def first_line(failed)
    error = failed.error.is_a?(Hash) ? failed.error : {}
    message = error["message"].to_s.lines.first.to_s.strip
    [ error["exception_class"], message.presence ].compact.join(" : ").truncate(200)
  end

  def state
    if execution?(SolidQueue::ClaimedExecution)
      :running
    elsif execution?(SolidQueue::ReadyExecution) || execution?(SolidQueue::BlockedExecution)
      :waiting
    end
  end

  def execution?(model)
    model.where(job_id: jobs.select(:id)).exists?
  end
end
