require "rails_helper"

RSpec.describe ConfirmationsHelper, type: :helper do
  describe "#confirmations_count" do
    it "says how many rows are left to confirm" do
      expect(helper.confirmations_count(3)).to eq("3 à confirmer")
    end
  end

  describe "#semi_prive_group_item_id" do
    it "names the group's row by the group" do
      group = Timesheet::Group.new(sessions: [ Session.new(semi_prive_group_id: 12) ])

      expect(helper.semi_prive_group_item_id(group)).to eq("semi_prive_group_12_item")
    end
  end
end
