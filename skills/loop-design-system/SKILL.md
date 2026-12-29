---
name: loop-design-system
description: Keep every screen change inside the visual language of the project, with or without a formal design system. Mandatory before editing any screen or style file, in all tracks.
---

# loop-design-system

Read `design_system` in `.loop/perfil.json`.

## A. The project HAS a design system
1. Open the files listed in `design_system.arquivos` (tokens, components, documentation).
2. Map each UI element of the task to a component or token: `element -> component/token`.
3. Use only what exists. Never invent a colour, class, size or component.
4. No equivalent component: stop with `DIVERGENCIA_CRITICA` and ask. Do not improvise.

## B. The project has NO design system
1. Find the existing screen most similar to the one in the task. It is the reference.
2. Copy its structure, spacing, component library, colours and texts. Reuse its classes and variables.
3. Name the reference screen in the result.
4. New project with no screen at all: use the component library already installed, with its default theme. Keep one font, one accent colour and one spacing scale. Tell the PO that a design decision is pending.

## In both cases
- One primary action per view. The others are neutral.
- Colour is never the only signal. Add text or an icon.
- Third-party style guides are ideas. The project always wins.
- Skills in `.loop/skills-projeto/` win over this one.

## Output
The map (`mapa_ds`): one line per element, with the component, token or reference file used.
