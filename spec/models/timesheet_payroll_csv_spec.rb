require "rails_helper"
require "csv"

RSpec.describe TimesheetPayrollCsv do
  let(:period) { PayPeriod.new(Date.new(2026, 12, 20)) }
  let(:user) { build_stubbed(:user, first_name: "Julie", last_name: "Tremblay") }
  # Whatever Timesheet#payroll_weeks gives is what goes out: hours
  # corrections added to week 1 there reach both files.
  let(:timesheet) do
    instance_double(Timesheet, user: user, status_label: "Vérifiée", totals_only!: nil,
                               payroll_weeks: [ Timesheet::Hours.new(admin: 1.25, prive_present: 2.0, dossiers: 0.5),
                                                Timesheet::Hours.new(speciaux_absent: 1.0, ceg: -0.001) ])
  end
  let(:export) { described_class.new(period, [ timesheet ]) }

  it "writes each week as Timesheet#payroll_weeks gives it, two decimals, never « -0.00 »" do
    expect(CSV.parse(export.weekly).drop(1)).to eq([
      [ "Julie Tremblay", "1", "2026-12-20", "2026-12-26", "1.25", "0.00", "0.00", "2.50", "0.00", "0.00", "3.75", "Vérifiée" ],
      [ "Julie Tremblay", "2", "2026-12-27", "2027-01-02", "0.00", "0.00", "0.00", "0.00", "0.00", "1.00", "1.00", "Vérifiée" ]
    ])
  end

  it "adds the two weeks up for the period file" do
    expect(CSV.parse(export.period).drop(1)).to eq([
      [ "Julie Tremblay", "2026-12-20", "2027-01-02", "1.25", "0.00", "0.00", "2.50", "0.00", "1.00", "4.75", "Vérifiée" ]
    ])
  end

  it "gives only the headers for a period with nobody" do
    expect(CSV.parse(described_class.new(period, []).period)).to eq([
      [ "Nom", "Début", "Fin", "Admin", "CEG", "Comptoir", "Entraînement privé", "Semi-privé", "Services spéciaux", "Total", "Statut" ]
    ])
  end

  it "names each file after its kind and the period's dates" do
    expect(export.filename(:weekly)).to eq("feuilles-de-temps-semaines-2026-12-20-au-2027-01-02.csv")
    expect(export.filename(:period)).to eq("feuilles-de-temps-periode-2026-12-20-au-2027-01-02.csv")
  end
end
