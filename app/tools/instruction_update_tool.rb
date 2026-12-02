class InstructionUpdateTool < RubyLLM::Tool
  description "Saves adapted recipe steps for this user, either for the recipe they are previewing or the one " \
              "they are cooking, when they report a cooking problem, a missing ingredient, a limitation or a " \
              "requested change. Examples: 'I burnt the chicken', 'I don't have enough cream' or " \
              "'I'd like to make it vegetarian'. Pass only the steps that change."

  parameters do
    string :situation, description: "The problem, limitation, or missing ingredient the user reported"
    array :revised_steps, description: "Only the steps that change" do
      object do
        integer :step_number, description: "Number of the existing step to replace"
        string :content, description: "Full new text of the step, without its number"
      end
    end
  end

  # +adaptations+ is the record the steps are saved on (see AdaptedSteps).
  # Steps before +from_step+ are already behind the user and cannot change.
  def initialize(recipe:, adaptations:, from_step: 1)
    @recipe = recipe
    @adaptations = adaptations
    @from_step = from_step
    @updated = false
  end

  def updated? = @updated

  def execute(situation:, revised_steps:)
    return { error: "Please describe what happened." } if situation.blank?

    steps = normalize(revised_steps)
    error = error_for(steps)
    return { error: error } if error

    save(steps)
    @updated = true
    { success: true, updated_steps: steps }
  end

  private

  def normalize(revised_steps)
    Array.wrap(revised_steps).map do |step|
      next unless step.is_a?(Hash)

      step = step.with_indifferent_access
      { step_number: step[:step_number], content: step[:content].to_s.strip }
    end
  end

  def error_for(steps)
    return "Provide at least one revised step." if steps.empty?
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

  def save(steps)
    changes = steps.to_h { |step| [editable_instructions[step[:step_number]].id.to_s, step[:content]] }
    @adaptations.adapt_steps!(changes)
  end
end
