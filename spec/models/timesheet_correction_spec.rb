require "rails_helper"

RSpec.describe TimesheetCorrection do
  # Inside the first kept period: 20 Dec 2026 – 2 Jan 2027.
  before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

  let(:owner) { create(:user) }
  let(:timesheet) { Timesheet.for(owner, PayPeriod.new(PayPeriod::FIRST_KEPT)) }

  def correction(**attrs)
    build(:timesheet_correction, timesheet: timesheet, **attrs)
  end

  describe "validations" do
    it "takes signed hours with up to two decimals, typed with a comma or a point" do
      expect(correction(hours: "1,5")).to be_valid
      expect(correction(hours: "-0.25")).to be_valid
      expect(correction(hours: "+2")).to be_valid
      expect(correction(hours: "-0,25").hours).to eq(BigDecimal("-0.25"))
    end

    it "takes a whole missed week, up to 100 h either way" do
      expect(correction(hours: "40")).to be_valid
      expect(correction(hours: "-100")).to be_valid
    end

    it "refuses 0, more than two decimals, text and more than 100 h either way, in French" do
      expect(correction(hours: "0").tap(&:validate).errors[:hours]).to eq([ "ne peuvent pas être 0" ])
      expect(correction(hours: "1,255")).not_to be_valid
      expect(correction(hours: "beaucoup")).not_to be_valid
      expect(correction(hours: "-100,5").tap(&:validate).errors[:hours]).to eq([ "ne peuvent pas dépasser 100 h" ])
      expect(correction(hours: "101")).not_to be_valid
      expect(correction(hours: "")).not_to be_valid
    end

    it "takes any column, entered or computed, and nothing else" do
      expect(correction(column: "admin")).to be_valid
      expect(correction(column: "speciaux_absent")).to be_valid
      expect(correction(column: "total")).not_to be_valid
    end

    it "needs the day worked, before the timesheet's period" do
      expect(correction(worked_on: Date.new(2026, 12, 19))).to be_valid
      refused = correction(worked_on: Date.new(2026, 12, 20)).tap(&:validate)
      expect(refused.errors.full_messages).to eq([ "Jour travaillé doit être avant la période de cette feuille de temps (avant le 20/12/2026)" ])
      expect(correction(worked_on: nil)).not_to be_valid
    end

    it "needs a note and, for now, an author" do
      expect(correction(note: "  ").tap(&:validate).errors.full_messages).to eq([ "Note ne peut pas être vide" ])
      expect(correction(author: nil)).not_to be_valid
    end

    it "knows a computed column" do
      expect(correction(column: "prive_present")).to be_computed_column
      expect(correction(column: "ceg")).not_to be_computed_column
    end
  end

  describe "#add" do
    it "saves the owner's correction without logging it" do
      added = correction

      expect(added.add(by: owner)).to be(true)
      expect(added).to be_persisted
      expect(timesheet.log_entries).to be_empty
    end

    it "logs a correction someone else adds: day worked, column, hours and note" do
      manager = create(:user, :manager)
      added = correction(author: manager, hours: "-0,5", note: "  Compté deux fois  ")

      added.add(by: manager)

      expect(timesheet.log_entries.sole).to have_attributes(kind: "correction_added", author: manager, day: added.worked_on,
                                                            column: "ceg", after: "-0.5", reason: "Compté deux fois")
    end

    it "saves nothing when refused" do
      refused = correction(hours: "0")

      expect(refused.add(by: owner)).to be(false)
      expect(described_class.count).to eq(0)
    end

    context "on a Transmise timesheet (a super admin's change)" do
      let(:super_admin) { create(:user, :super_admin) }

      before { timesheet.update_columns(status: Timesheet.statuses[:transmise]) }

      it "needs a reason" do
        refused = correction(author: super_admin)

        expect(refused.add(by: super_admin)).to be(false)
        expect(refused.errors.full_messages).to eq([ "Raison ne peut pas être vide" ])
        expect(described_class.count).to eq(0)
      end

      it "saves it with the reason, logged and listed among the changes after transmission" do
        added = correction(author: super_admin)

        expect(added.add(by: super_admin, reason: "Oubli à la transmission")).to be(true)
        expect(timesheet.transmitted_changes.sole).to have_attributes(kind: "transmitted_correction_added", author: super_admin,
                                                                      after: "1.5", reason: "Oubli à la transmission")
      end
    end
  end

  describe "#remove" do
    it "deletes it, logged when the timesheet is someone else's" do
      admin = create(:user, :admin)
      removed = create(:timesheet_correction, :computed, timesheet: timesheet)

      expect(removed.remove(by: admin)).to be(true)
      expect(described_class.exists?(removed.id)).to be(false)
      expect(timesheet.log_entries.sole).to have_attributes(kind: "correction_removed", author: admin, column: "prive_present",
                                                            before: "-1.0", reason: "Séance comptée deux fois")
    end

    it "doesn't log the owner's own" do
      create(:timesheet_correction, timesheet: timesheet).remove(by: owner)

      expect(timesheet.log_entries).to be_empty
    end

    it "needs a reason on a Transmise timesheet, and logs it as a change after transmission" do
      super_admin = create(:user, :super_admin)
      removed = create(:timesheet_correction, timesheet: timesheet)
      timesheet.update_columns(status: Timesheet.statuses[:transmise])

      expect(removed.remove(by: super_admin)).to be(false)
      expect(described_class.exists?(removed.id)).to be(true)

      expect(removed.remove(by: super_admin, reason: "Payée deux fois")).to be(true)
      expect(timesheet.transmitted_changes.sole).to have_attributes(kind: "transmitted_correction_removed", before: "1.5",
                                                                    reason: "Payée deux fois")
    end
  end

  describe "an automatic correction" do
    let(:current) { Timesheet.for(owner, PayPeriod.new(PayPeriod::FIRST_KEPT + PayPeriod::LENGTH)) }

    it "needs no author, unlike one by hand" do
      expect(build(:timesheet_correction, :automatic, timesheet: current)).to be_valid
      expect(correction(author: nil)).not_to be_valid
    end

    it "is only marked removed, so it stops counting but still counts as made, and is logged whoever owns the timesheet" do
      automatic = create(:timesheet_correction, :automatic, timesheet: current)

      expect(automatic.remove(by: owner)).to be(true)

      expect(current.corrections).to be_empty
      expect(automatic.transmitted_timesheet.automatic_corrections_made).to eq([ automatic ])
      expect(current.log_entries.sole).to have_attributes(kind: "automatic_correction_removed", author: owner)
    end
  end
end
