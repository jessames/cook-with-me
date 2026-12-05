import { Controller } from "@hotwired/stimulus"

// Gives a <select> an app-styled dropdown. The select stays in the page, hidden,
// as the source of truth: choosing an option sets it and fires its change event,
// and it is read again whenever it changes.
export default class extends Controller {
  static targets = ["select"]

  connect() {
    this.element.querySelectorAll("[data-dropdown-built]").forEach((node) => node.remove())
    this.build()
    this.selectTarget.addEventListener("change", this.refresh)
    document.addEventListener("click", this.clickOutside)
    this.refresh()
  }

  disconnect() {
    this.selectTarget.removeEventListener("change", this.refresh)
    document.removeEventListener("click", this.clickOutside)
    this.element.querySelectorAll("[data-dropdown-built]").forEach((node) => node.remove())
  }

  build() {
    const select = this.selectTarget
    const id = select.id || `dropdown-${Math.random().toString(36).slice(2)}`

    this.button = document.createElement("button")
    this.button.type = "button"
    this.button.id = `${id}-button`
    this.button.className = "app-dropdown__button"
    this.button.setAttribute("aria-haspopup", "listbox")
    this.button.setAttribute("aria-expanded", "false")
    this.button.setAttribute("aria-controls", `${id}-menu`)
    const label = select.id && document.getElementById(`${select.id}_label`)
    if (label) this.button.setAttribute("aria-labelledby", `${label.id} ${this.button.id}`)
    this.button.dataset.dropdownBuilt = ""
    this.button.addEventListener("click", () => this.toggle())
    this.button.addEventListener("keydown", (event) => this.buttonKey(event))

    this.menu = document.createElement("ul")
    this.menu.id = `${id}-menu`
    this.menu.className = "app-dropdown__menu"
    this.menu.setAttribute("role", "listbox")
    this.menu.tabIndex = -1
    this.menu.hidden = true
    this.menu.dataset.dropdownBuilt = ""
    this.menu.addEventListener("keydown", (event) => this.menuKey(event))

    this.options = [...select.options].map((option) => {
      const item = document.createElement("li")
      item.className = "app-dropdown__option"
      item.setAttribute("role", "option")
      item.tabIndex = -1
      item.dataset.value = option.value
      item.textContent = option.textContent
      item.addEventListener("click", () => this.choose(item))
      this.menu.append(item)
      return item
    })

    select.setAttribute("tabindex", "-1")
    select.setAttribute("aria-hidden", "true")
    select.classList.add("app-dropdown__native")
    select.after(this.button, this.menu)
  }

  // Shows the select's current value on the button
  refresh = () => {
    const current = this.options.find((item) => item.dataset.value === this.selectTarget.value) || this.options[0]
    this.options.forEach((item) => item.setAttribute("aria-selected", String(item === current)))
    this.button.textContent = current?.textContent || ""
  }

  clickOutside = (event) => {
    if (!this.menu.hidden && !this.element.contains(event.target)) this.close()
  }

  toggle() {
    this.menu.hidden ? this.open() : this.close()
  }

  open() {
    this.menu.hidden = false
    // Opens upwards when there is no room below, e.g. controls at the bottom of the screen
    const room = window.innerHeight - this.button.getBoundingClientRect().bottom
    this.menu.classList.toggle("app-dropdown__menu--up", room < this.menu.offsetHeight + 16)
    this.button.setAttribute("aria-expanded", "true")
    this.focusOption(this.options.find((item) => item.getAttribute("aria-selected") === "true") || this.options[0])
  }

  close({ refocus = false } = {}) {
    this.menu.hidden = true
    this.button.setAttribute("aria-expanded", "false")
    if (refocus) this.button.focus()
  }

  choose(item) {
    if (this.selectTarget.value !== item.dataset.value) {
      this.selectTarget.value = item.dataset.value
      this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
    }
    this.refresh()
    this.close({ refocus: true })
  }

  focusOption(item) {
    item?.focus()
  }

  buttonKey(event) {
    if (["ArrowDown", "ArrowUp"].includes(event.key)) {
      event.preventDefault()
      this.open()
    }
  }

  menuKey(event) {
    const index = this.options.indexOf(document.activeElement)
    const keys = {
      ArrowDown: () => this.focusOption(this.options[Math.min(index + 1, this.options.length - 1)]),
      ArrowUp: () => this.focusOption(this.options[Math.max(index - 1, 0)]),
      Home: () => this.focusOption(this.options[0]),
      End: () => this.focusOption(this.options[this.options.length - 1]),
      Enter: () => this.choose(document.activeElement),
      " ": () => this.choose(document.activeElement),
      Escape: () => this.close({ refocus: true }),
      Tab: () => this.close()
    }
    const action = keys[event.key]
    if (!action) return
    if (event.key !== "Tab") event.preventDefault()
    action()
  }
}
