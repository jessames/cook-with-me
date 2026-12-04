import { Controller } from "@hotwired/stimulus"

// Fades out and removes a Bootstrap alert after `delay` milliseconds (default 4 seconds).
export default class extends Controller {
  static values = { delay: { type: Number, default: 4000 } }

  connect() {
    this.timeout = setTimeout(() => this.dismiss(), this.delayValue)
  }

  disconnect() {
    clearTimeout(this.timeout)
  }

  dismiss() {
    this.element.classList.remove("show") // Bootstrap's .fade transition
    setTimeout(() => this.element.remove(), 150)
  }
}
