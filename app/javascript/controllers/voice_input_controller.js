import { Controller } from "@hotwired/stimulus"

const TYPES = ["audio/webm", "audio/mp4"]
const MAX_RECORDING_MS = 60_000
const MIC_ERROR = "Couldn't use the microphone."
const TRANSCRIPT_ERROR = "Couldn't understand that. Please try again."
const PROGRESS = {
  recording: "Recording… tap the stop button when you're done.",
  uploading: "Turning your words into text…"
}
const PRIVACY_NOTE = "Cook With Me doesn't save your recordings."

// Records a short clip, has the server transcribe it and announces the text
// with a "voice-input:transcribed" event. The audio is not kept.
export default class extends Controller {
  static targets = ["button", "status"]
  static values = { url: String }

  initialize() {
    this.state = "idle" // idle, starting, recording or uploading
    this.run = 0 // raised to discard whatever is in progress
  }

  disconnect() {
    this.cancel()
  }

  // The chat form is replaced after each message, so new buttons keep arriving
  buttonTargetConnected(button) {
    button.hidden = !this.supported
    this.render()
  }

  get supported() {
    return !!(navigator.mediaDevices?.getUserMedia && window.MediaRecorder)
  }

  toggle() {
    if (this.state === "idle") this.start()
    else if (this.state === "recording") this.stop()
  }

  async start() {
    const run = ++this.run
    this.update("starting")

    let stream
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: true })
      if (run !== this.run) return this.release(stream)

      this.record(stream, run)
    } catch {
      if (stream) this.release(stream)
      if (run === this.run) this.update("idle", MIC_ERROR)
    }
  }

  record(stream, run) {
    const mimeType = TYPES.find((type) => MediaRecorder.isTypeSupported(type))
    const chunks = []

    this.recorder = new MediaRecorder(stream, mimeType ? { mimeType } : {})
    this.recorder.ondataavailable = (event) => chunks.push(event.data)
    const recorder = this.recorder
    recorder.onstop = () => {
      this.release(stream)
      if (run !== this.run) return

      // The device can stop a recording by itself, e.g. for a phone call
      clearTimeout(this.timer)
      this.update("uploading")
      this.upload(new Blob(chunks, { type: recorder.mimeType || mimeType }), run)
    }
    recorder.start()

    this.timer = setTimeout(() => this.stop(), MAX_RECORDING_MS)
    this.update("recording")
    this.dispatch("recording")
  }

  stop() {
    clearTimeout(this.timer)
    this.update("uploading")
    this.recorder.stop()
  }

  // Drops the recording or pending transcript, e.g. when the chat is closed
  cancel() {
    this.run++
    clearTimeout(this.timer)
    this.request?.abort()
    if (this.recorder?.state === "recording") this.recorder.stop()
    this.update("idle")
  }

  async upload(blob, run) {
    const type = blob.type.split(";")[0]
    const body = new FormData()
    body.append("audio", new File([blob], `clip.${type.endsWith("mp4") ? "mp4" : "webm"}`, { type }))
    this.request = new AbortController()

    try {
      const response = await fetch(this.urlValue, {
        method: "POST",
        body,
        signal: this.request.signal,
        headers: {
          "Accept": "application/json",
          "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content ?? ""
        }
      })
      if (!response.ok || response.redirected) throw new Error("Transcription rejected")

      const { text } = await response.json()
      if (run !== this.run) return
      if (!text) throw new Error("Nothing heard")

      this.update("idle")
      this.dispatch("transcribed", { detail: { text } })
    } catch {
      if (run === this.run) this.update("idle", TRANSCRIPT_ERROR)
    }
  }

  release(stream) {
    stream.getTracks().forEach((track) => track.stop())
  }

  // The status line shows an error if given one, otherwise what is happening
  update(state, error = "") {
    this.state = state
    if (this.hasStatusTarget) {
      this.statusTarget.textContent = error || PROGRESS[state] || ""
      this.statusTarget.classList.toggle("is-error", !!error)
      if (state === "recording" && !error) this.addPrivacyNote()
    }
    this.render()
  }

  // Not bold, after the bold "Recording…" text on the same line
  addPrivacyNote() {
    const note = document.createElement("span")
    note.className = "voice-status__note"
    note.textContent = PRIVACY_NOTE
    this.statusTarget.append(" ", note)
  }

  render() {
    const recording = this.state === "recording"

    this.buttonTargets.forEach((button) => {
      button.classList.toggle("is-recording", recording)
      button.classList.toggle("is-busy", this.state === "uploading")
      button.disabled = this.state === "uploading"
      button.setAttribute("aria-label", recording ? "Stop recording" : "Start recording")
      const icon = button.querySelector("i")
      icon.classList.toggle("fa-microphone", !recording)
      icon.classList.toggle("fa-stop", recording)
    })
  }
}
