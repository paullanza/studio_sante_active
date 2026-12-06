require "rails_helper"

RSpec.describe PasswordGenerator do
  it "makes 12 characters from the unambiguous set, with a digit" do
    20.times do
      password = described_class.call
      expect(password.length).to eq(12)
      expect(password.chars).to all(be_in(described_class::CHARACTERS))
      expect(password).to match(/\d/)
    end
  end

  it "leaves out characters that look alike" do
    expect(described_class::CHARACTERS).not_to include("0", "O", "1", "l", "I")
  end

  it "differs from one call to the next" do
    expect(described_class.call).not_to eq(described_class.call)
  end
end
