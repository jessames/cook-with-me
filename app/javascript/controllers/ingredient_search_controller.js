
import { Controller } from "@hotwired/stimulus"

// Words in a spoken list that aren't ingredients. Only words that matched no
// ingredient are checked against these.
const FILLERS = new Set([
  "i", "i've", "i'm", "got", "have", "a", "an", "the", "some", "and", "also",
  "of", "my", "there", "is", "are", "add", "please", "plus", "with",
  "um", "uh", "okay", "ok", "so", "thank", "thanks", "you", "don't", "any",
  "in", "fridge", "freezer", "cupboard", "pantry", "kitchen", "leftover", "leftovers",
  "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
  "eleven", "twelve", "dozen", "half", "quarter", "few", "couple", "bit", "lot",
  "g", "kg", "ml", "l", "gram", "grams", "kilo", "kilos", "litre", "litres", "liter", "liters",
  "cup", "cups", "tbsp", "tsp", "tablespoon", "tablespoons", "teaspoon", "teaspoons",
  "oz", "ounce", "ounces", "lb", "lbs", "pound", "pounds",
  "can", "cans", "tin", "tins", "pack", "packs", "packet", "packets", "bag", "bags", "jar", "jars"
])

// Digits, with or without a unit: "2", "1.5kg", "1/2"
const QUANTITY = /^\d+([.,/]\d+)?(g|kg|ml|l|oz|lb|lbs)?$/

export default class extends Controller {
  static targets = ["input", "suggestions", "selected", "emptyMessage", "mealType", "servings", "heard"]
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
    this.heardTarget.textContent = ""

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

  // Adds every ingredient named in a voice transcript and lists what wasn't found
  addFromSpeech({ detail: { text } }) {
    const { found, unknown } = this.matchSpeech(text)

    found.forEach(ingredient => {
      if (!this.selectedIngredients.some(item => item.id === ingredient.id)) {
        this.selectedIngredients.push(ingredient)
      }
    })
    this.heardTarget.textContent = this.heardMessage(found, unknown)

    this.renderSelected()
    this.save()
  }

  heardMessage(found, unknown) {
    if (unknown.length) return `Not found: ${[...new Set(unknown)].join(", ")}`

    return found.length ? "" : "Nothing recognised. Please try again."
  }

  // Takes the longest ingredient name at each word, never across punctuation
  matchSpeech(text) {
    const byName = new Map(this.ingredientsValue.map(item => [item.name.toLowerCase(), item]))
    const longest = Math.max(1, ...[...byName.keys()].map(name => name.split(" ").length))
    const found = []
    const unknown = []

    text.toLowerCase().replaceAll("\u2019", "'").split(/[;!?]|(?<!\d)[.,]|[.,](?!\d)/).forEach(segment => {
      const words = segment.split(/\s+/).filter(Boolean)
      let missed = []
      const flush = () => {
        if (missed.length) unknown.push(missed.join(" "))
        missed = []
      }

      for (let start = 0; start < words.length;) {
        let size = Math.min(longest, words.length - start)
        let match

        for (; size > 0 && !match; size--) {
          const phrase = words.slice(start, start + size).join(" ")
          match = this.nameForms(phrase).map(form => byName.get(form)).find(Boolean)
          if (match) break
        }

        if (match) {
          flush()
          found.push(match)
          start += size
        } else {
          FILLERS.has(words[start]) || QUANTITY.test(words[start]) ? flush() : missed.push(words[start])
          start += 1
        }
      }
      flush()
    })

    return { found, unknown }
  }

  // The phrase as said, then with its last word made singular or plural
  nameForms(phrase) {
    return [
      phrase,
      `${phrase}s`,
      `${phrase}es`,
      phrase.replace(/s$/, ""),
      phrase.replace(/es$/, ""),
      phrase.replace(/ies$/, "y"),
      phrase.replace(/y$/, "ies")
    ]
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
