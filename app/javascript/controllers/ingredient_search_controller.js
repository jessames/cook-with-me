
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "suggestions", "selected", "emptyMessage", "mealType", "servings"]
  static values = { ingredients: Array, reset: Boolean }

  static storageKey = "cookWithMe.home"

  connect() {
    this.selectedIngredients = []

    if (this.resetValue) {
      this.clearSaved()
      this.dropFreshParam()
    } else {
      this.restore()
    }

    this.renderSelected()
  }

  // Keeps the picks in this tab so visiting other pages doesn't lose them.
  save() {
    this.write({
      ids: this.selectedIngredients.map(ingredient => ingredient.id),
      mealType: this.mealTypeTarget.value,
      servings: this.servingsTarget.value
    })
  }

  restore() {
    const saved = this.read()
    if (!saved) return

    const ids = Array.isArray(saved.ids) ? saved.ids : []
    this.selectedIngredients = ids
      .map(id => this.ingredientsValue.find(ingredient => ingredient.id === id))
      .filter(Boolean)

    if (saved.mealType) {
      this.mealTypeTarget.value = saved.mealType
      // So the styled dropdown shows it
      this.mealTypeTarget.dispatchEvent(new Event("change"))
    }
    if (saved.servings) this.servingsTarget.value = saved.servings
  }

  read() {
    try {
      return JSON.parse(sessionStorage.getItem(this.constructor.storageKey))
    } catch {
      return null
    }
  }

  write(state) {
    try {
      sessionStorage.setItem(this.constructor.storageKey, JSON.stringify(state))
    } catch {
      // Storage can be unavailable (e.g. private mode); the page still works.
    }
  }

  clearSaved() {
    try {
      sessionStorage.removeItem(this.constructor.storageKey)
    } catch {
      // See write().
    }
  }

  // So reloading the page later restores picks instead of clearing them again.
  dropFreshParam() {
    const url = new URL(window.location.href)
    url.searchParams.delete("fresh")
    window.history.replaceState(window.history.state, "", url)
  }

  search() {
    const query = this.inputTarget.value.trim().toLowerCase()
    this.suggestionsTarget.innerHTML = ""

    if (!query) return

    const matches = this.ingredientsValue
      .filter(ingredient => !this.selectedIngredients.some(selected => selected.id === ingredient.id))
      .map(ingredient => ({ ingredient, rank: this.matchRank(ingredient.name.toLowerCase(), query) }))
      .filter(match => match.rank !== null)
      .sort((a, b) =>
        a.rank - b.rank ||
        a.ingredient.name.length - b.ingredient.name.length ||
        a.ingredient.name.localeCompare(b.ingredient.name)
      )
      .map(match => match.ingredient)

    matches.slice(0, 10).forEach(ingredient => {
      const button = document.createElement("button")
      button.type = "button"
      button.className = "ingredient-suggestion"
      button.textContent = ingredient.name
      button.dataset.id = ingredient.id
      button.dataset.action = "click->ingredient-search#addIngredient"

      this.suggestionsTarget.appendChild(button)
    })
  }

  // How closely a name matches the query: 0 starts with it, 1 has a word that
  // starts with it, 2 contains it elsewhere, null no match.
  matchRank(name, query) {
    if (name.startsWith(query)) return 0
    if (name.split(/[\s,()-]+/).some(word => word.startsWith(query))) return 1
    if (name.includes(query)) return 2
    return null
  }

  addIngredient(event) {
    const id = Number(event.currentTarget.dataset.id)
    const ingredient = this.ingredientsValue.find(item => item.id === id)

    if (!ingredient) return
    if (this.selectedIngredients.some(item => item.id === id)) return

    this.selectedIngredients.push(ingredient)

    this.inputTarget.value = ""
    this.suggestionsTarget.innerHTML = ""

    this.renderSelected()
    this.save()
  }

  removeIngredient(event) {
    const id = Number(event.currentTarget.dataset.id)

    this.selectedIngredients = this.selectedIngredients.filter(
      ingredient => ingredient.id !== id
    )

    this.renderSelected()
    this.save()
  }

  renderSelected() {
    this.selectedTarget.innerHTML = ""

    this.selectedIngredients.forEach(ingredient => {
      const card = document.createElement("div")
      card.className = "selected-ingredient-card"

      // Ingredient thumbnail from our database
      const imageContainer = document.createElement("div")
      imageContainer.className = "ingredient-image-container"

      if (ingredient.image_url) {
        const image = document.createElement("img")
        image.src = ingredient.image_url
        image.alt = ingredient.name
        image.className = "selected-ingredient-image"
        image.loading = "lazy"

        image.onerror = () => {
          image.remove()
          imageContainer.innerHTML = '<i class="fa-solid fa-utensils" aria-hidden="true"></i>'
          imageContainer.classList.add("ingredient-image-placeholder")
        }

        imageContainer.appendChild(image)
      } else {
        imageContainer.innerHTML = '<i class="fa-solid fa-utensils" aria-hidden="true"></i>'
        imageContainer.classList.add("ingredient-image-placeholder")
      }

      // Ingredient name
      const name = document.createElement("span")
      name.className = "selected-ingredient-name"
      name.textContent = ingredient.name

      // Hidden field containing the ingredient ID
      const hiddenInput = document.createElement("input")
      hiddenInput.type = "hidden"
      hiddenInput.name = "ingredients[]"
      hiddenInput.value = ingredient.id

      // Remove button
      const removeButton = document.createElement("button")
      removeButton.type = "button"
      removeButton.className = "remove-ingredient-button"
      removeButton.innerHTML = '<i class="fa-solid fa-xmark" aria-hidden="true"></i>'
      removeButton.setAttribute("aria-label", `Remove ${ingredient.name}`)
      removeButton.dataset.id = ingredient.id
      removeButton.dataset.action = "click->ingredient-search#removeIngredient"

      // Assemble the card
      card.appendChild(imageContainer)
      card.appendChild(name)
      card.appendChild(hiddenInput)
      card.appendChild(removeButton)

      this.selectedTarget.appendChild(card)
    })

    this.emptyMessageTarget.hidden = this.selectedIngredients.length > 0
  }
}
