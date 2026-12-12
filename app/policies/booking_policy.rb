# frozen_string_literal: true

# Headless policy for the booking page (authorize :booking).
class BookingPolicy < ApplicationPolicy
  def new?
    user.present?
  end

  # A semi-privé's other client row on Saisir: only for those who book
  # semi-privés as groups (SessionPolicy#book_semi_prive_group?).
  def member?
    new? && SessionPolicy.new(user, Session).book_semi_prive_group?
  end
end
