require "rails_helper"

load Rails.root.join("db/seeds/support.rb") unless defined?(SeedSupport)

RSpec.describe "Development seeds" do
  # Render runs db:seed on every deploy.
  it "do nothing outside development" do
    expect { load Rails.root.join("db/seeds.rb") }.not_to output.to_stdout
    expect(User.count).to eq(0)
  end

  describe SeedSupport do
    let(:now) { Time.current }

    def rows(count)
      Array.new(count) { |i| { code: format("SEED%04d", i), created_at: now, updated_at: now, expiry_date: now + 1.day } }
    end

    it "prints a step's title, its notes and that it is done" do
      expect { described_class.step("Séances") { described_class.note("3 séances") } }
        .to output(/\A  Séances\.\.\.\n    3 séances\n  Séances done \(\d+\.\d+s\)\.\n\z/).to_stdout
    end

    it "prints only the finished bar when the output is not a terminal" do
      expect { described_class.map_with_progress([ 1, 2, 3 ]) { |n| n * 2 } }
        .to output("    [#{"█" * 30}] 3/3\n").to_stdout
    end

    it "inserts every row across batches" do
      expect { described_class.insert_rows(SignupCode, rows(30)) }
        .to change(SignupCode, :count).by(30).and output(%r{30/30}).to_stdout
    end

    it "leaves no rows behind when a later batch fails" do
      duplicated = rows(30)
      duplicated.last[:code] = duplicated.first[:code]

      expect { SignupCode.transaction(requires_new: true) { described_class.insert_rows(SignupCode, duplicated) } }
        .to raise_error(ActiveRecord::RecordNotUnique)
      expect(SignupCode.count).to eq(0)
    end
  end
end
