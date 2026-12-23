require "rails_helper"

RSpec.describe SessionPolicy, type: :policy do
  let(:owner)     { create(:user) }
  let(:session_record) { create(:session, user: owner) }
  let(:confirmed) { create(:session, user: owner).tap { |s| s.update_columns(confirmed: true) } }

  # Routes open to every signed-in user.
  let(:open_actions) { %i[create new row refresh_clients] }

  it "lets an owner edit their own session until it is confirmed" do
    expect(described_class.new(owner, session_record)).to permit_only_actions(*open_actions, :edit, :update, :destroy)
    expect(described_class.new(owner, confirmed)).to permit_only_actions(*open_actions)
  end

  it "keeps employees and managers out of other people's sessions" do
    expect(described_class.new(create(:user), session_record)).to permit_only_actions(*open_actions)
    expect(described_class.new(create(:user, :manager), session_record)).to permit_only_actions(*open_actions)
  end

  %i[admin super_admin].each do |role|
    it "lets #{role == :admin ? 'an admin' : 'the super admin'} edit any session and change its trainer" do
      everything = [*open_actions, :edit, :update, :destroy, :change_owner, :book_semi_prive_group, :show_confirmation]

      expect(described_class.new(user_for(role), confirmed)).to permit_only_actions(*everything)
    end
  end

  describe "a séance in a semi-privé" do
    let(:group)   { create(:semi_prive_group, size: 2, trainer: owner) }
    let(:grouped) { group.sessions.first }

    it "lets the owner edit, remove it and delete the group while none of the group is confirmed" do
      expect(described_class.new(owner, grouped)).to permit_only_actions(*open_actions, :edit, :update, :destroy, :destroy_group)
    end

    it "keeps the owner out once another séance of the group is confirmed" do
      group.sessions.last.update_columns(confirmed: true)

      expect(described_class.new(owner, Session.find(grouped.id))).to permit_only_actions(*open_actions)
    end

    it "keeps other employees and managers out" do
      expect(described_class.new(create(:user), grouped)).to permit_only_actions(*open_actions)
      expect(described_class.new(create(:user, :manager), grouped)).to permit_only_actions(*open_actions)
    end

    %i[admin super_admin].each do |role|
      it "lets #{role == :admin ? 'an admin' : 'the super admin'} delete the group, confirmed or not" do
        group.sessions.each { |s| s.update_columns(confirmed: true) }

        expect(described_class.new(user_for(role), Session.find(grouped.id))).to permit_actions(%i[update destroy destroy_group])
      end
    end

    it "offers no group deletion outside a group" do
      expect(described_class.new(owner, session_record)).to forbid_action(:destroy_group)
    end
  end

  it "denies everything to a guest" do
    expect(described_class.new(nil, session_record)).to forbid_all_actions
  end

  describe "#permitted_attributes" do
    it "allows user_id only for admins and the super admin" do
      base = %i[fliip_user_id fliip_service_id present duration note]

      expect(described_class.new(owner, Session)).to permit_attributes(*base)
      expect(described_class.new(owner, Session)).to forbid_attribute(:user_id)
      expect(described_class.new(create(:user, :manager), Session)).to forbid_attribute(:user_id)
      expect(described_class.new(create(:user, :admin), Session)).to permit_attributes(*base, :user_id)
      expect(described_class.new(create(:user, :super_admin), Session)).to permit_attribute(:user_id)
    end
  end

  describe "#book_semi_prive_group?" do
    context "with the timesheet switch off" do
      it "lets only admins and the super admin book semi-privé groups" do
        expect(described_class.new(user_for(:employee), Session)).to forbid_action(:book_semi_prive_group)
        expect(described_class.new(user_for(:manager), Session)).to forbid_action(:book_semi_prive_group)
        expect(described_class.new(user_for(:admin), Session)).to permit_action(:book_semi_prive_group)
        expect(described_class.new(user_for(:super_admin), Session)).to permit_action(:book_semi_prive_group)
      end
    end

    context "with the timesheet switch on" do
      before { FeatureSwitch.turn_on!(:timesheet) }

      %i[employee manager admin super_admin].each do |role|
        it "lets a#{'n' if %i[employee admin].include?(role)} #{role} book semi-privé groups" do
          expect(described_class.new(user_for(role), Session)).to permit_action(:book_semi_prive_group)
        end
      end
    end

    it "denies it to a guest" do
      FeatureSwitch.turn_on!(:timesheet)
      expect(described_class.new(nil, Session)).to forbid_action(:book_semi_prive_group)
    end
  end
end
