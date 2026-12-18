class ServiceDefinition < ApplicationRecord
  # -----------------------------------------
  # Associations
  # -----------------------------------------
  # A ServiceDefinition represents the internal definition or template
  # for a service type in our system.
  # It links to FliipService records using a non-standard key mapping:
  #   - `primary_key` here is `service_id` on ServiceDefinition
  #   - `foreign_key` on FliipService is also `service_id`
  has_many :fliip_services,
           primary_key: :service_id,
           foreign_key: :service_id

  # -----------------------------------------
  # Pay category
  # -----------------------------------------
  # The timesheet column the séances of this kind of service count in
  # (GLOSSARY.md « Pay category »). Nil while « à définir », like the counts.
  # A local value: the Fliip sync never writes it.
  enum :pay_category,
       { entrainement_prive: 0, semi_prive: 1, services_speciaux: 2 },
       validate: { allow_nil: true }

  PAY_CATEGORY_LABELS = {
    "entrainement_prive" => "Entraînement privé",
    "semi_prive" => "Semi-privé",
    "services_speciaux" => "Services spéciaux"
  }.freeze

  # -----------------------------------------
  # Validations
  # -----------------------------------------
  # `service_id` must be present and unique (maps to external service identifier).
  validates :service_id, presence: true, uniqueness: true

  # `paid_sessions` (séances), `free_sessions` (absences) and `pay_category`:
  #   - Séances are a multiple of 0.5 >= 0 (1.5 is one 90-minute séance,
  #     see #ninety_minutes?); absences are integers >= 0
  #   - All are nil while the allocation is « à définir » (new kinds of service)
  #   - Saving an allocation (an update) requires all three
  validates :paid_sessions, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validate :paid_sessions_in_half_steps
  validates :free_sessions,
            numericality: { greater_than_or_equal_to: 0, only_integer: true },
            allow_nil: true
  validates :paid_sessions, :free_sessions, :pay_category, presence: true, on: :update

  # -----------------------------------------
  # Scopes
  # -----------------------------------------
  # Allocations an admin hasn't set yet (« à définir »): a count or the pay
  # category is missing.
  scope :to_define, -> { where(paid_sessions: nil).or(where(free_sessions: nil)).or(where(pay_category: nil)) }

  # Name contains the query (ILIKE: any case, exact accents), or the DefID
  # is the query when it is a number.
  scope :matching, ->(query) {
    query = query.to_s.strip
    next all if query.blank?

    by_name = where("service_name ILIKE ?", "%#{sanitize_sql_like(query)}%")
    query.match?(/\A\d+\z/) ? by_name.or(where(service_id: query.to_i)) : by_name
  }

  # -----------------------------------------
  # Class Methods
  # -----------------------------------------
  # Creates an « à définir » definition (no counts, no pay category), named after the service, for
  # each service type among these services that has none. Its services can't
  # be booked until an admin sets the allocation.
  def self.ensure_for!(fliip_services)
    by_type = fliip_services.reject { |s| s.service_id.blank? }.index_by(&:service_id)
    missing = by_type.keys - where(service_id: by_type.keys).pluck(:service_id)
    missing.each do |service_id|
      create!(service_id: service_id, service_name: by_type[service_id].service_name, paid_sessions: nil, free_sessions: nil, pay_category: nil)
    end
    missing.size
  end

  # Families of the Allocations page, in display order, each with the name
  # pattern that puts a kind of service in it. The first match wins, so DUO
  # comes before EP and Ent. privé. A name nothing matches goes to « Autres »:
  # add a pattern here when a new family appears in Fliip.
  FAMILIES = [
    [ "DUO",        /\A(EPDUO|Ent\. privé DUO|Duo)\b/i ],
    [ "Personnel",  /\ASTAFF\b/ ],
    [ "EP",         /\AEP\b/ ],
    [ "Ent. privé", /\AEnt\. privé\b/i ],
    [ "Semi-privé", /semi-privé/i ],
    [ "Visio",      /visio/i ],
    [ "Pilates",    /\APilates\b/i ],
    [ "À la carte", /\AÀ la carte\b/i ]
  ].freeze
  OTHER_FAMILY = "Autres".freeze
  FAMILY_ORDER = [ "Ent. privé", "EP", "DUO", "Semi-privé", "Pilates", "Visio", "À la carte", "Personnel", OTHER_FAMILY ].freeze

  # -----------------------------------------
  # Instance Methods
  # -----------------------------------------
  # The allocation hasn't been set yet: a count or the pay category is
  # missing. Booking is refused until it is (Session#allocation_defined).
  def to_define?
    paid_sessions.nil? || free_sessions.nil? || pay_category.nil?
  end

  # Same, by the saved values (ignores values assigned but not saved).
  def to_define_in_database?
    paid_sessions_in_database.nil? || free_sessions_in_database.nil? || pay_category_in_database.nil?
  end

  # A séances allocation that isn't a whole number (1.5 for 1690) means its
  # séances last 90 minutes, and only 90 minutes (GLOSSARY.md « Séance »):
  # Session#allowed_durations.
  def ninety_minutes?
    paid_sessions.present? && paid_sessions.to_f % 1 != 0
  end

  # « Entraînement privé », « Semi-privé », « Services spéciaux », or nil
  # while « à définir ».
  def pay_category_label
    PAY_CATEGORY_LABELS[pay_category]
  end

  # The family the Allocations page groups this kind of service under.
  def family
    name = service_name.to_s.strip
    FAMILIES.find { |_, pattern| name.match?(pattern) }&.first || OTHER_FAMILY
  end

  # Séances read from the name, as a hint when setting the allocation; nil
  # when the name doesn't say. Never saved on its own.
  #   « (48 séances) » → 48, « (24 séances de 30 minutes) » → 12 (half each),
  #   « 10 visites » → 10, « 6 mois - 2x/sem » → 48 (4 weeks a month),
  #   « 12 mois - 2x/mois » → 24.
  def suggested_paid_sessions
    name = service_name.to_s

    if (match = name.match(/\((\d+) séances( de 30 min)?/i))
      count = match[1].to_i
      return match[2] ? count / 2 : count
    end
    return Regexp.last_match(1).to_i if name =~ /(\d+) visites/i

    months = name[/(\d+) mois/i, 1]&.to_i
    return unless months

    if (per_week = name[%r{(\d+)x/sem}i, 1])
      per_week.to_i * 4 * months
    elsif (per_month = name[%r{(\d+)x/mois}i, 1])
      per_month.to_i * months
    end
  end

  private

  def paid_sessions_in_half_steps
    return if paid_sessions.nil? || errors.include?(:paid_sessions)
    return if (paid_sessions.to_f * 2) % 1 == 0

    errors.add(:paid_sessions, "doit être un multiple de 0,5")
  end

  # -----------------------------------------
  # (Commented Out) Class Method: Backfill Service Names
  # -----------------------------------------
  # This method would update any ServiceDefinitions missing a service_name
  # by looking up the corresponding FliipService record and copying its name.
  #
  # def self.backfill_service_names!
  #   where(service_name: [nil, ""]).find_each do |definition|
  #     fliip_service = FliipService.find_by(service_id: definition.service_id)
  #
  #     if fliip_service&.service_name.present?
  #       definition.update!(service_name: fliip_service.service_name)
  #     end
  #   end
  # end
end
