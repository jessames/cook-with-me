require "test_helper"

class TranscriptionsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.create!(email: "cook@example.com", password: "password")
    sign_in @user
    @calls = []
  end

  def with_transcription(error: nil)
    original = RubyLLM.method(:transcribe)
    calls = @calls
    RubyLLM.define_singleton_method(:transcribe) do |file, **options|
      calls << [file, options]
      raise error if error

      Struct.new(:text).new("two eggs")
    end
    yield
  ensure
    RubyLLM.define_singleton_method(:transcribe, original)
  end

  def audio(content: "x", type: "audio/webm", name: "clip.webm")
    Rack::Test::UploadedFile.new(StringIO.new(content), type, original_filename: name)
  end

  def transcribe(file, **options)
    post transcriptions_path, params: { audio: file }.compact, **options
  end

  test "returns the transcript" do
    with_transcription { transcribe audio }

    assert_response :success
    assert_equal "two eggs", response.parsed_body["text"]
    assert_equal "en", @calls.first.last[:language]
  end

  test "accepts the video types browsers may label audio recordings with" do
    with_transcription { transcribe audio(type: "video/mp4", name: "clip.mp4") }

    assert_response :success
  end

  test "uses whisper-1" do
    assert_equal "whisper-1", RubyLLM.config.default_transcription_model
  end

  test "rejects a missing, non-audio, empty or oversized file" do
    bad = [nil, "just text", audio(type: "text/plain", name: "a.txt"), audio(content: ""),
           audio(content: "x" * (5.megabytes + 1))]

    with_transcription do
      bad.each do |file|
        transcribe file
        assert_response :unprocessable_entity
      end
    end
    assert_empty @calls
  end

  test "turns away a far too large request before reading it" do
    with_transcription { transcribe audio(content: "x" * 6.megabytes) }

    assert_response :content_too_large
    assert_empty @calls
  end

  test "reports provider, network and missing key failures" do
    errors = [RubyLLM::Error.new("nope"), Faraday::ConnectionFailed.new("down"),
              RubyLLM::ConfigurationError.new("no key")]
    errors.each do |error|
      with_transcription(error:) { transcribe audio }

      assert_response :bad_gateway
    end
  end

  test "requires login" do
    sign_out @user
    with_transcription { transcribe audio, headers: { "Accept" => "application/json" } }

    assert_response :unauthorized
    assert_empty @calls
  end
end
