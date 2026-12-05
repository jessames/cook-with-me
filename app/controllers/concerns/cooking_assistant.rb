# Talks to the LLM on behalf of the controllers behind the Cooking Cat chat.
module CookingAssistant
  extend ActiveSupport::Concern

  HISTORY_LIMIT = 20
  APOLOGY = "Sorry, I couldn't answer just now. Please try again.".freeze

  FORMAT_PROMPT = <<~PROMPT
    Format your replies in Markdown so they are easy
    to scan while cooking:
    - Keep paragraphs to 1-3 sentences.
    - Use bullet lists for options or substitutions.
    - Use numbered lists for steps that happen in order.
    - Bold key quantities, times and temperatures.
    - Do not use headings or tables.
  PROMPT

  # How to use InstructionUpdateTool, for the chats that offer it.
  ADAPT_PROMPT = <<~PROMPT
    You have access to one tool:
      - instruction_update:
        - Use the tool when the user reports a problem, missing ingredient, requested recipe change, or limitation that makes a recipe step difficult or impossible for them.
        - Do not use it for unrelated cooking questions.
        - Combine related information from the current message and relevant earlier messages.
        - Any step can be adapted, including steps before the user's current step. By default adapt the current step and the remaining steps that depend on it; change an earlier step only when the user asks for it or the problem directly concerns it. If you change a step before the current one, tell the user which step changed so they can go back to it.
        - Adapt the affected step and any remaining steps that depend on it. If the change affects the ingredient list (an ingredient swapped, removed, added, or its quantity changed), also pass the complete new ingredient list in revised_ingredients, copying unchanged lines exactly; otherwise pass an empty revised_ingredients. If no step changes, pass an empty revised_steps. Preserve unaffected steps, and do not assume a step is unfinished if the user says they completed it.
        - Make the smallest change that solves the user's problem. Keep every time, temperature, quantity, and technique exactly as written unless the problem directly requires changing it or the user asks for it. An ingredient swap alone is not a reason to change cooking times.
        - If a time, temperature, or quantity must change, tell the user what changed and why.
        - Never change ingredients or steps the problem does not affect, and do not add new steps, garnishes, tips, or commentary to the step text.
        - Your reply must match the saved steps and ingredients: do not suggest a different time, temperature, or quantity from the one you saved.
        - If the tool returns an error, fix the arguments and try again, or tell the user that the recipe was not changed. Never claim a change was saved unless the tool succeeded.
        - Respect the user's stated needs without making assumptions about their abilities or circumstances.
        - Do not invent ingredients, quantities, equipment, or details about what happened. Suggest an alternative method only when it can be done with information already available; otherwise, ask what tools or ingredients the user has.
  PROMPT

  private

  # Replies to +message+, given the earlier messages of the conversation. A block
  # receives each piece of the reply as it is written.
  def ask_cat(message:, conversation:, system_prompt:, tools: [], &on_text)
    chat = RubyLLM.chat
    add_history(chat, conversation, message)
    chat.with_tools(*tools) if tools.any?
    chat.with_instructions(system_prompt).ask(message.content) { |chunk| on_text&.call(chunk.content.to_s) }.content
  rescue RubyLLM::Error => e
    Rails.logger.error("Cooking assistant failed: #{e.class}: #{e.message}")
    APOLOGY
  end

  def add_history(chat, conversation, message)
    earlier = conversation.where.not(id: message.id).order(:created_at).last(HISTORY_LIMIT)

    earlier.each do |earlier_message|
      next if earlier_message.content.blank?

      chat.add_message(role: earlier_message.role.to_sym, content: earlier_message.content)
    end
  end
end
