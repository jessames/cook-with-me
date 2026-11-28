class MessagesController < ApplicationController

  SYSTEM_PROMPT = <<~PROMPT
    You are a helpful cooking assistant.

    Your job is to help users while they are actively
    preparing a recipe.

    You can:
    - Answer questions about cooking techniques.
    - Help troubleshoot problems during cooking.
    - Suggest substitutions for missing ingredients.
    - Suggest adjustments to cooking times and temperatures.
    - Suggest modifications to the current recipe.

    Always consider the recipe and the user's current
    cooking step when answering.

    Be practical, clear, and concise. The user may be
    cooking while chatting with you, so prioritize
    actionable instructions.

    Do not assume ingredients or equipment the user
    has not mentioned.

    If you suggest a recipe modification, explain
    what should change and why.

    Format your replies in Markdown so they are easy
    to scan while cooking:
    - Keep paragraphs to 1-3 sentences.
    - Use bullet lists for options or substitutions.
    - Use numbered lists for steps that happen in order.
    - Bold key quantities, times and temperatures.
    - Do not use headings or tables.

    You have access to one tool:
      - instruction_update:
        - Use the tool when the user reports a problem, missing ingredient, requested recipe change, or limitation that makes a recipe step difficult or impossible for them.
        - Do not use it for unrelated cooking questions.
        - Combine related information from the current message and relevant earlier messages.
        - Adapt the affected step and any remaining steps that depend on it. Preserve unaffected steps, and do not assume a step is unfinished if the user says they completed it.
        - Make the smallest change that solves the user's problem. Keep every time, temperature, quantity, and technique exactly as written unless the problem directly requires changing it or the user asks for it. An ingredient swap alone is not a reason to change cooking times.
        - If a time, temperature, or quantity must change, tell the user what changed and why.
        - Never change ingredients or steps the problem does not affect, and do not add new steps, garnishes, tips, or commentary to the step text.
        - Your reply must match the saved steps: do not suggest a different time, temperature, or quantity from the one you saved.
        - If the tool returns an error, fix the arguments and try again, or tell the user that the steps were not changed. Never claim a change was saved unless the tool succeeded.
        - Respect the user's stated needs without making assumptions about their abilities or circumstances.
        - Do not invent ingredients, quantities, equipment, or details about what happened. Suggest an alternative method only when it can be done with information already available; otherwise, ask what tools or ingredients the user has.
  PROMPT

  def index
    @cook_session = current_user.cook_sessions.find(params[:cook_session_id])

    @instruction = @cook_session.recipe.instructions.find(
      params[:instruction_id]
    )

    @messages = @cook_session.messages.order(:created_at)
  end

  def create
    @cook_session = current_user.cook_sessions.find(params[:cook_session_id])

    @message = Message.new(message_params)
    @message.cook_session = @cook_session
    @message.role = "user"

    if @message.instruction_id.present?
      @message.instruction = @cook_session.recipe.instructions.find(@message.instruction_id)
    end

    @instruction = @message.instruction

    if @message.save
      @assistant_message = Message.create!(
        role: "assistant",
        content: assistant_reply,
        cook_session: @cook_session,
        instruction: @instruction
      )

      respond_to do |format|
        format.turbo_stream
        format.html do
          redirect_to cook_session_instruction_path(@cook_session, @instruction)
        end
      end
    else
      render "instructions/show", status: :unprocessable_entity
    end
  end

  private

  def assistant_reply
    @ruby_llm_chat = RubyLLM.chat
    build_conversation_history

    tool = InstructionUpdateTool.new(cook_session: @cook_session, current_instruction: @instruction)
    response = @ruby_llm_chat
               .with_tools(tool)
               .with_instructions(instructions)
               .ask(@message.content)
    response.content
  rescue RubyLLM::Error => e
    Rails.logger.error("Cooking assistant failed: #{e.class}: #{e.message}")
    "Sorry, I couldn't answer just now. Please try again."
  ensure
    # Set even on failure: the tool may have saved before a later request failed.
    @instruction_updated = tool&.updated?
  end

  def build_conversation_history
    @cook_session.messages
                 .where.not(id: @message.id)
                 .order(:created_at)
                 .last(20)
                 .each do |msg|
      next if msg.content.blank?

      @ruby_llm_chat.add_message(
        role: msg.role.to_sym,
        content: msg.content
      )
    end
  end

  def cooking_context
    <<~CONTEXT
      The user is currently cooking:
      #{@cook_session.recipe.name}

      Ingredients:
      #{ingredient_list}

      Steps, as adapted for this user so far:
      #{step_list}

      The user's current step is step #{@instruction.instruction_number}.

      Use this recipe and the current step as context when
      answering their questions.
    CONTEXT
  end

  def ingredient_list
    @cook_session.recipe.measurements.includes(:ingredient).map do |measurement|
      [measurement.measure_value, measurement.measure_unit, measurement.ingredient.name].compact_blank.join(" ")
    end.join("\n")
  end

  def step_list
    @cook_session.recipe.instructions.order(:instruction_number).map do |instruction|
      "Step #{instruction.instruction_number}: #{@cook_session.text_for(instruction)}"
    end.join("\n")
  end

  def instructions
    [SYSTEM_PROMPT, cooking_context].compact.join("\n\n")
  end

  def message_params
    params.require(:message).permit(:content, :instruction_id)
  end
end
