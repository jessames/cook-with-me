# Replaces a recipe's measurements and instructions with the given data,
# deleting rows that are no longer listed. Shared by the data import services.
module RecipeContentSync
  module_function

  # measurements: [{ "ingredient_name", "measure_value", "measure_unit" }]
  def sync_measurements(recipe, measurements, ingredients_by_name: nil)
    retained_ids = measurements.map do |data|
      name = data.fetch("ingredient_name")
      ingredient = ingredients_by_name ? ingredients_by_name.fetch(name) : Ingredient.find_by!(name: name)
      measurement = recipe.measurements.find_or_initialize_by(ingredient: ingredient)
      measurement.update!(measure_value: data["measure_value"], measure_unit: data["measure_unit"])
      measurement.id
    end

    recipe.measurements.where.not(id: retained_ids).destroy_all
  end

  # instructions: [{ "instruction_number", "instruction_content" }]
  def sync_instructions(recipe, instructions)
    retained_ids = instructions.map do |data|
      instruction = recipe.instructions.find_or_initialize_by(instruction_number: data.fetch("instruction_number"))
      instruction.update!(instruction_content: data.fetch("instruction_content"))
      instruction.id
    end

    recipe.instructions.where.not(id: retained_ids).destroy_all
  end
end
