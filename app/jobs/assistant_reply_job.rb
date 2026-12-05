# Asks Cooking Cat for a reply and streams it into the open chat as it is written,
# then saves the finished reply and applies any recipe adaptation it made.
class AssistantReplyJob < ApplicationJob
  include CookingAssistant

  # Seconds between updates sent to the browser while the reply is being written.
  BROADCAST_INTERVAL = 0.1

  def perform(assistant_message, user_message:, system_prompt:, recipe: nil)
    @message = assistant_message
    @user_message = user_message
    @owner = assistant_message.cook_session || assistant_message.suggestion_chat
    @recipe = recipe || assistant_message.cook_session&.recipe
    @tool = InstructionUpdateTool.new(recipe: @recipe, adaptations: @owner) if @recipe
    @buffer = +""
    @shown = false

    reply = stream_reply(system_prompt)
    finish(reply)
  end

  private

  def stream_reply(system_prompt)
    last_sent = 0.0

    ask_cat(message: @user_message, conversation:, system_prompt:, tools: [@tool].compact) do |text|
      @buffer << text
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      next if now - last_sent < BROADCAST_INTERVAL

      last_sent = now
      show_progress
    end
  rescue StandardError => e
    Rails.logger.error("Cooking assistant job failed: #{e.class}: #{e.message}")
    APOLOGY
  end

  def conversation = @message.cook_session&.conversation || @message.suggestion_chat.messages

  def finish(reply)
    @message.update!(content: reply.presence || APOLOGY)
    broadcast_final
    broadcast_adaptations
  end

  # The first update adds the reply bubble; later ones only replace its text.
  def show_progress
    if @shown
      Turbo::StreamsChannel.broadcast_update_to(stream, target: ActionView::RecordIdentifier.dom_id(@message, :content),
                                                        html: helpers.render_markdown(@buffer))
    else
      @shown = true
      @message.content = @buffer
      Turbo::StreamsChannel.broadcast_append_to(stream, target: "messages", partial: "messages/message",
                                                        locals: { message: @message, streaming: true })
    end
  end

  def broadcast_final
    locals = { message: @message, streaming: false }
    if @shown
      Turbo::StreamsChannel.broadcast_replace_to(stream, target: @message, partial: "messages/message", locals:)
    else
      Turbo::StreamsChannel.broadcast_append_to(stream, target: "messages", partial: "messages/message", locals:)
    end
  end

  # Set even when the request failed: the tool may have saved before a later failure.
  def broadcast_adaptations
    return unless @tool&.updated?

    if @message.cook_session
      instruction = @user_message.instruction
      Turbo::StreamsChannel.broadcast_update_to(stream, target: "instruction_content",
                                                        html: ERB::Util.html_escape(@owner.text_for(instruction)))
    end
    # While cooking, these only exist on the recipe page opened mid-cook
    broadcast_recipe_panels
  end

  def broadcast_recipe_panels
    locals = { recipe: @recipe, adaptations: @owner }
    Turbo::StreamsChannel.broadcast_update_to(stream, target: "recipe_adapted_badge", partial: "recipes/adapted_badge")
    %w[ingredients instructions].each do |panel|
      Turbo::StreamsChannel.broadcast_replace_to(stream, target: "recipe_#{panel}",
                                                         partial: "recipes/#{panel}", locals:)
    end
  end

  def stream = [@owner, :chat]

  def helpers = ApplicationController.helpers
end
