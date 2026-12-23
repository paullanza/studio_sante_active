# Helpers shared by the seed steps in db/seeds/: the output (steps, progress
# bars, summary), and the services and dates several steps build séances from.
module SeedSupport
  # Purchase ids Fliip doesn't use, for the four semi-privé clients of
  # db/seeds/semi_prive.rb, whose services other steps book groups on.
  SEMI_PRIVE_PURCHASES = (990_101..990_104).to_a.freeze

  # How many services per pay category the past periods' séances take turns
  # on, so no one client's service takes them all.
  POOL_SIZE = 8

  # Every séance and consultation the steps write has a note starting with this.
  SEED_NOTES = "[seed%".freeze

  BAR_WIDTH = 30
  BATCH_SIZE = 25

  module_function

  # -- Output ---------------------------------------------------------------

  def step(title)
    puts "  #{title}..."
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    puts "  #{title} done (#{elapsed.round(1)}s)."
  end

  # A line under the current step: what it created, or why it didn't.
  def note(message)
    puts "    #{message}"
  end

  # Redraws the bar in place. Output that isn't a terminal (a log, a pipe)
  # gets only the finished bar.
  def progress(current, total)
    return unless $stdout.tty? || current == total

    filled = (current.to_f / total * BAR_WIDTH).round
    print "\r" if $stdout.tty?
    print "    [#{"█" * filled}#{"░" * (BAR_WIDTH - filled)}] #{current}/#{total}"
    puts if current == total
    $stdout.flush
  end

  # Maps over the items, moving a progress bar after each one.
  def map_with_progress(items)
    items.each_with_index.map do |item, index|
      yield(item).tap { progress(index + 1, items.size) }
    end
  end

  # Writes rows with insert_all!, which skips validations and callbacks, in
  # small batches so the bar moves. All or nothing: steps take any row of
  # theirs as "already there", so an interrupted run mustn't leave some.
  def insert_rows(model, rows)
    inserted = 0
    model.transaction do
      rows.each_slice(BATCH_SIZE) do |batch|
        model.insert_all!(batch)
        progress(inserted += batch.size, rows.size)
      end
    end
  end

  def summary
    statuses = Timesheet.group(:status).count

    puts ""
    puts "Seed complete. The database now has:"
    {
      "Staff accounts"        => User.count,
      "Clients"               => FliipUser.count,
      "Services"              => FliipService.count,
      "Allocations"           => ServiceDefinition.count,
      "Séances"               => Session.count,
      "  Seeded séances"      => Session.where("note LIKE ?", SEED_NOTES).count,
      "Semi-privé groups"     => SemiPriveGroup.count,
      "Consultations"         => Consultation.count,
      "  Seeded consultations" => Consultation.where("note LIKE ?", SEED_NOTES).count,
      "Timesheets"            => Timesheet.count,
      **Timesheet::STATUS_LABELS.to_h { |status, label| [ "  #{label}", statuses.fetch(status.to_s, 0) ] },
      "  Entered hours"       => TimesheetEntry.count,
      "  Hours corrections"   => TimesheetCorrection.count,
      "  Notes"               => TimesheetNote.count
    }.each { |label, count| puts "  #{label.ljust(25)} #{count}" }
  end

  # -- Services and dates ---------------------------------------------------

  # `age` is 0 for the period the timesheet opens on, which keeps every row;
  # each past period leaves out a different quarter of them.
  def keep?(index, age)
    age.zero? || (index + age) % 4 != 0
  end

  def at(period, offset, hour)
    day = period.starts_on + offset
    Time.zone.local(day.year, day.month, day.day, hour, 0)
  end

  # One live service per pay category, the same ones every run.
  def pick_services
    service_pool.transform_values(&:first)
  end

  # The `index`-th service of the category's pool, wrapping round.
  def service(category, index)
    pool = service_pool.fetch(category)
    pool[index % pool.size]
  end

  # Up to POOL_SIZE live services per pay category, the same ones every run.
  # Services whose dates cover every kept period (within the séance's
  # 30 days either side) come first, so a past séance would also pass the
  # booking checks; a category with none falls back to any live service.
  def service_pool
    @service_pool ||= begin
      live = FliipService.where(missing_from_fliip_at: nil).where.not(purchase_status: "C")
                         .where.not(fliip_user_id: FliipUser.where.not(missing_from_fliip_at: nil).select(:id))
                         .joins(:service_definition).where.not(service_definitions: { pay_category: nil })
                         .order(:id).includes(:service_definition)
      covering = live.where(start_date: ..(Timesheet.first_period.starts_on + 30), expire_date: (Timesheet.default_period.ends_on - 30)..)
      by_category = ->(relation) { relation.to_a.group_by { |service| service.service_definition.pay_category.to_sym } }
      by_category.call(live).merge(by_category.call(covering)).transform_values { |list| list.first(POOL_SIZE) }
    end
  end
end
