# Dot-Z Tactical Sci-Fi UI Design System — Projeto Isabela 3D

Generated and unified via **Stitch MCP** (`stitch`) based on **Dot-Z MMORPG Game UI KIT** (`graphicriver.net/item/dotz-mmorpg-game-ui-kit/34418590`).

## Stitch Project & Screen Registry
- **Stitch Project Name**: `projects/13038045565437728523` (`Projeto Isabela 3D - Dot-Z Sci-Fi UI Kit`)
- **Design System Asset**: `assets/13034513103917434616` (`Dot-Z Tactical Sci-Fi UI System (Isabela 3D)`)
- **Generated Screens (`docs/ui_stitch/screens/`)**:
  1. `main_menu` (`937bfe6c2de54d7fa758c1944c396bf1`) — `main_menu.html`, `main_menu.png`
  2. `combat_explore_hud` (`27355693f2544e988a546c4b21b13f26`) — `combat_explore_hud.html`, `combat_explore_hud.png`
  3. `settings_modal` (`486da54fd83d406582979ccf046eda7e`) — `settings_modal.html`, `settings_modal.png`
  4. `character_lookdev_studio` (`e475425dc14845109aafdf8762c3c754`) — `character_lookdev_studio.html`, `character_lookdev_studio.png`
  5. `tactical_modals_pack` (`14dfbf515c47466d94c1eefe7775a56b`) — `tactical_modals_pack.html`, `tactical_modals_pack.png`

---

## Color Tokens Mapped to Godot (`DotZUITheme`)
| Token | Hex | Godot `Color` | Usage |
|---|---|---|---|
| `NAVY_BG` | `#080B24` | `Color(0.031, 0.043, 0.141, 1.0)` | Canvas & deep modal backdrop |
| `NAVY_PANEL` | `#081024` | `Color(0.031, 0.063, 0.141, 0.84)` | Translucent dark-glass panels |
| `MAGENTA_AMBIENT` | `#6E1859` | `Color(0.431, 0.094, 0.349, 0.40)` | Radial atmospheric backdrop glow |
| `TEAL_AMBIENT` | `#0C3358` | `Color(0.047, 0.200, 0.345, 0.45)` | Radial secondary backdrop glow |
| `CYAN` | `#00F0FF` | `Color(0.0, 0.941, 1.0, 1.0)` | Primary borders, rings, active tabs, sliders, shield, XP |
| `CYAN_GLOW` | `#18D8F0` | `Color(0.094, 0.847, 0.941, 0.30)` | Inner luminous header wash & hover fills |
| `CRIMSON` | `#FF1755` | `Color(1.0, 0.090, 0.333, 1.0)` | HP bar, Ammo readout, Defeated crest, locked items |
| `AMBER` | `#FF8A00` | `Color(1.0, 0.541, 0.0, 1.0)` | Boss bar, warning/power accents, selected upgrade highlight |
| `LIME` | `#7CFF3B` | `Color(0.486, 1.0, 0.231, 1.0)` | Positive buffs, completed states, discovered markers |
| `SLATE` | `#5C7A99` | `Color(0.361, 0.478, 0.600, 0.75)` | Inactive borders, ruler ticks, neutral frames |
| `TEXT_MAIN` | `#FFFFFF` | `Color(1.0, 1.0, 1.0, 1.0)` | Primary text & active icons |
| `TEXT_MUTED` | `#8AA4BE` | `Color(0.541, 0.643, 0.745, 1.0)` | Secondary labels & subtitles |

## Typography & Geometry Tokens
- **Display Font**: `Orbitron` (`Orbitron-Bold.ttf`, `Orbitron-SemiBold.ttf`) — screen titles, headers, wave/damage counters, boss labels.
- **Body / Button / Telemetry Font**: `Chakra Petch` (`ChakraPetch-Medium.ttf`, `ChakraPetch-SemiBold.ttf`, `ChakraPetch-Bold.ttf`) — full PT-BR diacritics, sharp tactical chamfers, high legibility.
- **Shaders (`shaders/ui_dotz_*.gdshader`)**:
  - `ui_dotz_backdrop.gdshader`: Midnight navy `#080B24`, radial `#6E1859` & `#0C3358`, 45° diagonal dashed diamond grid.
  - `ui_dotz_panel.gdshader`: Dark translucent glass, subtle horizontal scanlines, top cyan inner wash, corner micro-brackets, optional 45° diagonal left-edge hatch strip.
  - `ui_dotz_bar.gdshader`: Skewed parallelogram segmented progress fill (`fill_ratio`, `segments`, `skew_x`) with bright leading segment bloom.
- **Vector SVG Kit (`assets/ui/dotz/*.svg`)**: Concentric cyan/crimson ring frames, holographic pedestal, double-stroked hex crests, padlock icon, slider thumb `>>`, pill toggles, and crisp sci-fi navigation icons.
