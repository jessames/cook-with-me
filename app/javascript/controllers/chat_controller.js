import { Controller } from "@hotwired/stimulus"

// Gives feedback while a Cooking Cat message is being sent: the message and a
// "thinking" bubble appear right away and are swapped out for the real ones.
export default class extends Controller {
  static targets = ["messages", "emptyState", "pendingTemplate", "error"]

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

  // Stops Turbo from replacing the chat with the server's error page
  responded(event) {
    const fromForm = event.target instanceof HTMLFormElement
    if (fromForm && !event.detail.fetchResponse.succeeded) event.preventDefault()
  }

  finished(event) {
    this.inputFor(event.target).readOnly = false
    if (!event.detail.success) this.failed()
  }

  failed() {
    this.removePending()
    const hasMessages = this.messagesTarget.querySelector("[data-message-role]")
    if (this.hasEmptyStateTarget && !hasMessages) this.emptyStateTarget.classList.remove("d-none")
    this.errorTarget.classList.remove("d-none")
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
