# Pre-fills the pay category of every existing allocation from its family, so
# admins only review them (ENG-47):
#   Semi-privé, DUO                                 → Semi-privé
#   Pilates, Autres                                 → Services spéciaux
#   Ent. privé, EP, Visio, À la carte, Personnel    → Entraînement privé
#
# The family patterns are a copy of ServiceDefinition::FAMILIES as of this
# migration, in the same order (the first match wins), so later changes to
# the model don't change what this migration did. Only allocations with no
# category yet are written. Rolling back clears nothing: the column itself
# goes with the previous migration.
class PrefillServiceDefinitionPayCategory < ActiveRecord::Migration[8.1]
  # Pay categories as stored (ServiceDefinition.pay_categories).
  ENTRAINEMENT_PRIVE = 0
  SEMI_PRIVE = 1
  SERVICES_SPECIAUX = 2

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

  CATEGORY_BY_FAMILY = {
    "Semi-privé" => SEMI_PRIVE,
    "DUO" => SEMI_PRIVE,
    "Pilates" => SERVICES_SPECIAUX,
    OTHER_FAMILY => SERVICES_SPECIAUX
  }.freeze

  class MigrationServiceDefinition < ActiveRecord::Base
    self.table_name = "service_definitions"
  end

  def up
    MigrationServiceDefinition.reset_column_information

    MigrationServiceDefinition.where(pay_category: nil).find_each do |definition|
      category = CATEGORY_BY_FAMILY.fetch(family(definition.service_name), ENTRAINEMENT_PRIVE)
      definition.update_columns(pay_category: category)
    end
  end

  def down
    # Nothing to undo: rolling back the previous migration drops the column.
  end

  private

  def family(service_name)
    name = service_name.to_s.strip
    FAMILIES.find { |_, pattern| name.match?(pattern) }&.first || OTHER_FAMILY
  end
end
