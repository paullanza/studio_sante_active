# The pay category of an allocation (GLOSSARY.md): the timesheet column its
# séances count in. Nil means « à définir », like the séance counts. A local
# column: the Fliip sync never writes it.
class AddPayCategoryToServiceDefinitions < ActiveRecord::Migration[8.1]
  def change
    add_column :service_definitions, :pay_category, :integer
  end
end
