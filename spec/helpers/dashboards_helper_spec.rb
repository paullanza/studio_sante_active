require "rails_helper"

RSpec.describe DashboardsHelper, type: :helper do
  let(:today) { Date.new(2026, 12, 6) }

  def line(used_percent: 30, time_percent: 50, expire_date: today + 6)
    ServiceWatch::Line.new(service: build(:fliip_service, expire_date: expire_date), time_percent: time_percent,
                           used_percent: used_percent, remaining: 4.0, days_left: 6, last_session_at: nil, flags: [])
  end

  describe "#watch_flag" do
    it "always carries its label" do
      html = Nokogiri::HTML.fragment(helper.watch_flag(:ended))

      expect(html.at_css("span.flag.flag--danger").text).to eq("Terminé, encore actif")
    end
  end

  describe "#pace_bar" do
    it "draws séances used in ProgressHelper's colour, with a tick at time elapsed" do
      svg = Nokogiri::HTML.fragment(helper.pace_bar(line(used_percent: 30, time_percent: 50))).at_css("svg.pace")

      expect(svg.at_css("rect.pace__used")["width"]).to eq("30")
      expect(svg.at_css("rect.pace__used")["class"]).to include("pace__used--warning") # 20 points behind
      expect(svg.at_css("rect.pace__time")["x"]).to eq("49.25")
      expect(svg["aria-label"]).to eq("Séances utilisées 30 %, temps écoulé 50 %")
    end
  end

  describe "#watch_end_label" do
    it "says when the service ends, or ended" do
      expect(helper.watch_end_label(line(expire_date: today + 6), today)).to eq("fin 12/12/2026 · dans 6 j")
      expect(helper.watch_end_label(line(expire_date: today), today)).to eq("fin 06/12/2026 · aujourd'hui")
      expect(helper.watch_end_label(line(expire_date: today - 5), today)).to eq("fin 01/12/2026 · il y a 5 j")
    end
  end

  describe "#activity_delta" do
    it "compares with the 4 weeks before" do
      expect(helper.activity_delta(12, 8)).to include("+4 vs 4 sem. préc.").and include("delta--up")
      expect(helper.activity_delta(5, 8)).to include("−3 vs 4 sem. préc.").and include("delta--down")
      expect(helper.activity_delta(8, 8)).to include("= 4 sem. préc.")
    end
  end
end
