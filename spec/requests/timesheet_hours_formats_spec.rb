require "rails_helper"

RSpec.describe "Timesheet hours format", type: :request do
  let(:employee) { create(:user) }

  describe "PATCH /feuille-de-temps/affichage" do
    it "sends to sign in when signed out" do
      patch timesheet_hours_format_path, params: { format_heures: "hhmm" }

      expect(response).to redirect_to(new_user_session_path)
      expect(cookies[:timesheet_hours]).to be_blank
    end

    context "with the timesheet_hhmm switch on" do
      before do
        FeatureSwitch.turn_on!(:timesheet)
        FeatureSwitch.turn_on!(:timesheet_hhmm)
        sign_in employee
      end

      it "saves hh:mm on this device and goes back to the timesheet" do
        patch timesheet_hours_format_path, params: { format_heures: "hhmm" },
                                           headers: { "HTTP_REFERER" => timesheet_url(periode: "2026-12-20") }

        expect(cookies[:timesheet_hours]).to eq("hhmm")
        expect(response).to redirect_to(timesheet_url(periode: "2026-12-20"))
      end

      it "saves decimal" do
        patch timesheet_hours_format_path, params: { format_heures: "decimal" }

        expect(cookies[:timesheet_hours]).to eq("decimal")
        expect(response).to redirect_to(timesheet_path)
      end

      it "ignores an unknown format" do
        patch timesheet_hours_format_path, params: { format_heures: "minutes" }

        expect(cookies[:timesheet_hours]).to be_blank
        expect(response).to redirect_to(timesheet_path)
      end
    end

    context "with the timesheet_hhmm switch off" do
      before { FeatureSwitch.turn_on!(:timesheet) }

      it "refuses an employee" do
        sign_in employee
        patch timesheet_hours_format_path, params: { format_heures: "hhmm" }

        expect(flash[:alert]).to eq("Non autorisé·e.")
        expect(cookies[:timesheet_hours]).to be_blank
      end

      it "lets an admin choose" do
        sign_in create(:user, :admin)
        patch timesheet_hours_format_path, params: { format_heures: "hhmm" }

        expect(cookies[:timesheet_hours]).to eq("hhmm")
      end
    end
  end
end
