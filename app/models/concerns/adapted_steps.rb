# Recipe steps adapted by Cooking Cat for one user, stored as
# { "instruction_id" => "new text" } so the shared recipe never changes.
module AdaptedSteps
  extend ActiveSupport::Concern

  # The step as adapted here, or the recipe's original text.
  def text_for(instruction)
    adapted_instructions[instruction.id.to_s] || instruction.instruction_content
  end

  # Merges { "instruction_id" => "new text" } into the saved adaptations.
  def adapt_steps!(changes)
    with_lock do
      update!(adapted_instructions: adapted_instructions.merge(changes))
    end
  end
end
