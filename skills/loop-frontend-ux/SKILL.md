---
name: loop-frontend-ux
description: UX checklist for screens - states, feedback, forms, accessibility and responsiveness. Load when the task touches a form, table, modal or loading and error states.
---

# loop-frontend-ux

## Four states (every view with data)
- **Loading:** never a frozen blank screen. First load: placeholder of the layout. Button action: the button itself shows progress and is disabled.
- **Empty:** say why it is empty and what to do next.
- **Error:** friendly message and a way to retry. Technical detail goes to the log, never to the screen.
- **Populated:** the normal state.

## Feedback
- Use the dialog and toast of the project, never native `alert`, `confirm` or `prompt`.
- Destructive action asks for confirmation and names what will be lost.
- Every action that changes data shows success or failure.
- No double submit.

## Forms
- The server validates. The client repeats key rules only for quick feedback.
- Message next to the field. Keep what the user typed when validation fails.
- Numbers, money and dates in the format of the project language.

## Accessibility and width
- Label tied to each input. `aria-label` on icon-only buttons. Visible focus. Keyboard reaches everything.
- No horizontal scroll at the widths in `app.larguras` of `.loop/perfil.json`.
- User data is always escaped before it enters the page.

## Output
PASS or WARN per area (states, feedback, forms, accessibility, width) and any backend need.
