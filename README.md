# Tampt

Tampt is a Flutter-based Android app that turns rough ideas into clear, structured prompts for learning, writing, and coding. It asks clarifying questions when needed and produces an editable prompt you can copy or share with your preferred AI tool.

## Planned MVP

- Choose a purpose, or use the default **Automatic** setting.
- Choose **Quick**, **Balanced**, or **Deep** clarification, with up to one, three, or five questions respectively. Balanced is the default.
- Review, edit, copy, or share the resulting prompt. Resume drafts and reopen saved prompts from local history.

## Repository layout

| Folder | Contents |
| --- | --- |
| `backend/` | FastAPI service (`/v1/compose`, `/v1/reports`) with a deterministic fake provider and a Gemini adapter. See `backend/README.md`. |
| `mobile/` | Flutter Android app built from the Figma design (Light and Dark). See `mobile/README.md`. |

## Project status

Core flow implemented: start, purpose and depth, data notice, clarification, result editing, copy and share, local history, and settings. Reporting and answer-level revision are still to come.
