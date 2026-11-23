# Plano Mestre — Expansão do Modo Exploração (*Minecraft × Skyrim × Blade Runner*)

> **Escopo:** Evoluir o Modo Exploração (`scenes/game/explore_world.tscn`) para um mundo aberto vasto, delimitado, vivo e rejogável por *seed*, reunindo todos os biomas do Modo Sobrevivência (Deserto + Oásis, Dunas/Pirâmide, Montanhas de Gelo, Caldeira Vulcânica, Destroços da Nave-Mãe, Floresta Árida e Ruínas Blade Runner), *Save/Load* exato, progressão RPG, descoberta/mapa/viagem rápida, cidadelas multi-nível, masmorras instanciadas e eventos dinâmicos.

---

## 1. Documentos por Fase
1. **[Fase 1 — Biomas Visuais, `Texture2DArray`, Oásis & Atmosfera](EXPLORE_PHASE_1_VISUAL_BIOMES.md)**
2. **[Fase 2 — Limites do Mundo, Seeds, Perfis & Save/Load](EXPLORE_PHASE_2_SEEDS_SAVE_LOAD.md)**
3. **[Fase 3 — Progressão RPG, Registro de POIs, Bússola, Mapa & Fast Travel](EXPLORE_PHASE_3_PROGRESSION_MAP_TRAVEL.md)**
4. **[Fase 4 — Cidades Multi-Tier, Masmorras Instanciadas, World Bosses & Eventos](EXPLORE_PHASE_4_CITIES_DUNGEONS_EVENTS.md)**

---

## 2. Arquitetura & Dependências entre Fases

```mermaid
flowchart LR
    P1["Fase 1: 7 Biomas + Texture2DArray + Oásis + Atmosfera 24h"] --> P2["Fase 2: Limites 4096m + Perfis + SessionState + Save/Load"]
    P2 --> P3["Fase 3: XP/Upgrades + POIRegistry + Bússola + Mapa 128x128 + Fast Travel"]
    P3 --> P4["Fase 4: Cidades Multi-Tier + Cavernas/Bunkers y=-450 + Bosses + DropPods"]
```

---

## 3. Inventário de Assets: Reuso vs. Criação/Download

### 3.1 Assets Existentes Reaproveitados
- **Blade Runner (`assets/ENV_ExploreBR/`):** `13` `.glb`s (`BR_Monolith_Slant`, `BR_Tower_Tiered`, `BR_Tower_Spire`, `BR_Ruin_Apartment`, `BR_Ruin_Civic`, `BR_Casino_Rotunda`, `BR_Viaduct_Span`, `BR_Rock_Cluster_A/B`, `BR_Streetlamp`, `BR_Dead_Tree`, `BR_Billboard_Ruin`, `BR_Wrecked_Spinner`) + `18` texturas `br_*.jpg`.
- **4 Kits Survival (`assets/ENV_*`):** `ENV_SandPyramid`, `ENV_CryoGlacier`, `ENV_VolcanicCaldera`, `ENV_MothershipInterior` (`BACKDROP`, `FLOOR`, `6× TILE_*.glb` cada).
- **Props Costeiros/Dunas:** `ENV_CoastProps/SM_Coast*.glb` (`4`), `ENV_DesertCoast/SM_{DesertDunes,ShoreRocks}.glb`.
- **PBR AmbientCG (`assets/textures/pbr_aaa/`):** `Ground054`, `Rock061`, `Rock064`, `Snow014`, `Ice003`, `Lava004`, `Bricks106A`, `CorrugatedSteel009`, `Metal064`.
- **PBR Poly Haven (`assets/textures/pbr/`):** `coast_sand_01`, `dark_rock_02`, `large_sandstone_blocks_01`, `sandstone_cracks`, `snow_02`, `metal_plate_02`, `blue_metal_plate`.
- **Shaders & Entidades:** `arena_water.gdshader`, `biome_lava_sea.gdshader`, `biome_aurora.gdshader`, `vfx_*.gdshader` (`4`), `SK_Droid_{Small,Tall}`, `SK_Mech_{Leela,Mike,Stan,George}`, `SK_Boss_{Reaper,Valkyrie}`, `OrbitalDropPod`, `PickupCrate`.

### 3.2 Novos Assets a Baixar & Modelar
- **Download PBR (`tools/fetch_aaa_assets.py` → `assets/textures/pbr_aaa/`):** validar slugs na API `ambientcg.com` e baixar `4` packs (`Grass004`/`Ground037` floresta/oásis, `Mud002`/`Ground048` margem úmida, `Bark012`/`Wood066` troncos/madeira, `Concrete034`/`Tiles107` praças/bunkers) com `compress/mode=2`, `mipmaps/generate=true`, `process/size_limit=1024`.
- **Modelos Blender (`blend_sources/gen_explore_biome_kits.py` → `assets/ENV_ExploreBiomes/`):**
  - *Fase 1:* `EXP_Palm_Tree.glb`, `EXP_Oasis_Reeds.glb`, `EXP_Pyramid_Landmark.glb`, `EXP_Sandstone_Obelisk.glb`, `EXP_Pine_Tree.glb`, `EXP_Forest_Bush.glb`, `EXP_Mossy_Boulder.glb`, `EXP_Frozen_Pine.glb`, `EXP_Ice_Spire.glb`, `EXP_Cryo_Crystal.glb`, `EXP_Basalt_Column.glb`, `EXP_Obsidian_Spire.glb`, `EXP_Magma_Vent.glb`, `EXP_Mothership_Pylon.glb`, `EXP_Crash_Hull.glb`.
  - *Fase 3:* `EXP_FastTravel_Beacon.glb`.
  - *Fase 4:* `EXP_City_Gate.glb`, `EXP_City_Citadel.glb`, `EXP_City_Terrace_Tower.glb`, `EXP_City_Market_Stall.glb`, `EXP_City_Bridge.glb`, `EXP_Portal_Cave_Mouth.glb`, `EXP_Portal_Bunker_Hatch.glb`, `EXP_Dungeon_Corridor.glb`, `EXP_Dungeon_Chamber.glb`, `EXP_Dungeon_Altar.glb`, `EXP_Loot_Chest.glb`.

---

## 4. Invariantes Obrigatórios & Correções Estruturais
1. **Regra `< 300` linhas (`scripts/game/*.gd`):** Todo script novo deve mirar `< 250` linhas. Nunca inflar `weapon_loadout.gd` (`292`), `main_menu_controller.gd` (`294`), `explore_world_manager.gd` (`290`), `explore_world_sampler.gd` (`286`) ou `player_controller.gd` (`298`).
2. **Preservação do Survival & Cenas Base:** `main_isabela_scene.tscn`, `playable_arena.tscn`, `test_fase1..5_*.tscn` e `SK_Isabela.glb` permanecem intactos. `MainMenuController.get_menu_buttons()` continua retornando exatamente os `4` botões originais + `get_explore_button()`.
3. **Bugs Pré-Existentes Corrigidos no Plano:**
   - `explore_enemy_spawner.gd:226`: corrigir `_db.get_pickup_cfg(pid)` → `_db.get_pickup(pid)`.
   - `player_controller.gd:262,282` e `player_combat_helper.gd:76`: usar altura da água local/mar (`ExploreWaterHelper.get_water_surface_y`) quando `unbounded_movement == true`, evitando arrasto em terra seca entre `-12 m` e `+0.08 m`.
   - `game_over_modal_ui.gd:125` vs `explore_hud.gd:72`: corrigir chave `elapsed_s` e crosshair dinâmico pela arma ativa.
   - `orbital_drop_pod.gd:43,78,81` e `boss_visuals_helper.gd:232`: respeitar `target_pos.y` / `pos.y` em vez de forçar `y = 0.0`.
4. **VRAM & Performance:** Novas texturas em `compress/mode=2` + `size_limit=1024`; `Texture2DArray` com formato normalizado (`decompress()` + formato/dimensão/mipmap idênticos); geração de mapa `128×128` assíncrona no `WorkerThreadPool`.
5. **Backups & Changelog:** Backup timestamped em `.backups/` antes de editar arquivos existentes e registro cirúrgico em `CHANGELOG.md`.

---

## 5. Critérios Globais de Aceite
- Trava `< 300` linhas em 100% de `scripts/game/*.gd`.
- Todas as `23` suítes existentes + `4` novas suítes (`test_explore_biomes_v2.gd`, `test_explore_save_and_seeds.gd`, `test_explore_progression_and_map.gd`, `test_explore_cities_dungeons_events.gd`) passando em `--headless`.
- Verificação visual `1920×1080 Vulkan Forward+` (`avg_ms <= 18.0`, zero erros de shader/import) nas capturas obrigatórias das Fases 1 e 4.
