RubyLLM.configure do |config|
  config.openai_api_key = ENV["OPENAI_KEY"]
  config.default_model = "gpt-4.1-mini"
  # OpenAI shuts whisper-1 down on 2027-02-26; "gpt-transcribe" is the suggested replacement.
  config.default_transcription_model = "whisper-1"
end
