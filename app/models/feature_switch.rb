# A feature switch: a slice released to admins and super admins first, then
# to everyone once Paul turns it on (Timesheet project, « Feature switches »).
# A missing row, or one with no enabled_at, is off. Policies check switches;
# controllers and views ask the policy.
#
# Turning one on in production is a console call:
#   FeatureSwitch.turn_on!(:timesheet)
class FeatureSwitch < ApplicationRecord
  # Every switch the app knows, one per Timesheet milestone so far. Add a name
  # here when a slice needs its own switch.
  NAMES = %w[timesheet timesheet_transmission timesheet_corrections timesheet_hhmm].freeze

  validates :name, presence: true, uniqueness: true, inclusion: { in: NAMES }

  def self.on?(name)
    where(name: name.to_s).where.not(enabled_at: nil).exists?
  end

  # Idempotent: a switch already on keeps its first enabled_at.
  def self.turn_on!(name)
    switch = find_or_create_by!(name: name.to_s)
    switch.update!(enabled_at: Time.current) if switch.enabled_at.nil?
    switch
  end

  def self.turn_off!(name)
    where(name: name.to_s).update_all(enabled_at: nil, updated_at: Time.current)
  end

  def on?
    enabled_at.present?
  end
end
