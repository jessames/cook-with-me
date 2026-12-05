import { Turbo } from "@hotwired/turbo-rails"

// Replaces the browser's confirm() for Turbo's data-turbo-confirm with a dialog
// styled like the rest of the app. Optional data attributes on the form or
// button: data-turbo-confirm-title, -button (confirm label) and -cancel.
function option(name, form, submitter, fallback) {
  return submitter?.dataset[name] || form?.dataset[name] || fallback
}

function confirmDialog(message, form, submitter) {
  return new Promise((resolve) => {
    const dialog = document.createElement("dialog")
    dialog.className = "app-dialog"
    dialog.setAttribute("aria-labelledby", "app-dialog-title")
    dialog.setAttribute("aria-describedby", "app-dialog-message")

    const title = document.createElement("h2")
    title.id = "app-dialog-title"
    title.className = "app-dialog__title"
    title.textContent = option("turboConfirmTitle", form, submitter, "Are you sure?")

    const text = document.createElement("p")
    text.id = "app-dialog-message"
    text.className = "app-dialog__message"
    text.textContent = message

    const cancel = document.createElement("button")
    cancel.type = "button"
    cancel.className = "recipe-secondary-button app-dialog__button"
    cancel.textContent = option("turboConfirmCancel", form, submitter, "Cancel")

    const accept = document.createElement("button")
    accept.type = "button"
    accept.className = "recipes-submit-button app-dialog__button"
    accept.textContent = option("turboConfirmButton", form, submitter, "Yes, continue")

    const actions = document.createElement("div")
    actions.className = "app-dialog__actions"
    actions.append(cancel, accept)
    dialog.append(title, text, actions)

    const close = (answer) => dialog.close(answer ? "confirm" : "cancel")
    cancel.addEventListener("click", () => close(false))
    accept.addEventListener("click", () => close(true))
    // A click on the dimmed backdrop lands on the dialog itself
    dialog.addEventListener("click", (event) => { if (event.target === dialog) close(false) })
    dialog.addEventListener("close", () => {
      dialog.remove()
      resolve(dialog.returnValue === "confirm")
    })

    document.body.append(dialog)
    dialog.showModal()
    cancel.focus()
  })
}

Turbo.config.forms.confirm = confirmDialog
