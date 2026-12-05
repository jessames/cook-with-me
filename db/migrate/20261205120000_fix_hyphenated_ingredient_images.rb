# Repairs ingredient photo links that lost their hyphens (see IngredientImageFixes).
class FixHyphenatedIngredientImages < ActiveRecord::Migration[8.1]
  def up
    if Ingredient.none?
      say "Empty database — ingredient photo links will be fixed during seeding."
      return
    end

    say "Ingredient photo links fixed: #{IngredientImageFixes.sync!}"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
