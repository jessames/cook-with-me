class CookSession < ApplicationRecord
  has_many :messages, dependent: :destroy
  belongs_to :user
  belongs_to :recipe
  has_many :instruction

  # The step as adapted for this session, or the recipe's original text.
  def text_for(instruction)
    adapted_instructions[instruction.id.to_s] || instruction.instruction_content
  end
end
