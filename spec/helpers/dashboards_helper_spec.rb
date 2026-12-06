require "rails_helper"

RSpec.describe DashboardsHelper, type: :helper do
  let(:today) { Date.new(2026, 12, 6) }

  def line(used_percent: 30, time_percent: 50, expire_date: today + 6)
    ServiceWatch::Line.new(service: build(:fliip_service, expire_date: expire_date), trainer_ids: [], time_percent: time_percent,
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

  describe "#health_bar" do
    it "stacks a staff member's services by part, adding up to all of them" do
      svg = Nokogiri::HTML.fragment(helper.health_bar(behind: 1, ending: 0, quiet: 1, ok: 2)).at_css("svg.health")

      expect(svg.css("rect").map { |r| [ r["class"], r["x"], r["width"] ] }).to eq([
        [ "health__behind", "0.0", "25.0" ], [ "health__quiet", "25.0", "25.0" ], [ "health__ok", "50.0", "50.0" ]
      ])
      expect(svg["aria-label"]).to eq("1 en retard, 0 se terminent, 1 sans séance, 2 à l'heure")
    end

    it "says so when there's no active service" do
      expect(helper.health_bar(behind: 0, ending: 0, quiet: 0, ok: 0)).to include("Aucun service actif")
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
