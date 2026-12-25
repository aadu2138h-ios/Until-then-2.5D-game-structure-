# Until-then-2.5D-game-structure-

this is the gobat structure for making a 2.5D game just like until then

## Repository Structure

- `Noise_And_Quiet/` — Godot 4.8 project for **Noise & Quiet (Chapter 1)**, a 2.5D side-scrolling narrative visual novel (includes the full anxiety meter, steady-breathing mechanic, and dynamic audio).
- `docs/` — Story Bible, instruction docs, Chapter 1–15 dialogue drafts, and Day 1 session summary (`.txt`).
- `art_concepts/` — Raw character sheets, maps, and NPC concept PNGs (`Main cheracters/`, `Map/`, `NPC/`).

> **Alternate variant branch:** A newer 2026-12-12 copy of `Noise_And_Quiet/` with the anxiety UI and mechanic disabled (7 modified files) is preserved on the `variant-no-anxiety` branch so no work is lost. Note that on that branch, `chapter_01.json` dialogue/objectives and `tools/verify_ch1.gd` assertions still reference the anxiety mechanic.

## Running the Game (Godot 4.8)

1. Install [Godot 4.8](https://godotengine.org/) (standard Windows build or via `winget install --id GodotEngine.GodotEngine`).
2. Either double-click:
   - `Noise_And_Quiet\run_game.bat` to launch Chapter 1 directly, or
   - `Noise_And_Quiet\open_editor.bat` to open the project in the Godot editor.
3. Or open `Noise_And_Quiet/project.godot` directly from the Godot Project Manager.

The `.godot/` cache directory is intentionally excluded via `.gitignore`; Godot regenerates it automatically on first open/import.

## Notes

- `Noise_And_Quiet/tools/capture_screenshots.gd` and `Noise_And_Quiet/tools/process_uploaded_art.py` are one-off local development scripts and still contain original machine-specific capture/source paths.
