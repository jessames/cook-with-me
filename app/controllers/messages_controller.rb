class MessagesController < ApplicationController
  include CookingAssistant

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

    #{CookingAssistant::FORMAT_PROMPT}

    #{CookingAssistant::ADAPT_PROMPT}
  PROMPT

  def index
    @cook_session = current_user.cook_sessions.find(params[:cook_session_id])

    @instruction = @cook_session.recipe.instructions.find(
      params[:instruction_id]
    )

    @chat_owner = @cook_session
    @messages = @cook_session.conversation.order(:created_at)
  end

  def create
    @cook_session = current_user.cook_sessions.find(params[:cook_session_id])

    @message = Message.new(message_params)
    @message.cook_session = @cook_session
    @message.suggestion_chat = @cook_session.suggestion_chat
    @message.role = "user"
    @chat_owner = @cook_session

    if @message.instruction_id.present?
      @message.instruction = @cook_session.recipe.instructions.find(@message.instruction_id)
    end

    @instruction = @message.instruction

    if @message.save
      @assistant_message = Message.create!(
        role: "assistant",
        content: assistant_reply,
        cook_session: @cook_session,
        suggestion_chat: @cook_session.suggestion_chat,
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
    tool = InstructionUpdateTool.new(recipe: @cook_session.recipe, adaptations: @cook_session,
                                     from_step: @instruction.instruction_number)
    ask_cat(conversation: @cook_session.conversation, system_prompt: instructions, tools: [tool])
  ensure
    # Set even on failure: the tool may have saved before a later request failed.
    @instruction_updated = tool&.updated?
  end

  def cooking_context
    <<~CONTEXT
      The user is currently cooking:
      #{@cook_session.recipe.name}

      Ingredients, as adapted for this user so far:
      #{ingredient_list}

      Steps, as adapted for this user so far:
      #{step_list}

      The user's current step is step #{@instruction.instruction_number}.

      Use this recipe and the current step as context when
      answering their questions.
    CONTEXT
  end

  def ingredient_list
    @cook_session.ingredient_lines_for(@cook_session.recipe).join("\n")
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
