import { Controller } from "@hotwired/stimulus"

// Gives feedback while a Cooking Cat message is being sent: the message and a
// "thinking" bubble appear right away and are swapped out for the real ones.
export default class extends Controller {
  static targets = ["messages", "emptyState", "pendingTemplate"]

  connect() {
    this.observer = new MutationObserver((mutations) => {
      const reply = mutations.flatMap((m) => [...m.addedNodes])
        .find((node) => node.dataset?.messageRole === "assistant")
      if (reply) this.replyArrived(reply)
    })
    this.observer.observe(this.messagesTarget, { childList: true })
  }

  disconnect() {
    this.observer.disconnect()
  }

  sending(event) {
    const input = this.inputFor(event.target)
    const pending = this.pendingTemplateTarget.content.cloneNode(true)
    pending.querySelector("[data-chat-pending-text]").textContent = input.value

    if (this.hasEmptyStateTarget) this.emptyStateTarget.classList.add("d-none")
    this.messagesTarget.append(pending)
    input.readOnly = true
  }

  finished(event) {
    this.inputFor(event.target).readOnly = false
  }

  replyArrived() {
    this.removePending()
  }

  removePending() {
    this.messagesTarget.querySelectorAll("[data-chat-pending]").forEach((bubble) => bubble.remove())
  }

  inputFor(form) {
    return form.querySelector("[name='message[content]']")
  }
}
