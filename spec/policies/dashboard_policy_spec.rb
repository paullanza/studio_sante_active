require "rails_helper"

RSpec.describe DashboardPolicy, type: :policy do
  it "shows an employee their own dashboard only" do
    expect(described_class.new(user_for(:employee), :dashboard)).to permit_only_actions(:show)
  end

  it "adds the team to a manager's" do
    expect(described_class.new(user_for(:manager), :dashboard)).to permit_only_actions(:show, :team)
  end

  %i[admin super_admin].each do |role|
    it "adds the team and administration to a #{role}'s" do
      expect(described_class.new(user_for(role), :dashboard)).to permit_only_actions(:show, :team, :administration)
    end
  end

  it "denies it to a guest" do
    expect(described_class.new(nil, :dashboard)).to forbid_all_actions
  end
end
