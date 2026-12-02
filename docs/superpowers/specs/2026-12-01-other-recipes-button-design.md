# "Show me other recipes" button — design

## Intent
On the suggestions page (`recipes#results`), a user who doesn't like any of the 3 suggested recipes can ask for
more options **with the same ingredients and meal type**. A new search with different ingredients starts from the
top again.

## Goals
- Each click shows the next 3 best matches: set 1 = ranks 1–3, set 2 = 4–6, and so on. Nothing repeats.
- On the last set, hide the button and show "That's all the recipes for these ingredients. Try adding a few
  more." On set 2 or later, also show a "Start again from the best matches" link back to set 1.
- "← Back to Suggestions", favourite toggles and Cooking Cat all keep the current set.

## Non-goals
- Random or shuffled order.
- Remembering disliked recipes across searches.
- Remembering the set inside a cook session (Back from cooking returns to set 1).

## Anti-goals
- Weak matches shown ahead of stronger ones.
- Cooking Cat talking about recipes that aren't on screen.

## Approaches considered
1. **Set number in the URL (`&set=2`)**: chosen. No database change, browser Back and refresh work, and every
   link just passes the number along.
2. Store the current set on `SuggestionChat`: rejected. It needs a migration, two tabs would conflict, and there
   is no chat when there are no results.
3. A list of seen recipe ids in the URL: rejected. URLs get long and every link has to carry the list.

## Design
- `RecipeMatcher.new(ids, meal_type:, set: 1)`:
  - `call` returns that set's slice of the full ranking.
  - `more?` says whether a later set exists.
  - A set below 1 is clamped to 1.
- `RecipesController#results`:
  - Reads `params[:set]` and sets `@results` and `@more`.
  - Redirects to set 1 if a set above 1 is empty.
- `SuggestionChat#suggestions(set:)`, `SuggestionMessagesController` and `messages/_form` carry `set`, so the
  cat's context lists the recipes currently on screen.
- `results.html.erb`, `show.html.erb` and `FavoritesController` pass `set` along in every link and redirect.

## Left to the builder
Exact styling or spacing of the button and end message. Reuse existing button classes where possible.
