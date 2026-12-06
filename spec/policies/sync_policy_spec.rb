require "rails_helper"

RSpec.describe SyncPolicy, type: :policy do
  %i[admin super_admin].each do |role|
    it "permits the sync page, a full sync and Mission Control to #{role == :admin ? 'an admin' : 'the super admin'}" do
      expect(described_class.new(user_for(role), :sync)).to permit_actions(:show, :create, :jobs)
    end
  end

  %i[employee manager].each do |role|
    it "forbids them to a#{'n' if role == :employee} #{role}" do
      expect(described_class.new(user_for(role), :sync)).to forbid_all_actions
    end
  end
end
