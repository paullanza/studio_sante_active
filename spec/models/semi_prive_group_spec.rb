require "rails_helper"

RSpec.describe SemiPriveGroup, type: :model do
  let(:semi_prive) { create(:service_definition, :semi_prive, paid_sessions: 10, free_sessions: 1) }
  let(:trainer)    { create(:user) }
  let(:services)   { create_list(:fliip_service, 4, service_definition: semi_prive) }
  let(:template) do
    Session.new(user: trainer, created_by: trainer, occurred_at: Time.current.change(min: 0), duration: 1.0, present: true, note: "Groupe")
  end

  def clients_for(list, notes: [])
    list.each_with_index.map { |service, i| { fliip_user_id: service.fliip_user_id, fliip_service_id: service.id, note: notes[i] } }
  end

  def book(list, from: template)
    described_class.build_from(from, clients_for(list))
  end

  describe "creating a group" do
    it "saves one séance per client, sharing the trainer, time, duration and presence" do
      group = book(services.first(3))

      expect { group.save! }.to change(Session, :count).by(3)
      expect(group.sessions.map(&:fliip_user_id)).to eq(services.first(3).map(&:fliip_user_id))
      shared = group.sessions.map { |s| [ s.user_id, s.occurred_at, s.duration, s.present, s.confirmed ] }.uniq
      expect(shared).to eq([ [ trainer.id, template.occurred_at, 1.0, true, false ] ])
    end

    it "gives each client's séance their own note, not the template's" do
      group = described_class.build_from(template, clients_for(services.first(3), notes: [ "Genou", "", nil ]))
      group.save!

      expect(group.sessions.map(&:note)).to eq([ "Genou", nil, nil ])
    end

    it "takes 2 to 4 clients" do
      expect(book(services.first(2))).to be_valid
      expect(book(services)).to be_valid

      alone = book(services.first(1))
      expect(alone).not_to be_valid
      expect(alone.errors[:base]).to include(SemiPriveGroup::SIZE_MESSAGE)

      five = book(services + [ create(:fliip_service, service_definition: semi_prive) ])
      expect(five).not_to be_valid
      expect(five.errors[:base]).to include(SemiPriveGroup::SIZE_MESSAGE)
    end

    it "refuses the same client twice" do
      second_service = create(:fliip_service, service_definition: semi_prive, fliip_user: services.first.fliip_user)
      group = book([ services.first, second_service ])

      expect(group).not_to be_valid
      expect(group.errors[:base]).to include(SemiPriveGroup::DISTINCT_CLIENTS_MESSAGE)
    end

    it "refuses séances that don't share their time" do
      group = book(services.first(2))
      group.sessions.last.occurred_at += 1.hour

      expect(group).not_to be_valid
      expect(group.errors[:base]).to include(SemiPriveGroup::SHARED_VALUES_MESSAGE)
    end

    it "refuses a client's service that isn't semi-privé, on that client's séance" do
      private_service = create(:fliip_service)
      group = book([ services.first, private_service ])

      expect { group.save }.not_to change(Session, :count)
      expect(group.sessions.last.errors[:fliip_service_id]).to include(Session::NOT_SEMI_PRIVE_MESSAGE)
      expect(group.sessions.first.errors).to be_empty
    end

    it "saves nothing when one client's séance fails its usual checks, and keeps the error on that séance" do
      create(:service_usage_adjustment, fliip_service: services.second, kind: :paid_used, amount: 10)
      group = book(services.first(3))

      expect { group.save }.not_to change(Session, :count)
      expect(SemiPriveGroup.count).to eq(0)
      expect(group.sessions.second.errors[:base]).to include("Aucune séance payante disponible pour ce service.")
      expect(group.sessions.first.errors).to be_empty
      expect(group.sessions.third.errors).to be_empty
    end

    it "saves nothing when a client's service was removed from Fliip" do
      services.third.update!(missing_from_fliip_at: 1.day.ago)
      group = book(services.first(3))

      expect { group.save }.not_to change(Session, :count)
      expect(group.sessions.third.errors[:base]).to include("Ce service a été retiré de Fliip. Impossible de créer une séance.")
    end
  end

  describe "outcomes" do
    it "chooses each séance's outcome from its own service's counts" do
      # The second client has no absence left: -24h; the first uses an absence.
      create(:service_usage_adjustment, fliip_service: services.second, kind: :free_used, amount: 1)
      template.present = false
      group = book(services.first(2))
      group.save!

      expect(group.sessions.map(&:outcome)).to eq(%i[absence moins24])
    end

    it "records every séance present when the group is present" do
      group = book(services.first(2))
      group.save!

      expect(group.sessions.map(&:outcome)).to eq(%i[chargee chargee])
    end
  end

  it "deletes its séances with it" do
    group = book(services.first(2))
    group.save!

    expect { group.destroy }.to change(Session, :count).by(-2)
  end

  it "leaves each séance to be confirmed on its own" do
    group = book(services.first(2))
    group.save!

    expect(Session.confirm([ group.sessions.first.id ], by: create(:user, :admin))).to eq(1)
    expect(group.sessions.map { |s| s.reload.confirmed? }).to eq([ true, false ])
  end
end
