import { Controller } from "@hotwired/stimulus"

// Gives feedback while a Cooking Cat message is being sent: the message and a
// "thinking" bubble appear right away and are swapped out for the real ones.
// The reply is then streamed into the chat (see AssistantReplyJob); the input
// stays locked until it is complete.
export default class extends Controller {
  static targets = ["messages", "emptyState", "pendingTemplate", "error", "input"]

  connect() {
    this.observer = new MutationObserver((mutations) => {
      const added = mutations.filter((m) => m.target === this.messagesTarget)
        .flatMap((m) => [...m.addedNodes])
      const reply = added.find((node) => node.dataset?.messageRole === "assistant")
      if (added.some((node) => node.dataset?.messageRole === "user")) this.messageSaved()
      if (reply && this.pending("thinking")) this.replyArrived(reply)
      this.syncInput()
    })
    this.observer.observe(this.element, { childList: true, subtree: true })
    this.scrollToBottom()
    this.syncInput()
  }

  disconnect() {
    this.observer.disconnect()
    clearTimeout(this.timeout)
  }

  // Adds dictated text to the input for the cook to check before sending.
  // While a reply is on its way, the text is held until the input is free again.
  dictated({ detail: { text } }) {
    const input = this.hasInputTarget && this.inputTarget
    if (!input || input.readOnly) {
      this.held = [this.held, text].filter(Boolean).join(" ")
      return
    }

    input.value = [input.value.trim(), text].filter(Boolean).join(" ")
    input.focus()
    input.dispatchEvent(new Event("input", { bubbles: true }))
  }

  addHeld() {
    const text = this.held
    this.held = null
    if (text) this.dictated({ detail: { text } })
  }

  // The locked input is empty and skips the browser's "required" check, so a
  // submit while a reply is on its way would post a blank message
  guard(event) {
    if (this.waiting()) event.preventDefault()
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
    // Gives up if no reply ever starts, e.g. the job could not run
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.timedOut(), 120000)
  }

  // Stops Turbo from replacing the chat with an error page or the sign-in page
  responded(event) {
    const fromForm = event.target instanceof HTMLFormElement
    if (fromForm && this.rejected(event.detail.fetchResponse)) event.preventDefault()
  }

  finished(event) {
    const { success, fetchResponse } = event.detail
    if (!success || (fetchResponse && this.rejected(fetchResponse))) this.failed()
    this.syncInput()
  }

  // The saved message replaces the temporary one; the "thinking" bubble stays
  // (below it) until the reply starts.
  messageSaved() {
    const thinking = this.pending("thinking")
    this.pending("user")?.remove()
    if (thinking) this.messagesTarget.append(thinking)
  }

  timedOut() {
    if (this.waiting()) this.failed()
    this.syncInput()
  }

  // Waiting for the reply to start or finish
  waiting() {
    return !!(this.pending("thinking") || this.messagesTarget.querySelector("[data-streaming='true']"))
  }

  // Keeps the input locked while a reply is on its way, including on a new form
  syncInput() {
    const locked = this.waiting()
    this.element.querySelectorAll("[name='message[content]']").forEach((input) => input.readOnly = locked)
    if (!locked) this.addHeld()
  }

  pending(kind) {
    return this.messagesTarget.querySelector(`[data-chat-pending='${kind}']`)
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
    this.syncInput()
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
    clearTimeout(this.timeout)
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
