require "rails_helper"

RSpec.describe StaffOverview do
  # Thursday 26 Nov 2026: the period 22 Nov – 5 Dec; the week began Monday 23 Nov.
  before { travel_to Time.zone.local(2026, 11, 26, 12, 0) }

  let(:trainer) { create(:user) }
  let(:period) { PayPeriod.current }
  let(:service) do
    create(:fliip_service, purchase_status: "A", expire_date: 20.days.from_now.to_date,
                           service_definition: create(:service_definition, paid_sessions: 200, free_sessions: 50))
  end

  def seance(time, **attrs)
    create(:session, fliip_service: service, user: trainer, **attrs).tap { |s| s.update_columns(occurred_at: time) }
  end

  def row
    described_class.new([ trainer ], period).rows.first
  end

  it "counts the period's séances by outcome, hours, consultations and sales" do
    seance(Time.zone.local(2026, 11, 23, 9, 0))
    seance(Time.zone.local(2026, 11, 23, 10, 0), duration: 0.5)
    seance(Time.zone.local(2026, 11, 24, 9, 0), present: false)
    seance(Time.zone.local(2026, 11, 20, 9, 0))
    create(:consultation, user: trainer, occurred_at: Time.zone.local(2026, 11, 24, 15, 0))
    create(:consultation, user: trainer, occurred_at: Time.zone.local(2026, 11, 25, 15, 0)).update_columns(fliip_service_id: service.id)

    expect(row).to have_attributes(chargees: 2, absences: 1, moins24: 0, hours: 2.5, consultations: 2, sales: 1)
  end

  it "takes a calendar month as well as a pay period" do
    seance(Time.zone.local(2026, 11, 1, 0, 30))
    seance(Time.zone.local(2026, 11, 30, 23, 30), present: false)
    seance(Time.zone.local(2026, 10, 31, 23, 30))

    month_row = described_class.new([ trainer ], CalendarMonth.current).rows.first

    expect(month_row.sessions).to eq(2)
  end

  it "gives the -24h séances' share of the period's séances" do
    3.times { |i| seance(Time.zone.local(2026, 11, 23, 9 + i, 0)) }
    seance(Time.zone.local(2026, 11, 24, 9, 0)).update_columns(session_type: "paid", present: false)

    expect(row).to have_attributes(moins24: 1, moins24_percent: 25)
  end

  describe "services today" do
    def worked(**attrs)
      create(:fliip_service, **attrs).tap { |s| create(:service_usage_adjustment, :free_bonus, fliip_service: s, user: trainer) }
    end

    # Half the time gone with 10 séances allowed and none used: behind.
    def behind_attrs
      { start_date: 50.days.ago.to_date, expire_date: 50.days.from_now.to_date,
        service_definition: create(:service_definition, paid_sessions: 10) }
    end

    it "counts their suspended services, not flagged ones or someone else's" do
      worked(purchase_status: "S")
      worked(purchase_status: "S", missing_from_fliip_at: 1.day.ago)
      worked(purchase_status: "S", fliip_user: create(:fliip_user, :missing_from_fliip))
      create(:fliip_service, purchase_status: "S")

      expect(row.suspended).to eq(1)
    end

    it "counts their active services behind pace, whatever the period" do
      worked(**behind_attrs)
      worked(**behind_attrs, purchase_status: "S")
      worked(**behind_attrs, purchase_status: "C")
      on_pace = worked(start_date: 50.days.ago.to_date, expire_date: 50.days.from_now.to_date)
      create(:service_usage_adjustment, :paid_used, amount: 5, fliip_service: on_pace, user: trainer)
      worked(**behind_attrs, missing_from_fliip_at: 1.day.ago)

      expect(described_class.new([ trainer ], CalendarMonth.current.previous.previous).rows.first.behind).to eq(1)
    end

    it "counts a shared service for each trainer" do
      shared = worked(purchase_status: "S")
      other = create(:user)
      create(:service_usage_adjustment, fliip_service: shared, user: other)

      expect(described_class.new([ trainer, other ], period).rows.map(&:suspended)).to eq([ 1, 1 ])
    end
  end

  describe "renewals" do
    let(:month) { CalendarMonth.current } # November 2026
    let(:client) { create(:fliip_user) }

    def ending(expire_date, **attrs)
      create(:fliip_service, **{ fliip_user: client, start_date: expire_date - 90, expire_date: expire_date }.merge(attrs))
        .tap { |s| create(:service_usage_adjustment, fliip_service: s, user: trainer) }
    end

    def month_row
      described_class.new([ trainer ], month).rows.first
    end

    it "counts their services ending in the month, not cancelled or flagged ones" do
      ending(Date.new(2026, 11, 1))
      ending(Date.new(2026, 11, 30), purchase_status: "I")
      ending(Date.new(2026, 12, 1))
      ending(Date.new(2026, 11, 15), purchase_status: "C")
      ending(Date.new(2026, 11, 15), missing_from_fliip_at: 1.day.ago)

      expect(month_row).to have_attributes(renewals_due: 2, renewed: 0)
    end

    {
      "30 days before the end" => [ -30, true ],
      "31 days before the end" => [ -31, false ],
      "60 days after the end" => [ 60, true ],
      "61 days after the end" => [ 61, false ]
    }.each do |label, (offset, renewed)|
      it "#{renewed ? 'renews' : "doesn't renew"} with a service starting #{label}" do
        ended = ending(Date.new(2026, 11, 15))
        create(:fliip_service, fliip_user: client, start_date: ended.expire_date + offset, expire_date: ended.expire_date + 365)

        expect(month_row.renewed).to eq(renewed ? 1 : 0)
      end
    end

    it "counts a renewal whoever works it, but not a cancelled or older service" do
      # A short service: the older one starts inside the window, but before it.
      ended = ending(Date.new(2026, 11, 15), start_date: Date.new(2026, 11, 1))
      create(:fliip_service, fliip_user: client, start_date: Date.new(2026, 10, 25), expire_date: Date.new(2027, 1, 25))
      create(:fliip_service, :cancelled, fliip_user: client, start_date: ended.expire_date + 1)
      expect(month_row.renewed).to eq(0)

      later = create(:fliip_service, fliip_user: client, start_date: ended.expire_date + 1, expire_date: ended.expire_date + 180)
      create(:service_usage_adjustment, fliip_service: later, user: create(:user))

      expect(month_row).to have_attributes(renewals_due: 1, renewed: 1)
    end

    it "keeps a fixed number of queries whatever the number of staff" do
      count_for = lambda do |users|
        n = 0
        counter = ->(*, payload) { n += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
          described_class.new(users, month).rows
        end
        n
      end
      ending(Date.new(2026, 11, 15))
      one = count_for.call([ trainer ])
      others = create_list(:user, 3).each do |user|
        create(:service_usage_adjustment, fliip_service: create(:fliip_service, purchase_status: "S"), user: user)
        create(:service_usage_adjustment, fliip_service: create(:fliip_service, expire_date: Date.new(2026, 11, 20)), user: user)
      end

      expect(count_for.call([ trainer, *others ])).to eq(one)
    end
  end

  it "builds the séances-per-week trend, oldest week first" do
    seance(Time.zone.local(2026, 11, 24, 9, 0))
    seance(Time.zone.local(2026, 11, 17, 9, 0))
    seance(Time.zone.local(2026, 11, 18, 9, 0))

    expect(row.trend.last(2)).to eq([ 2, 1 ])
    expect(row.trend.size).to eq(8)
  end

  describe "flags" do
    def trend_row(trend, last_days_ago: 1)
      StaffOverview::Row.new(user: trainer, chargees: 0, absences: 0, moins24: 0, hours: 0, consultations: 0, sales: 0,
                             suspended: 0, behind: 0, renewals_due: 0, renewed: 0,
                             last_session_at: last_days_ago && last_days_ago.days.ago,
                             unconfirmed: 0, trend: trend)
    end

    it "flags someone who usually trains and hasn't for more than 7 days" do
      expect(trend_row([ 5, 5, 5, 5, 5, 5, 0, 0 ], last_days_ago: 9)).to be_inactive
      expect(trend_row([ 5, 5, 5, 5, 5, 5, 5, 5 ], last_days_ago: 7)).not_to be_inactive
    end

    it "never flags someone who doesn't usually train" do
      expect(trend_row([ 0, 1, 0, 0, 1, 0, 0, 0 ], last_days_ago: 30)).not_to be_inactive
      expect(trend_row([ 0, 0, 0, 0, 0, 0, 0, 0 ], last_days_ago: nil)).not_to be_inactive
    end

    it "flags a falling trend: the last 2 weeks under 70 % of the 6 before" do
      falling = trend_row([ 12, 12, 11, 12, 13, 12, 6, 4 ])
      expect(falling).to be_falling
      expect(falling.falling_label).to eq("12 → 5 / sem.")
      expect(trend_row([ 12, 12, 11, 12, 13, 12, 10, 9 ])).not_to be_falling
      expect(trend_row([ 1, 1, 1, 1, 1, 1, 0, 0 ])).not_to be_falling
    end
  end

  describe StaffOverview::Window do
    it "covers the last N days up to today, and the same number just before" do
      window = described_class.last(28, today: Date.new(2026, 12, 6))

      expect([ window.starts_on, window.ends_on ]).to eq([ Date.new(2026, 11, 9), Date.new(2026, 12, 6) ])
      expect([ window.previous.starts_on, window.previous.ends_on ]).to eq([ Date.new(2026, 10, 12), Date.new(2026, 11, 8) ])
    end
  end
end
