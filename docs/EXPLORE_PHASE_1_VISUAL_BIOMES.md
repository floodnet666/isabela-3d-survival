# Fase 1 — Biomas Visuais, `Texture2DArray`, Oásis & Atmosfera Dinâmica

## 1. Objetivo
Transformar a diversidade visual do Modo Exploração para que cada região do mapa apresente topografia, solo PBR, vegetação/marcos, água/lava e iluminação atmosférica inconfundíveis, integrando todos os biomas do Modo Sobrevivência.

---

## 2. Biomas Macro-Climáticos (`data/explore_world_spec.json`)
Escalas macro de clima ampliadas (`temp_scale_m = 1350.0`, `moisture_scale_m = 1180.0`) com modulação direta de relevo por clima/bioma em `ExploreWorldSampler`:

| # | `id` | Relevo Característico | Camada Base PBR | Clima / Neblina | Props & Marcos Principais |
| :-: | :--- | :--- | :--- | :--- | :--- |
| 0 | `desert_coast` | Planícies costeiras e bacias de oásis | `coast_sand_01` / `Ground054` | Âmbar claro seco | `EXP_Palm_Tree`, `EXP_Oasis_Reeds`, `SM_ShoreRocks`, água física |
| 1 | `sand_dunes_pyramid` | Dunas altas e planaltos de arenito | `large_sandstone_blocks_01` | Poeira dourada quente | `EXP_Pyramid_Landmark`, `EXP_Sandstone_Obelisk`, `ENV_SandPyramid` |
| 2 | `cryo_glacier` | Picos alpinos (`+22..+78 m`) | `Snow014` / `Ice003` | Azul glacial + `blizzard` + aurora noturna | `EXP_Frozen_Pine`, `EXP_Ice_Spire`, `EXP_Cryo_Crystal`, `ENV_CryoGlacier` |
| 3 | `volcanic_caldera` | Bacias e cristas basálticas escuras | `Rock061` / `Lava004` | Cinza-brasa escuro + `embers` | `EXP_Basalt_Column`, `EXP_Obsidian_Spire`, `EXP_Magma_Vent`, `ENV_VolcanicCaldera` |
| 4 | `mothership_wreck` | Platôs metálicos e vales tecnológicos | `CorrugatedSteel009` / `Metal064` | Névoa ciano industrial | `EXP_Mothership_Pylon`, `EXP_Crash_Hull`, `ENV_MothershipInterior` |
| 5 | `forest_wasteland` | Colinas úmidas e clareiras | `Grass004` / `Ground037` + `Mud002` | Verde-oliva neblinado | `EXP_Pine_Tree`, `EXP_Forest_Bush`, `EXP_Mossy_Boulder` |
| 6 | `ruined_concrete_sprawl` | Vales urbanos e platôs densos | `br_concrete` / `br_road` / `Concrete034` | Smog cobre Blade Runner | `ENV_ExploreBR` (`13` `.glb`s) |

*(Abaixo de `sea_level_m = -12.0 m` permanece `toxic_ash_basin` submersa.)*

---

## 3. Terreno `Texture2DArray` sem Costuras de Interpolação

### Problema Resolvido
Passar índices discretos de textura por vértice em `UV` faz a GPU interpolar linearmente os índices no meio dos triângulos (amostrando biomas errados nas fronteiras).

### Solução Técnica
1. **`scripts/game/explore_biome_materials.gd` (`< 220` L):**
   - Carrega os mapas Albedo, NormalGL e Roughness dos `7` biomas + estrada + penhasco triplanar (`9` camadas).
   - Para cada imagem: chama `decompress()` se comprimida, redimensiona para `1024×1024` se necessário, converte para formato uniforme (`FORMAT_RGBA8` para Albedo+AO e Normal+Rough, ou `FORMAT_R8` separado para Roughness), gera mipmaps (`generate_mipmaps()`) e monta `Texture2DArray` via `create_from_images()`.
2. **`explore_chunk_builder.gd` + `explore_scatter_helper.gd` (`< 180` L):**
   - Extrai `_compute_scatter_batches()` para `explore_scatter_helper.gd` mantendo `explore_chunk_builder.gd` em `< 210` L.
   - Grava **pesos contínuos** dos biomas por vértice em atributos interpoláveis da malha (`ARRAY_COLOR` para camadas `0..3`, `ARRAY_TEX_UV` + `ARRAY_TEX_UV2` para camadas `4..6` + `road_w`).
   - Penhascos (`cliff_w`) são calculados no fragment shader a partir de `v_world_nrm.y` (`smoothstep`), garantindo inclinação nítida sem depender de vértices distantes.
3. **`shaders/explore_terrain_splat.gdshader`:**
   - Normaliza os `7` pesos de bioma + estrada (`Partition of Unity`), mistura apenas camadas com peso `> 0.01`, aplica *triplanar cliff* da camada `8` e escurecimento úmido abaixo de `water_level + 1.2 m`.

---

## 4. Água Física em Oásis, Lava & Correção de Água Rasa
- **`scripts/game/explore_water_helper.gd` (`< 190` L):**
  - Determina bacias de Oásis em `desert_coast` e poços de lava em `volcanic_caldera`.
  - Instancia planos locais nos chunks `LOD0`/`LOD1` com shader leve derivado de `arena_water.gdshader` (Beer-Lambert + refração + cáusticas, sem custo de 4 ripples distantes) ou `biome_lava_sea.gdshader`.
  - Expõe `get_water_surface_y(x, z) -> float` (retorna `sea_level_m` ou altura do oásis local se dentro do raio; `-9999.0` em terra seca).
- **Correção em `player_controller.gd` / `player_combat_helper.gd`:**
  - Quando `player.get_meta("unbounded_movement", false)` está ativo, o arrasto/ripple de água consulta `water_y` via meta/helper em vez da altura fixa `0.08 m`.

---

## 5. Atmosfera Dinâmica 24h por Bioma (`scripts/game/explore_atmosphere.gd`, `< 220` L)
- Substitui a configuração estática em `ExploreKitLibrary.configure_atmosphere()`.
- Mantém ciclo 24h (`1 min real = 2h` no jogo) com `DirectionalLight3D` + `explore_sky_haze.gdshader` + `Environment.fog_light_color`/`fog_density` (preservando `metadata/preserve_distance_fog = true`).
- Interpola suavemente cor do céu, cor/densidade da neblina e partículas locais (`blizzard` no gelo, `embers` no vulcão, `sandstorm` nas dunas) conforme o bioma sob o jogador.

---

## 6. Entregáveis & Verificação da Fase 1
- **Assets:** `4` packs PBR via `tools/fetch_aaa_assets.py` + `15` `.glb`s em `assets/ENV_ExploreBiomes/` via `blend_sources/gen_explore_biome_kits.py`.
- **Teste automatizado (`tests/test_explore_biomes_v2.gd`):** valida os `7` biomas no `ExploreWorldSampler`, criação de `Texture2DArray` com dimensões/formatos uniformes, geração de oásis e `get_water_surface_y`, e preservação de `fog_enabled`.
- **Verificação visual `Forward+`:** 3 capturas (`1920×1080`) — Oásis no Deserto, Transição Floresta/Ruínas, Montanha de Gelo/Caldeira — com `avg_ms <= 18.0` e zero erros de shader.
