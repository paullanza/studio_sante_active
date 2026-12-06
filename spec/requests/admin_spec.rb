require "rails_helper"

RSpec.describe "Admin", type: :request do
  describe "who admins can see" do
    let!(:employee)    { create(:user) }
    let!(:super_admin) { create(:user, :super_admin) }

    # Dropdowns are only visible in the markup.
    it "hides the super admin from an admin's staff filters" do
      sign_in create(:user, :admin)

      get session_confirmations_path
      expect(response.body).not_to include(%(value="#{super_admin.id}"))
      get consultation_confirmations_path
      expect(response.body).not_to include(%(value="#{super_admin.id}"))
    end

    it "keeps the super admin out of employee filters, even their own" do
      sign_in super_admin

      get session_confirmations_path
      expect(response.body).to include(%(value="#{employee.id}"))
      expect(response.body).not_to include(%(value="#{super_admin.id}"))
    end
  end
end
