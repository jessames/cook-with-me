# Chat send feedback and auto-scroll — design (small change)

## Intent
Sending a message to Cooking Cat gives no visible sign it was submitted: the request waits for the AI and then
adds the user's message and the reply together. The chat also doesn't scroll to new messages. A cooking user
should see at a glance that their message went through and where the answer is.

## Goals
- The user's message appears in the chat as soon as they hit send.
- A "Cooking Cat is thinking…" bubble shows under it until the reply replaces it.
- The send button is visibly disabled and shows a spinner while sending; a second send is not possible.
- The chat opens at the newest message, scrolls to the bottom on send, and when the reply arrives scrolls to
  the **start** of the reply so long answers are read from the top.
- If the request fails (server error or no network): remove the thinking bubble and the temporary message, show
  a short "couldn't send" note, keep the typed text so the user can retry. The chat stays usable.

## Non-goals / anti-goals
- No streaming replies, no background jobs, no server or database changes.
- The temporary message must be inserted as text, never as HTML.
- No duplicate user message once the real one arrives.

## Approaches
1. **Show the message immediately with a thinking bubble (chosen).** One Stimulus controller; server unchanged.
2. Spinner on the button only: less code, but the sent message stays invisible while waiting. Rejected.

## Constraints
Hotwire (Turbo + Stimulus via importmap, no Node build). The chat lives in the `cook_chat_frame` Turbo frame
inside a Bootstrap fullscreen modal, loaded while the modal is still hidden. Turbo already sets `disabled` on
the submit button during submission; only the visual state is missing. Existing bubble styles are reused.

## Known limitation
The server saves the user message before calling the AI, so after an AI failure that message is still stored
without a reply: it reappears on reload, and a retry stores it again. Fixing that is a server change, left out.

## Left to the builder
Controller structure, markup for the temporary bubbles, spinner and wording details, how scrolling is triggered.
