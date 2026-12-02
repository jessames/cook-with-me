class InstructionUpdateTool < RubyLLM::Tool
  description "Saves an adapted version of the recipe for this user, either the recipe they are previewing or " \
              "the one they are cooking, when they report a cooking problem, a missing ingredient, a limitation " \
              "or a requested change. Examples: 'I burnt the chicken', 'I don't have enough cream' or " \
              "'I'd like to make it vegetarian'. Pass only the steps that change, and the ingredient list only " \
              "if it changes."

  parameters do
    string :situation, description: "The problem, limitation, or missing ingredient the user reported"
    array :revised_steps, description: "Only the steps that change, or an empty list if no step changes" do
      object do
        integer :step_number, description: "Number of the existing step to replace"
        string :content, description: "Full new text of the step, without its number"
      end
    end
    array :revised_ingredients, of: :string,
                                description: "The complete new ingredient list, one ingredient per line with its " \
                                             "quantity, copying unchanged lines exactly. An empty list if no " \
                                             "ingredient changes"
  end

  # +adaptations+ is the record the changes are saved on (see AdaptedSteps).
  # Steps before +from_step+ are already behind the user and cannot change.
  def initialize(recipe:, adaptations:, from_step: 1)
    @recipe = recipe
    @adaptations = adaptations
    @from_step = from_step
    @updated = false
  end

  def updated? = @updated

  def execute(situation:, revised_steps:, revised_ingredients:)
    return { error: "Please describe what happened." } if situation.blank?

    steps = normalize(revised_steps)
    ingredients = Array.wrap(revised_ingredients).map { |line| line.to_s.strip }
    error = error_for(steps, ingredients)
    return { error: error } if error

    save(steps, ingredients)
    @updated = true
    { success: true, updated_steps: steps, updated_ingredients: ingredients }
  end

  private

  def normalize(revised_steps)
    Array.wrap(revised_steps).map do |step|
      next unless step.is_a?(Hash)

      step = step.with_indifferent_access
      { step_number: step[:step_number], content: step[:content].to_s.strip }
    end
  end

  def error_for(steps, ingredients)
    return "Provide at least one revised step or the revised ingredient list." if steps.empty? && ingredients.empty?
    return "Ingredient lines cannot be blank." if ingredients.any?(&:blank?)

    step_error_for(steps)
  end

  def step_error_for(steps)
    return "Every step needs a step_number and content." if steps.any? { |step| step.nil? || step[:content].blank? }

    numbers = steps.pluck(:step_number)
    return "Each step can only be revised once." if numbers.uniq.size != numbers.size

    invalid = numbers - editable_instructions.keys
    "These steps do not exist or are already behind the user: #{invalid.join(', ')}." if invalid.any?
  end

  # Steps from the current one onwards, by number.
  def editable_instructions
    @editable_instructions ||=
      @recipe.instructions.where(instruction_number: @from_step..).index_by(&:instruction_number)
  end

  def save(steps, ingredients)
    changes = steps.to_h { |step| [editable_instructions[step[:step_number]].id.to_s, step[:content]] }
    @adaptations.adapt!(recipe: @recipe, steps: changes, ingredients: ingredients.presence)
  end
end
