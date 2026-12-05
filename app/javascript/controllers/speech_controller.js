import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "cookWithMe.speakReplies"

// Reads Cooking Cat's new replies aloud with the browser's own voice, if the
// cook has switched that on.
export default class extends Controller {
  static targets = ["toggle", "messages"]

  connect() {
    if (!window.speechSynthesis) return

    this.enabled = this.read()
    this.render()
    this.toggleTarget.hidden = false

    // Only messages added from now on, so history is never read
    this.observer = new MutationObserver((mutations) => {
      mutations.flatMap((mutation) => [...mutation.addedNodes])
        // A reply still being streamed is skipped; its finished version replaces it
        .filter((node) => node.dataset?.messageRole === "assistant" && node.dataset.streaming !== "true")
        .forEach((reply) => this.speak(reply))
    })
    this.observer.observe(this.messagesTarget, { childList: true })
  }

  disconnect() {
    this.observer?.disconnect()
    this.stop()
  }

  toggle() {
    this.enabled = !this.enabled
    this.write(this.enabled)
    this.render()
    this.enabled ? this.prime() : this.stop()
  }

  // iOS only allows speech that was first started by a tap
  prime() {
    if (!this.enabled || this.primed) return

    this.primed = true
    window.speechSynthesis.speak(new SpeechSynthesisUtterance(""))
  }

  stop() {
    window.speechSynthesis?.cancel()
  }

  speak(reply) {
    const modal = this.element.closest(".modal")
    if (!this.enabled || (modal && !modal.classList.contains("show"))) return
    // Speaking now would be picked up by the open mic
    if (this.element.querySelector(".voice-button.is-recording")) return

    this.stop()
    const text = reply.querySelector(".chat-markdown")?.textContent ?? ""

    // One sentence at a time: Chrome cuts long utterances off
    text.split(/\n+|(?<=[.!?])\s+/)
      .map((sentence) => sentence.trim())
      .filter(Boolean)
      .forEach((sentence) => window.speechSynthesis.speak(new SpeechSynthesisUtterance(sentence)))
  }

  render() {
    this.toggleTarget.setAttribute("aria-pressed", this.enabled)
    this.toggleTarget.querySelector("i").className =
      `fa-solid ${this.enabled ? "fa-volume-high" : "fa-volume-xmark"} me-1`
  }

  read() {
    try {
      return localStorage.getItem(STORAGE_KEY) === "true"
    } catch {
      return false
    }
  }

  write(enabled) {
    try {
      localStorage.setItem(STORAGE_KEY, enabled)
    } catch {
      // Storage can be unavailable (e.g. private mode); the toggle still works.
    }
  }
}
