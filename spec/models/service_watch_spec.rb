require "rails_helper"

RSpec.describe ServiceWatch do
  let(:today) { Date.new(2026, 12, 6) }
  let(:trainer) { create(:user) }

  before { travel_to Time.zone.local(2026, 12, 6, 12) }

  # A service started `started` days ago that ends in `ends_in` days, with
  # `used` séances recorded as used by an adjustment, out of 10.
  def service(started: 30, ends_in: 60, used: 0, **attrs)
    create(:fliip_service, start_date: today - started, expire_date: today + ends_in, **attrs).tap do |s|
      create(:service_usage_adjustment, :paid_used, fliip_service: s, user: trainer, amount: used) if used.positive?
    end
  end

  def session_on(service, days_ago, user: trainer)
    create(:session, fliip_service: service, user: user,
                     occurred_at: Time.zone.local(2026, 12, 6, 10) - days_ago.days)
  end

  def line(service)
    described_class.new(FliipService.where(id: service.id), today: today).lines.first
  end

  describe ".for_user" do
    it "watches the active services the staff member works on, still in Fliip" do
      mine = service(used: 1)
      other = create(:fliip_service)
      session_on(other, 1, user: create(:user))
      create(:service_usage_adjustment, :paid_used, fliip_service: service(purchase_status: "I"), user: trainer)
      create(:service_usage_adjustment, :paid_used, fliip_service: service(missing_from_fliip_at: 1.day.ago), user: trainer)

      expect(described_class.for_user(trainer, today: today).lines.map(&:service)).to eq([ mine ])
    end
  end

  describe ".for_team" do
    it "watches every service any staff member works on, with who works on it" do
      other = create(:user)
      shared = service(used: 1)
      session_on(shared, 2, user: other)
      create(:fliip_service) # nobody's

      lines = described_class.for_team(today: today).lines

      expect(lines.map(&:service)).to eq([ shared ])
      expect(lines.first.trainer_ids).to contain_exactly(trainer.id, other.id)
    end
  end

  describe ".unattended_count" do
    it "counts active services allowing séances with none in 30 days, studio-wide" do
      session_on(service, 31)
      session_on(service, 30)
      service(service_definition: create(:service_definition, paid_sessions: 0))

      expect(described_class.unattended_count(today: today)).to eq(1)
    end
  end

  describe "#counts_by_trainer and #health_of" do
    it "counts each staff member's services, and splits them by the first flag that applies" do
      other = create(:user)
      session_on(service(started: 50, ends_in: 50, used: 1), 1) # behind
      session_on(service(started: 50, ends_in: 10, used: 8), 1) # ending
      session_on(service(started: 50, ends_in: 50, used: 5), 20) # quiet
      session_on(service(started: 50, ends_in: 50, used: 5), 1)  # on time
      watch = described_class.for_team(today: today)

      expect(watch.counts_by_trainer[trainer.id]).to eq(services: 4, behind: 1, ending: 1, quiet: 1)
      expect(watch.health_of(trainer.id)).to eq(behind: 1, ending: 1, quiet: 1, ok: 1)
      expect(watch.health_of(other.id)).to eq(behind: 0, ending: 0, quiet: 0, ok: 0)
    end
  end

  describe "#lines" do
    it "puts the soonest end date first, so services past their end come first" do
      later = service(ends_in: 90, used: 3)
      ended = service(ends_in: -5, used: 3)
      soon = service(ends_in: 10, used: 3)

      lines = described_class.new(FliipService.all, today: today).lines

      expect(lines.map(&:service)).to eq([ ended, soon, later ])
    end

    it "keeps only the lines a filter matches" do
      behind = service(started: 50, ends_in: 50, used: 1)
      service(started: 50, ends_in: 50, used: 5)
      watch = described_class.new(FliipService.all, today: today)

      expect(watch.lines("retard").map(&:service)).to eq([ behind ])
      expect(watch.count("retard")).to eq(1)
      expect(watch.count).to eq(2)
      expect(watch.lines("inconnu").size).to eq(2)
    end

    it "counts almost and fully used services under « epuises »" do
      service(started: 50, ends_in: 50, used: 8)
      service(started: 50, ends_in: 50, used: 10)

      expect(described_class.new(FliipService.all, today: today).count("epuises")).to eq(2)
    end

    it "runs the same number of queries whatever the number of services" do
      2.times { session_on(service(used: 2), 3) }
      few = count_queries { described_class.new(FliipService.all, today: today).lines }
      3.times { session_on(service(used: 2), 3) }
      many = count_queries { described_class.new(FliipService.all, today: today).lines }

      expect(many).to eq(few)
    end
  end

  describe "flags" do
    it "flags a service past its end date that Fliip still says is active" do
      expect(line(service(ends_in: -1, used: 9)).flags).to include(:ended)
    end

    it "flags a service ending within 30 days, not one ending later" do
      expect(line(service(ends_in: 30, used: 3)).flags).to include(:ending)
      expect(line(service(ends_in: 31, used: 3)).flags).not_to include(:ending)
    end

    it "flags séances trailing time elapsed by 15 points or more" do
      # 50 % of the time elapsed.
      expect(line(service(started: 50, ends_in: 50, used: 3)).flags).to include(:behind) # 30 %
      expect(line(service(started: 50, ends_in: 50, used: 4)).flags).not_to include(:behind) # 40 %
    end

    it "flags a service with no séance for more than 14 days" do
      quiet = service(used: 1)
      session_on(quiet, 15)
      recent = service(used: 1)
      session_on(recent, 14)

      expect(line(quiet).flags).to include(:quiet)
      expect(line(recent).flags).not_to include(:quiet)
    end

    it "counts from the start date while a service has no séance yet" do
      expect(line(service(started: 14)).flags).not_to include(:quiet)
      expect(line(service(started: 15)).flags).to include(:quiet)
    end

    it "flags 2 séances or fewer left, and none left" do
      expect(line(service(used: 8)).flags).to include(:low)
      expect(line(service(used: 7)).flags).not_to include(:low)
      expect(line(service(used: 10)).flags).to include(:used_up)
      expect(line(service(used: 10)).flags).not_to include(:low)
    end

    it "leaves séance flags off until the allocation is set" do
      watched = line(service(started: 50, ends_in: 50, service_definition: create(:service_definition, paid_sessions: nil)))

      expect(watched.flags).not_to include(:behind, :low, :used_up)
      expect(watched.remaining).to be_nil
    end
  end

  describe ".preload_clients" do
    it "loads the clients of the given lines only" do
      service(used: 1)
      lines = described_class.new(FliipService.all, today: today).lines

      expect(lines.first.service.association(:fliip_user)).not_to be_loaded
      described_class.preload_clients(lines)
      expect(lines.first.service.association(:fliip_user)).to be_loaded
    end
  end

  describe "Line#needed_per_week" do
    it "spreads the séances left over the weeks to the end date" do
      expect(line(service(ends_in: 28, used: 2)).needed_per_week).to eq(2.0) # 8 over 4 weeks
    end

    it "is nil once the end date has passed or nothing is left" do
      expect(line(service(ends_in: -3, used: 2)).needed_per_week).to be_nil
      expect(line(service(used: 10)).needed_per_week).to be_nil
    end
  end

  def count_queries(&block)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end
