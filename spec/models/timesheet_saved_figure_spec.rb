require "rails_helper"

RSpec.describe TimesheetSavedFigure, type: :model do
  subject { build(:timesheet_saved_figure) }

  it { is_expected.to belong_to(:timesheet) }
  it { is_expected.to validate_uniqueness_of(:worked_on).scoped_to(:timesheet_id, :column) }

  it "takes only computed columns" do
    expect(build(:timesheet_saved_figure, column: "semi_absent")).to be_valid
    expect(build(:timesheet_saved_figure, column: "admin")).not_to be_valid
  end
end
