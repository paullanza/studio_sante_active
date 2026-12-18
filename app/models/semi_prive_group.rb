# A semi-privé (GLOSSARY.md): one séance time shared by 2 to 4 clients, kept
# as one group holding one séance per client. Every séance in it has the same
# trainer, time, duration and presence, a different client, and a service
# whose allocation is Semi-privé. Each séance still gets its own outcome
# (Présent·e, Absence or -24h) from its own service's counts.
#
# The group and its séances are saved together, in one transaction: if any
# séance fails its usual checks, nothing is saved and each séance keeps its
# own errors (see .book).
#
# Semi-privé séances logged before groups existed have no group.
class SemiPriveGroup < ApplicationRecord
  SIZE = (2..4)

  SIZE_MESSAGE = "Un semi-privé compte de 2 à 4 client·es.".freeze
  DISTINCT_CLIENTS_MESSAGE = "Chaque client·e ne peut figurer qu'une fois dans le semi-privé.".freeze
  SHARED_VALUES_MESSAGE = "Les séances d'un semi-privé ont le même entraîneur·e, la même heure, la même durée et la même présence.".freeze

  # Autosave validation is ours (validate :sessions_valid), so a failed séance
  # isn't reported again on the group as « Sessions est invalide ».
  has_many :sessions, -> { order(:id) }, dependent: :destroy, inverse_of: :semi_prive_group,
                                         autosave: true, validate: false

  validate :size_in_range
  validate :clients_distinct
  validate :shared_values
  validate :sessions_valid

  # Builds a group from one séance's shared values (trainer, creator, time,
  # duration, presence) and one { fliip_user_id:, fliip_service_id:, note: }
  # per client, the first séance's client included: each client's séance
  # keeps its own note. Not saved.
  def self.build_from(template, clients)
    group = new
    clients.each do |client|
      group.sessions.build(
        fliip_user_id: client[:fliip_user_id], fliip_service_id: client[:fliip_service_id],
        user: template.user, created_by: template.created_by, occurred_at: template.occurred_at,
        duration: template.duration, present: template.present, note: client[:note].presence, confirmed: false
      )
    end
    group
  end

  private

  def size_in_range
    errors.add(:base, SIZE_MESSAGE) unless SIZE.cover?(sessions.size)
  end

  def clients_distinct
    ids = sessions.map(&:fliip_user_id).compact
    errors.add(:base, DISTINCT_CLIENTS_MESSAGE) if ids.uniq.size < ids.size
  end

  def shared_values
    shared = sessions.map { |s| [ s.user_id, s.occurred_at, s.duration.to_f, s.present ] }
    errors.add(:base, SHARED_VALUES_MESSAGE) if shared.uniq.size > 1
  end

  # Every séance runs its own validations, so each keeps its errors for its
  # client's row; the group is invalid when any of them is.
  def sessions_valid
    validity = sessions.map { |session| session.marked_for_destruction? || session.valid? }
    errors.add(:sessions, :invalid) unless validity.all?
  end
end
