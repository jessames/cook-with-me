# Turns a short voice recording into text; the audio is not stored.
class TranscriptionsController < ApplicationController
  MAX_BYTES = 5.megabytes
  # Some browsers label audio-only recordings as video.
  VIDEO_CONTAINERS = %w[video/webm video/mp4].freeze

  rate_limit to: 20, within: 1.minute, by: -> { current_user.id }

  def create
    audio = params[:audio]
    return head :unprocessable_entity unless acceptable?(audio)

    render json: { text: RubyLLM.transcribe(audio, language: "en").text.to_s.strip }
  rescue RubyLLM::Error, RubyLLM::ConfigurationError, Faraday::Error => e
    Rails.logger.error("Transcription failed: #{e.class}: #{e.message}")
    head :bad_gateway
  end

  private

  def acceptable?(audio)
    return false unless audio.respond_to?(:content_type)

    type = audio.content_type.to_s
    (type.start_with?("audio/") || VIDEO_CONTAINERS.include?(type)) && audio.size.between?(1, MAX_BYTES)
  end
end
