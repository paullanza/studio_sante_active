require "rails_helper"

RSpec.describe "Themes", type: :request do
  let(:user) { create(:user) }

  describe "PATCH /theme" do
    context "when signed in" do
      before { sign_in user }

      it "saves light mode and goes back to the page" do
        patch theme_path, params: { theme: "light" }, headers: { "HTTP_REFERER" => my_services_url }

        expect(cookies[:theme]).to eq("light")
        expect(response).to redirect_to(my_services_url)
      end

      it "saves dark mode" do
        patch theme_path, params: { theme: "dark" }

        expect(cookies[:theme]).to eq("dark")
        expect(response).to redirect_to(authenticated_root_path)
      end

      it "ignores an unknown mode" do
        patch theme_path, params: { theme: "rose" }

        expect(cookies[:theme]).to be_blank
        expect(response).to redirect_to(authenticated_root_path)
      end

      it "marks the page with the chosen mode" do
        patch theme_path, params: { theme: "light" }
        get my_services_path

        expect(Nokogiri::HTML(response.body).at_css("html")["data-theme"]).to eq("light")
      end
    end

    context "when signed out" do
      it "sends to sign in" do
        patch theme_path, params: { theme: "light" }

        expect(response).to redirect_to(new_user_session_path)
        expect(cookies[:theme]).to be_blank
      end
    end
  end
end
