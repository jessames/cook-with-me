import { Controller } from "@hotwired/stimulus"

// Gives feedback while a Cooking Cat message is being sent: the message and a
// "thinking" bubble appear right away and are swapped out for the real ones.
export default class extends Controller {
  static targets = ["messages", "emptyState", "pendingTemplate", "error", "input"]

  connect() {
    this.observer = new MutationObserver((mutations) => {
      const reply = mutations.flatMap((m) => [...m.addedNodes])
        .find((node) => node.dataset?.messageRole === "assistant")
      if (reply) this.replyArrived(reply)
    })
    this.observer.observe(this.messagesTarget, { childList: true })
    this.scrollToBottom()
  }

  disconnect() {
    this.observer.disconnect()
  }

  // Adds dictated text to the input for the cook to check before sending.
  // While a message is sending, the text is held until the input is free again.
  dictated({ detail: { text } }) {
    const input = this.hasInputTarget && this.inputTarget
    if (!input || input.readOnly) {
      this.held = [this.held, text].filter(Boolean).join(" ")
      return
    }

    input.value = [input.value.trim(), text].filter(Boolean).join(" ")
    input.focus()
  }

  // A sent message brings a new form with a fresh input
  inputTargetConnected(input) {
    if (!input.readOnly) this.addHeld()
  }

  addHeld() {
    const text = this.held
    this.held = null
    if (text) this.dictated({ detail: { text } })
  }

  sending(event) {
    const input = this.inputFor(event.target)
    const pending = this.pendingTemplateTarget.content.cloneNode(true)
    pending.querySelector("[data-chat-pending-text]").textContent = input.value

    this.errorTarget.classList.add("d-none")
    if (this.hasEmptyStateTarget) this.emptyStateTarget.classList.add("d-none")
    this.messagesTarget.append(pending)
    input.readOnly = true
    this.scrollToBottom()
  }

  // Stops Turbo from replacing the chat with an error page or the sign-in page
  responded(event) {
    const fromForm = event.target instanceof HTMLFormElement
    if (fromForm && this.rejected(event.detail.fetchResponse)) event.preventDefault()
  }

  finished(event) {
    const { success, fetchResponse } = event.detail
    this.inputFor(event.target).readOnly = false
    if (!success || (fetchResponse && this.rejected(fetchResponse))) {
      this.failed()
      this.addHeld() // the form stays, so no new input will connect
    }
  }

  // Turbo caches the page when navigating away. Undo the sending state so that
  // going back doesn't show a chat that is stuck waiting.
  reset() {
    this.held = null
    this.clearPending()
    this.errorTarget.classList.add("d-none")
    this.element.querySelectorAll("form [name='message[content]']").forEach((input) => input.readOnly = false)
    this.element.querySelectorAll("form [type='submit']").forEach((button) => button.disabled = false)
  }

  // A redirect means the message wasn't accepted, e.g. the user was signed out
  rejected(response) {
    return !response.succeeded || response.redirected
  }

  failed() {
    this.clearPending()
    this.errorTarget.classList.remove("d-none")
  }

  clearPending() {
    this.removePending()
    const hasMessages = this.messagesTarget.querySelector("[data-message-role]")
    if (this.hasEmptyStateTarget && !hasMessages) this.emptyStateTarget.classList.remove("d-none")
  }

  // Also runs when the modal opens, since a hidden chat has no height to scroll
  scrollToBottom() {
    this.messagesTarget.scrollTop = this.messagesTarget.scrollHeight
  }

  // Scrolls to the start of the reply so long answers are read from the top
  replyArrived(reply) {
    this.removePending()
    this.messagesTarget.scrollTop +=
      reply.getBoundingClientRect().top - this.messagesTarget.getBoundingClientRect().top
  }

  removePending() {
    this.messagesTarget.querySelectorAll("[data-chat-pending]").forEach((bubble) => bubble.remove())
  }

  inputFor(form) {
    return form.querySelector("[name='message[content]']")
  }
}
