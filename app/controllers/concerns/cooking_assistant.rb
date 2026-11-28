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

  private

  # Replies to @message, given the earlier messages of the conversation.
  def ask_cat(conversation:, system_prompt:, tools: [])
    chat = RubyLLM.chat
    add_history(chat, conversation)
    chat.with_tools(*tools) if tools.any?
    chat.with_instructions(system_prompt).ask(@message.content).content
  rescue RubyLLM::Error => e
    Rails.logger.error("Cooking assistant failed: #{e.class}: #{e.message}")
    APOLOGY
  end

  def add_history(chat, conversation)
    earlier = conversation.where.not(id: @message.id).order(:created_at).last(HISTORY_LIMIT)

    earlier.each do |message|
      next if message.content.blank?

      chat.add_message(role: message.role.to_sym, content: message.content)
    end
  end
end
