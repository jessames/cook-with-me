# Stands in for the microphone and for RubyLLM.transcribe in browser tests.
module VoiceTestHelpers
  # The test driver only clears cookies, so the saved toggle and picks would leak between tests.
  # Runs before Capybara leaves the page, while its storage is still reachable.
  def before_teardown
    page.execute_script("localStorage.clear(); sessionStorage.clear()")
    super
  end

  # Call after the page has loaded; Turbo visits keep the fake, full reloads drop it.
  def fake_microphone(denied: false, pending: false)
    page.execute_script(<<~JS, denied, pending)
      const [denied, pending] = arguments
      const mic = window.fakeMic = { starts: 0, stopped: 0 }
      const stream = () => ({ getTracks: () => [{ stop: () => mic.stopped++ }] })
      navigator.mediaDevices.getUserMedia = () => {
        if (denied) return Promise.reject(new DOMException("denied", "NotAllowedError"))
        if (!pending) return Promise.resolve(stream())
        return new Promise((resolve) => { mic.grant = () => resolve(stream()) })
      }
      window.MediaRecorder = class {
        static isTypeSupported(type) { return type === "audio/webm" }
        constructor() { this.state = "inactive"; this.mimeType = "audio/webm"; mic.recorder = this }
        start() { this.state = "recording"; mic.starts++ }
        stop() {
          this.state = "inactive"
          setTimeout(() => {
            this.ondataavailable({ data: new Blob(["sound"], { type: this.mimeType }) })
            this.onstop()
          })
        }
      }
    JS
  end

  # Records what would be read aloud. Call after the page has loaded.
  def fake_speech
    page.execute_script(<<~JS)
      window.spoken = []
      window.speechCancels = 0
      window.speechSynthesis.speak = (utterance) => { if (utterance.text) window.spoken.push(utterance.text) }
      window.speechSynthesis.cancel = () => window.speechCancels++
    JS
  end

  def spoken
    page.evaluate_script("window.spoken.join(' ')")
  end

  def speech_cancels
    page.evaluate_script("window.speechCancels")
  end

  # Pass a Queue as +gate+ to hold the transcript until something is pushed.
  def with_fake_transcription(text, error: nil, gate: nil)
    original = RubyLLM.method(:transcribe)
    RubyLLM.define_singleton_method(:transcribe) do |*, **|
      gate&.pop
      raise error if error

      Struct.new(:text).new(text)
    end
    yield
  ensure
    gate&.push(true) # never leave the server thread blocked
    RubyLLM.define_singleton_method(:transcribe, original)
  end

  def start_recording
    find("button[aria-label='Start recording']").click
  end

  def stop_recording
    find("button[aria-label='Stop recording']").click
  end

  def dictate
    start_recording
    stop_recording
  end

  def mic_count(name)
    page.evaluate_script("window.fakeMic.#{name}")
  end
end
