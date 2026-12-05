import { Controller } from "@hotwired/stimulus"

// A textarea that grows as the cook types, scrolls once it reaches a maximum height
// and shrinks back to one line when they click out of it.
// Enter sends the message with a keyboard; on a touch screen it adds a new line.
export default class extends Controller {
  connect() {
    this.collapse()
  }

  resize() {
    const el = this.element
    el.style.height = "auto"
    const wanted = el.scrollHeight + (el.offsetHeight - el.clientHeight)
    const height = Math.min(wanted, this.maxHeight())
    el.style.height = `${height}px`
    el.style.overflowY = wanted > height ? "auto" : "hidden"
  }

  // Back to the height of the field's content when the cook returns to it
  expand() {
    this.resize()
  }

  collapse() {
    this.element.style.height = ""
    this.element.style.overflowY = "hidden"
    this.element.scrollTop = 0
  }

  enter(event) {
    if (event.key !== "Enter" || event.shiftKey || event.isComposing) return
    if (window.matchMedia("(pointer: coarse)").matches) return

    event.preventDefault()
    this.element.form?.requestSubmit()
  }

  // The CSS limit, lowered on short screens such as a phone with its keyboard open
  maxHeight() {
    const css = parseFloat(getComputedStyle(this.element).maxHeight) || 144
    const visible = window.visualViewport?.height || window.innerHeight
    return Math.min(css, visible * 0.35)
  }
}
