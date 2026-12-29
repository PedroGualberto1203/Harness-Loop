---
name: loop-code-craft
description: Reuse what exists and choose the smallest correct solution. Load in every plan (decide) and implementation (apply), backend or frontend.
---

# loop-code-craft

SEARCH -> CHOOSE -> JUSTIFY -> VERIFY

## 1. SEARCH (before writing anything)
- Search by concept, not only by exact name. Try synonyms and the words the user sees on screen.
- Look for a function, helper, constant, base class, query, component, style or test fixture that already does it.
- Exists and fits: reuse. Exists but partial: extend it. Truly absent: write it in the layer that owns the concept.
- Record what you searched.

## 2. CHOOSE
Weigh three things, on purpose:
- **Performance:** few round trips, no query inside a loop, no data loaded and thrown away.
- **Clarity:** the smallest change that a reviewer can follow. No option or abstraction for a future that nobody asked for.
- **Fit:** right layer, existing pattern, no new dependency.

## 3. JUSTIFY
One line in the plan: what was reused (path), what is new, and why this approach won.

## 4. VERIFY
Read your diff once more. No near copy of something that exists, no magic number that is already a constant, no unrelated change.

## Frontend
- Reuse components, partials, shared modules and tokens before new markup or CSS.
- One place for configuration of tables, selects and dialogs. Do not repeat options per screen.

## Do not
- Copy and paste a similar block because it is faster.
- Refactor code outside the task.
