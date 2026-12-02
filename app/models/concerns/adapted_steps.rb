# A recipe as adapted by Cooking Cat for one user, so the shared recipe never changes.
# Steps are stored as { "instruction_id" => "new text" } and ingredients as
# { "recipe_id" => ["full", "ingredient", "list"] }.
module AdaptedSteps
  extend ActiveSupport::Concern

  # The step as adapted here, or the recipe's original text.
  def text_for(instruction)
    adapted_instructions[instruction.id.to_s] || instruction.instruction_content
  end

  # The ingredient list as adapted here, or the recipe's original one.
  def ingredient_lines_for(recipe)
    adapted_ingredients[recipe.id.to_s] || recipe.ingredient_lines
  end

  # What was adapted for +recipe+, as attributes to copy onto another record.
  def adaptations_for(recipe)
    {
      adapted_instructions: adapted_instructions.slice(*recipe.instruction_ids.map(&:to_s)),
      adapted_ingredients: adapted_ingredients.slice(recipe.id.to_s)
    }
  end

  def adapted_for?(recipe)
    adaptations_for(recipe).values.any?(&:present?)
  end

  # Merges step changes ({ "instruction_id" => "new text" }) and, if given,
  # replaces the recipe's ingredient list.
  def adapt!(recipe:, steps: {}, ingredients: nil)
    with_lock do
      changes = { adapted_instructions: adapted_instructions.merge(steps) }
      changes[:adapted_ingredients] = adapted_ingredients.merge(recipe.id.to_s => ingredients) if ingredients
      update!(changes)
    end
  end
end
