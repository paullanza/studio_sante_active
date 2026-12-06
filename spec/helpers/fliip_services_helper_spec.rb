require "rails_helper"

RSpec.describe FliipServicesHelper, type: :helper do
  describe "#fmt1" do
    it "formats with one decimal" do
      expect(helper.fmt1(2)).to eq("2.0")
      expect(helper.fmt1(nil)).to eq("0.0")
    end
  end

  describe "paid progress" do
    let(:definition) { create(:service_definition, paid_sessions: 4, free_sessions: 2) }
    let(:svc)        { create(:fliip_service, service_definition: definition) }

    it "is complete once every paid session is used" do
      create(:service_usage_adjustment, fliip_service: svc, kind: :paid_used, amount: 4)

      expect(helper.paid_progress_complete?(svc, 100)).to be true
      expect(helper.paid_progress_label(svc, 100)).to eq("Complet - 4.0/4.0 100%")
      expect(helper.paid_progress_bg_class(svc, 100, 10)).to eq("bg-success")
    end

    it "otherwise shows the compact usage and the discrepancy color" do
      create(:service_usage_adjustment, fliip_service: svc, kind: :paid_used, amount: 1)

      expect(helper.paid_progress_complete?(svc, 25)).to be false
      expect(helper.paid_progress_label(svc, 25)).to eq("1.0/4.0 [0.0/2.0 absences] • 25%")
      expect(helper.paid_progress_bg_class(svc, 25, 80)).to eq("bg-danger")
    end

    it "is never complete without an allowance" do
      expect(helper.paid_progress_complete?(create(:fliip_service, :without_definition), 100)).to be false
    end
  end

  describe "#service_bar" do
    it "puts the label and percentage above a bar capped at 100 %" do
      html = Nokogiri::HTML.fragment(helper.service_bar("Séances", 120, "bg-secondary"))

      expect(html.at_css(".service-bar__label").text).to eq("Séances120 %")
      expect(html.at_css(".progress")["aria-valuenow"]).to eq("120")
      expect(html.at_css(".progress-bar")["class"]).to eq("progress-bar bg-secondary")
      expect(html.at_css(".progress-bar")["style"]).to eq("width: 100%")
    end

    it "puts « label · % » on the left and the aside on the right" do
      html = Nokogiri::HTML.fragment(helper.service_bar("Temps", 5, "bg-primary", aside: "362 jours restants"))
      spans = html.css(".service-bar__label > span")

      expect(spans.map(&:text)).to eq([ "Temps · 5 %", "362 jours restants" ])
    end
  end
end
