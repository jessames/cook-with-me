import { Controller } from "@hotwired/stimulus"

// Keeps the full-screen chat exactly as big as what is visible. On a phone, the
// on-screen keyboard shrinks the visual viewport and the browser slides the page up,
// which would hide the chat's header and show the page behind it.
export default class extends Controller {
  connect() {
    this.update = this.update.bind(this)
    this.start = this.start.bind(this)
    this.stop = this.stop.bind(this)
    this.element.addEventListener("shown.bs.modal", this.start)
    this.element.addEventListener("hidden.bs.modal", this.stop)
  }

  disconnect() {
    this.element.removeEventListener("shown.bs.modal", this.start)
    this.element.removeEventListener("hidden.bs.modal", this.stop)
    this.stop()
  }

  start() {
    this.viewport = window.visualViewport
    if (!this.viewport) return

    this.viewport.addEventListener("resize", this.update)
    this.viewport.addEventListener("scroll", this.update)
    this.update()
  }

  stop() {
    this.viewport?.removeEventListener("resize", this.update)
    this.viewport?.removeEventListener("scroll", this.update)
    this.viewport = null
    this.element.style.removeProperty("top")
    this.element.style.removeProperty("height")
    this.element.classList.remove("chat-keyboard-open")
  }

  update() {
    const { height, offsetTop } = this.viewport
    this.element.style.top = `${offsetTop}px`
    this.element.style.height = `${height}px`
    // A keyboard takes a big part of the screen; the header makes room by shrinking
    this.element.classList.toggle("chat-keyboard-open", window.innerHeight - height > 150)
  }
}
