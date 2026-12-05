# GEMINI.md — Contexto e Regras para Agentes de IA

Este arquivo fornece contexto técnico estruturado para agentes de IA (Antigravity, Gemini CLI, Claude Code, Codex ou colaboradores assistidos por IA) atuarem com segurança neste repositório e retomarem o trabalho em novas sessões sem perda de contexto.

---

## 1. Visão Geral do Projeto
- **Nome:** Projeto Isabela 3D — Wave Survival Action Game
- **Engine:** Godot `4.7.2-stable` (`Forward+`, `config/features = PackedStringArray("4.7", "Forward Plus")`)
- **Arte 3D / Pipeline:** Blender `5.2+` (`.blend` em `blend_sources/`, exportação `.glb` Y-up em `assets/`)
- **Fonte Única de Balanceamento:** `data/game_balance.json` (lido por `scripts/game/balance_db.gd`)
- **Cena Inicial (`run/main_scene` em `project.godot`):** `res://scenes/game/main_menu.tscn` (Menu Principal → `res://scenes/game/playable_arena.tscn`)
- **CI Automático (`.github/workflows/godot-tests.yml`):** roda em todo `push` e `pull_request` para `main`, aplicando trava `< 300` linhas em `scripts/game/*.gd` e executando todas as `35` suítes `tests/test_*.gd` em Linux headless (`lfs: false`).

---

## 2. Mapa de Diretórios e Arquitetura (Estado Atual — `96` Scripts)

```text
res://
├── .github/workflows/            # godot-tests.yml (trava < 300 linhas + 35 suítes headless)
├── addons/
│   ├── assets2godot/             # Assets2Godot v0.8.2 (GPLv2) — habilitado em project.godot
│   └── terrain_3d/               # Terrain3D v1.1.0-stable (GDExtension Win/Linux x86_64) — habilitado em project.godot
├── assets/                       # Assets .glb/.gltf Y-up + texturas VRAM Compressed (compress/mode=2) + audio .ogg
│   ├── ENV_CoastProps/           # Props PBR da Mirror Coast (SM_CoastBarrier, SM_CoastCrate, SM_CoastPylon, SM_CoastRockCluster)
│   ├── ENV_DesertCoast/          # Terreno/dunas, pedras de cobertura (SM_DesertDunes, SM_ShoreRocks)
│   ├── ENV_SandPyramid/          # Bioma WFC 2: Dunas da Pirâmide Solar (BACKDROP, FLOOR, 6 TILE_*.glb)
│   ├── ENV_MothershipInterior/   # Bioma WFC 3: Hangar da Nave-Mãe + Reator (BACKDROP, FLOOR, 6 TILE_*.glb)
│   ├── ENV_CryoGlacier/          # Bioma WFC 4: Geleira Criogênica + Aurora (BACKDROP, FLOOR, 6 TILE_*.glb)
│   ├── ENV_VolcanicCaldera/      # Bioma WFC 5: Caldeira Vulcânica Obsidiana (BACKDROP, FLOOR, 6 TILE_*.glb)
│   ├── ENV_ExploreBiomes/        # 27 .glb modulares do Modo Exploração (vegetação, obeliscos, cidadelas, portais, masmorras)
│   ├── ENV_ExploreBR/            # 13 .glb Blade Runner Wasteland + texturas PBR (ruined_concrete_sprawl)
│   ├── ENV_AncientCavern/        # 20 .glb + 9 texturas PBR/holográficas da Caverna do Astrolábio em (0, 0)
│   ├── textures/
│   │   ├── pbr/                  # 7 packs PBR CC0 Poly Haven (Diffuse, nor_gl, Rough)
│   │   ├── pbr_aaa/              # 13 packs PBR CC0 AmbientCG (Color, NormalGL, Roughness, AO, Metalness, Emission; VRAM Compressed)
│   │   └── terrain3d/            # Texturas empacotadas RGBA (albedo_height + normal_rough+AO) via Terrain3DUtil.pack_image
│   ├── SK_Isabela/               # SK_Isabela.glb (84 ossos, base protegida), SK_Isabela_Leeloo.glb & SK_Isabela_Nomad.glb (92 ossos, rig facial corrigido), SK_Isabela_Anims.glb, FPS_Arms.glb
│   ├── SK_Boss_Reaper/           # SK_Boss_Reaper.glb (rigado com 7 animações)
│   ├── SK_Boss_Valkyrie/         # SK_Boss_Valkyrie.glb (rigado 84 ossos compatível com SK_Isabela_Anims + 11 animações; Anubis usa fallback)
│   ├── SK_Mech_{Leela,Mike,Stan,George}/ # 4 mechs animados Quaternius (.gltf com 18–20 animações; Ondas 5/10/15/20)
│   ├── SK_Droid_Small/           # Droide Batedor (melee, TwoBoneIK3D)
│   ├── SK_Droid_Tall/            # Modelo legado preservado (cenas test_fase* intactas)
│   ├── SK_Robot_Tall/            # Sentinela Robótico otimizado (156k tris, 20 ossos TwoBoneIK3D, usado por droid_tall_enemy.tscn)
│   ├── SM_Ship/                  # Nave-mãe orbital (sombras desativadas + cutscene de raio trator entre biomas)
│   ├── SM_Crate_Health/, SM_Crate_Ammo/, SM_Helmet_A/, SM_Helmet_B/
│   ├── SM_Weapon_*/              # 7 slots: Pistol (1), Sniper (2), Shotgun (3), RocketLauncher (4), Katana (5), LaserGun (6), SMG (7)
│   ├── audio/music/ & sfx/       # punk_rock_loop.ogg + 15+ SFX .ogg (com fallback procedural em ProceduralSFX)
│   ├── ui/                       # main_menu_bg.png, dotz/ (23 SVGs vetoriais), fonts/ (Orbitron & ChakraPetch SIL OFL 1.1)
├── blend_sources/                # Fontes .blend (Git LFS; .gdignore presente), gen_*_kits.py, gen_ancient_cavern.py, build_robot_tall.py, upgrade_isabela_master_rig.py, fix_isabela_face_and_eyes.py, retarget_samurai_anims.py, convert_sniper_and_lasergun.py, build_isabela_nomad_suit.py
├── data/
│   ├── game_balance.json         # Fonte única de verdade Survival: arena, 5 biomas/WFC, player, 7 armas, pickups, droids, 4 mechs, bosses, skins, upgrades
│   └── explore_world_spec.json   # Especificação do Modo Exploração: 7 biomas macro-climáticos, splines, LODs, scatter e assentamentos
├── docs/                         # EXPLORE_EXPANSION_MASTER_PLAN.md, EXPLORE_PHASE_{1..4}_*.md, TRILHA_3_{PLAN,BOSSES_DESIGN}.md, ISABELA_MASTER_RIG_SPEC.md, ui_stitch/ + refs T-pose
├── scenes/
│   ├── main_isabela_scene.tscn   # Cena showcase Fase 6 (PROIBIDO alterar sem pedido explícito)
│   ├── test_fase1..5_*.tscn      # Cenas de validação das Fases 1-5 (PROIBIDO alterar)
│   └── game/                     # main_menu, playable_arena, explore_world, boss_sentinel, droid_{small,tall}_enemy, mech_{leela,mike,stan,george}
├── scripts/game/                 # 96 scripts modulares (TODOS estritamente < 300 linhas)
├── shaders/                      # shallow_mirror_water, arena_water, M_ArenaWater, 10 biome_*.gdshader, 4 vfx_*.gdshader, 3 explore_*.gdshader, 7 cavern_*.gdshader, 3 ui_dotz_*.gdshader, 3 isabela_*_lookdev/sss.gdshader
└── tests/                        # 35 suítes de testes headless Godot
```

### Módulos Principais (`scripts/game/*.gd`)
| Grupo | Scripts e Responsabilidades |
|---|---|
| **Core & Dados** | `balance_db.gd`, `game_manager.gd`, `upgrade_system.gd`, `input_setup.gd`, `settings_manager.gd` (inclui `graphics_quality` `0..2` + `user://unlocks.cfg`) |
| **Arena, Biomas WFC & Clima** | `arena_coordinator.gd` (`298`L), `biome_manager.gd` (`216`L, sorteio sem repetição a cada 5 ondas), `biome_arena_builder.gd` (`284`L, `MultiMesh` + colisores por `AABB` real do `.glb` + OBBs exatos), `biome_terrain3d_builder.gd` (heightmaps `FORMAT_RF` cacheados `Terrain3D v1.1.0` + triplanar + AO), `wfc_solver.gd` (`293`L, `forced_open_cells` + `ensure_connectivity_and_doors` / `validate_connectivity`), `biome_material_library.gd` (cache PBR AmbientCG/PolyHaven + GLSL), `biome_weather_vfx.gd` (`171`L, micro-partículas nítidas + `AAAVFXLibrary`), `ship_tractor_cutscene.gd` (`190`L), `day_night_cycle.gd` (sync `sun_direction` da água + `1 min = 2h`), `arena_props.gd` (`261`L, `set_props_active()` + colisores em `SM_CoastRockCluster`), `explosive_barrel.gd`, `arena_electric_perimeter.gd`, `arena_elevators.gd` (`225`L, anti-esmagamento), `wave_spawner.gd` (`286`L, spawns OBB + física 3D) |
| **Modo Exploração & Caverna do Astrolábio** | `explore_coordinator.gd`, `explore_world_manager.gd` (`292`L, streaming LOD0/1/2 + `WorkerThreadPool`), `explore_world_sampler.gd` (`297`L, 7 biomas + platô `(0,0)`), `explore_world_profile.gd` (4 perfis + bounds `±2048 m`), `explore_session_state.gd`, `explore_save_manager.gd` + `explore_save_helper.gd` (`user://explore_save.json`), `explore_chunk_builder.gd` (`HeightMapShape3D`), `explore_biome_materials.gd` (`Texture2DArray` 9 camadas), `explore_scatter_helper.gd`, `explore_topology_helper.gd`, `explore_water_helper.gd`, `explore_atmosphere.gd`, `explore_kit_library.gd`, `explore_settlement_builder.gd` (`292`L), `explore_city_builder.gd` (cidadelas multi-nível), `explore_dungeon_builder.gd` + `explore_dungeon_manager.gd` (`y = -450`), `explore_world_events.gd` (World Bosses + Drop Pods), `explore_enemy_spawner.gd`, `explore_progression.gd`, `explore_poi_registry.gd`, `explore_compass_bar.gd`, `explore_map_modal_ui.gd` (`128×128` + Fast Travel), `explore_launch_modal_ui.gd`, `explore_hud.gd` (`297`L) + `explore_hud_widgets.gd`, `explore_cavern_{builder,controller,fx_helper,materials,terrain_helper}.gd` (Caverna Tecnológica Antiga em `(0, 0)`), `water_splash_vfx.gd` |
| **Player, Skins & Escudo** | `player_controller.gd` (`297`L, `shield_hp`), `player_skin_helper.gd` (`176`L, skins + `SM_Helmet_A/B` 30% escudo + ocultação de cabelo/capuz), `character_spring_helper.gd` (`SpringBoneSimulator3D` dinâmico para `Hair_*`/`Breast_*`/`Butt_*`), `player_hand_ik_helper.gd` (`IK` analítico 2 ossos mão esquerda TPS nas 7 armas), `player_camera_rig.gd` (zoom óptico `10×` Sniper + `free_look` `MMB`/`R3`), `player_animator.gd` (`299`L), `player_combat_helper.gd`, `fps_viewmodel.gd`, `fps_optic_helper.gd` |
| **Armas & Pool `O(1)`** | `weapon_loadout.gd` (`292`L), `weapon_manager.gd` (`298`L), `weapon_pool_helper.gd` (pré-instancia as 7 armas TPS/FPS no boot), `projectile_controller.gd`, `pickup_crate.gd` |
| **Inimigos, Bosses & VFX** | `enemy_droid.gd` (`296`L), `enemy_variants_helper.gd` (driver `AnimationPlayer` dos Mechs), `boss_sentinel.gd`, `boss_visuals_helper.gd`, `orbital_drop_pod.gd`, `aaa_vfx_library.gd` (fogo/shockwave/muzzle AAA pré-aquecidos), `weapon_vfx.gd` & `droid_destruction_vfx.gd` |
| **Áudio, HUD, UI & Look-Dev** | `audio_manager.gd`, `procedural_sfx.gd`, `main_menu_controller.gd`, `dune_backdrop.gd`, `dotz_ui_{theme,widgets,backdrop}.gd` (Dot-Z MMORPG Sci-Fi UI Kit), `hud_controller.gd` (`297`L), `hud_boss_bar.gd`, `hud_radar.gd`, `hud_crosshair.gd`, `hud_weapon_bar.gd`, `upgrade_modal_ui.gd`, `pause_modal_ui.gd`, `game_over_modal_ui.gd`, `settings_modal_ui.gd` (`291`L), `skin_selector_modal_ui.gd`, `lookdev_{applier,panel_builder,preview_rig,profile_store}.gd` (Estúdio Look-Dev MetaHuman: SSS, olho e cabelo), `anim_library_loader.gd` |

---

## 3. Invariantes e Contratos Obrigatórios
1. **Regra dos `< 300` linhas (CI Gate):** Todo arquivo em `scripts/game/*.gd` DEVE ter **estritamente menos de 300 linhas**. Atenção especial a `player_animator.gd` (`299`), `arena_coordinator.gd` (`298`), `weapon_manager.gd` (`298`), `hud_controller.gd` (`297`), `explore_hud.gd` (`297`), `explore_world_sampler.gd` (`297`), `player_controller.gd` (`297`), `enemy_droid.gd` (`296`), `main_menu_controller.gd` (`295`), `wfc_solver.gd` (`293`), `explore_world_manager.gd` (`292`), `explore_settlement_builder.gd` (`292`), `weapon_loadout.gd` (`292`) e `settings_modal_ui.gd` (`291`) — **sempre criar novos helpers em vez de inflar esses arquivos**.
2. **Proteção de Cenas/Assets Base:** NÃO modificar `assets/SK_Isabela/SK_Isabela.glb`, `scenes/main_isabela_scene.tscn` ou `scenes/test_fase1..5_*.tscn` sem solicitação explícita e verificação regressiva.
3. **Otimização & VRAM:**
   - Toda textura 3D nova em `assets/` deve ser importada com `compress/mode=2` (`VRAM Compressed`) e `process/size_limit` (`1024` ou `2048`), nunca `compress/mode=0` sem compressão.
   - Manter pooling `O(1)` de armas (`WeaponPoolHelper`) e caches compartilhados em `WeaponVFX`/`DroidDestructionVFX`; evitar `new StyleBoxFlat()` ou `find_children()` dentro de `_process()`.
4. **Data-Driven First:** Estatísticas de armas, inimigos, arena, câmera, ondas, pickups e upgrades devem ir em `data/game_balance.json`.
5. **Orientação Blender → Godot:** `-Z` frente / `+Y` cima no Godot equivale a modelar frente em `+Y` e topo em `+Z` no Blender (`glTF +Y Up`), pivô `(0,0,0)` no grip e Empty `Muzzle` / `BladeBase` / `BladeTip`.
6. **Backups, Changelog & Git Windows:**
   - Antes de alterar arquivos existentes, salvar backup com timestamp em `.backups/` (ignorado pelo Git) e registrar no `CHANGELOG.md`.
   - **Nunca** commitar `.godot/`, `.backups/` ou `*.blend1`.
   - No Windows com MSYS `git-lfs`, se `pre-push` falhar em `dofork` sem alteração de `.blend`, usar `git push --no-verify`.

---

## 4. Armadilhas Conhecidas (Lições Já Resolvidas)
- **Facing da Isabela (`SK_Isabela.glb` / `SK_Isabela_Leeloo.glb`):** A personagem olha para `+Z` em rest pose; na cena `player_isabela.tscn`, o nó visual tem `rotation.y = PI` (`180°`) para alinhar com `-Z`.
- **Calibração do `WeaponSocket` (`SK_Isabela`):** Encaixe correto no `RightHandAttachment` é **`Vector3(-0.096, 0.064, 0.100)`**.
- **`WeaponPoolHelper` & Troca de Skin:** Ao trocar o modelo/skin da personagem em runtime, re-vincular `WeaponSocket` e pré-aquecer as 7 armas antes do início do combate.
- **`BalanceDB._is_loaded`:** Verifica `_weapons_by_slot.size() >= 6 and _pickups_by_id.size() >= 2` (hoje `4` pickups: `health_crate`, `ammo_crate`, `helmet_a`, `helmet_b`).
- **`WeaponLoadout.select_slot(slot)`:** Retorna `false` quando `slot == _selected_slot`.
- **Testes `SceneTree` Headless:** Garantir `quit(0)` / `quit(1)` em todos os caminhos para não travar o runner.
- **Blender `.blend` no GitHub:** Manter `*.blend` rastreados via **Git LFS** (`.gitattributes`).

---

## 5. Protocolo Obrigatório de Verificação
Antes de concluir qualquer alteração ou abrir PR:

1. **Rodar todas as 35 suítes headless** (Windows PowerShell):
```powershell
$godot = "D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
Get-ChildItem tests\test_*.gd | Sort-Object Name | ForEach-Object {
    & $godot --headless --path . --script "res://tests/$($_.Name)"
    if ($LASTEXITCODE -ne 0) { throw "Falha em $($_.Name) (EXIT=$LASTEXITCODE)" }
}
```
2. **Conferir trava `< 300` linhas em `scripts/game/*.gd`:**
```powershell
Get-ChildItem scripts\game\*.gd | ForEach-Object {
    $c = (Get-Content $_.FullName).Count
    if ($c -ge 300) { throw "$($_.Name) excedeu 300 linhas ($c)" }
}
```
3. **Se alterar visuais/armas/poses/materiais:** Capturar/inspecionar `playable_arena.tscn` em `Forward+` (sem `--headless`) antes de aprovar.

---

## 6. Contexto de Continuidade & Próxima Etapa (Trilha 3)
- **Já concluído até aqui:**
  - **Base + Combate + Gamepad + FPS/TPS + CI GitHub Actions** (`godot-tests.yml`).
  - **Trilha A:** Mood Sci-Fi Crepúsculo, coberturas (`ArenaProps`), barris explosivos (`ExplosiveBarrel`), desmontagem física `RigidBody3D` (`DroidDestructionVFX`), faíscas/muzzle/rastro duplo (`WeaponVFX`), trilha Punk-Rock + 15 SFX (`AudioManager`).
  - **PR #1 (`Sphoka`):** Menu Principal, Configurações em abas, modais centralizados, Leeloo (`SK_Isabela_Leeloo.glb`), Rifle Sniper (slot 2) com óptica transparente em ADS, perímetro elétrico, 4 elevadores, `droid_spider` (Onda 5+) e `droid_sawbox` (Onda 10+).
  - **Otimização (`0361d86`):** Troca de armas `O(1)` (`WeaponPoolHelper`), compressão VRAM `BPTC/S3TC` (`1.815 MB → 299 MB`), caches estáticos de VFX, `HUDWeaponBar` sem alocações por quadro e preset `Qualidade Gráfica` (`Baixo`/`Médio`/`Alto`).
  - **PR #2 (`Sphoka`, `c8d06e0`) — Trilha 3 Base:** `BossSentinel` rotativo (`wave % 5 == 0`, `rotation_order`: `white_reaper` → `valkyrie_skull` → `anubis_phantom`), `SK_Boss_Reaper.glb` rigado, `OrbitalDropPod`, `HUDBossBar`, `HUDRadar`, `SkinSelectorModalUI` e arquétipos.
  - **Sessão Atual (`Mechs + Capacete/Escudo + Laser + Dia/Noite + Cabelo Leeloo`):**
    - Substituídos `droid_spider`/`droid_sawbox` pelos **4 Mechs Quaternius** (`mech_leela` Onda 5, `mech_mike` Onda 10, `mech_stan` Onda 15, `mech_george` Onda 20);
    - `SM_Helmet_A`/`B` encaixados na cabeça (`Vector3(0, -0.185, 0.015)`), ocultam `SK_Isabela_Hair` ao equipar e concedem **escudo de `30%` do HP máx.** (absorve dano, quebra ao zerar e dropa na arena);
    - Correções nos boosters da **Arma Laser** (`regen_delay_left` acelera com `reload_speed` e feixe visual perfurante estende até `max_r`);
    - **Ciclo Dia/Noite (`day_night_cycle.gd`)** na proporção **`1 min real = 2h no jogo`** + relógio no topo do HUD;
    - Correção da coroa de cabelo no `SK_Isabela_Leeloo.glb` via Blender (scalp recuado + mechas reais duplicadas);
    - **Fechamento Trilha 3 (Pontos 1, 3, 4 & Escudo Reaper):** `SK_Boss_Reaper.glb` com 7 animações (`Guard_Stance`, `Sword_Slam`, `Stagger_Core`, `Enrage_Roar`), `TorusMesh` no escudo de guarda (sem retângulo azul), VFX âmbar no `Shadow Blink` do Anubis e suporte completo a skin jogável de Boss (`WeaponSocket` via `Forearm.R` + escala `1.72 m` + `tick_boss_skin_anim`).
  - **Sessão Atual (5 Biomas Procedurais WFC + Estabilidade Vulkan + Conectividade & Colisões):**
    - Sistema WFC 2D (`wfc_solver.gd`, `11×11`) com **5 biomas distintos** sorteados aleatoriamente sem repetição consecutiva desde a Onda 1 e trocados a cada `5` ondas via cutscene de raio trator da `SM_Ship` (`ship_tractor_cutscene.gd` + SFX `tractor_beam`): `desert_coast`, `sand_dunes_pyramid`, `mothership_interior`, `cryo_glacier`, `volcanic_caldera`;
    - Gerador Blender (`blend_sources/gen_biome_kits.py`) + **7 packs PBR CC0 Poly Haven** (`assets/textures/pbr/`) + **11 shaders GLSL `Forward+`** (`shallow_mirror_water.gdshader` + `10` `biome_*.gdshader` otimizados sem ALU excessivo);
    - **Estabilidade & Visibilidade Limpa:** removidos `fog_enabled`, `volumetric_fog_enabled` e nuvens de fumaça/neblina (`biome_weather_vfx.gd` mantém apenas micro-partículas nítidas); `WeaponPoolHelper.sanitize_fps_animations()` corrige rest pose degenerada de `ThumbDistal` em `FPS_Arms.glb`; zero eventos `nvlddmkm` 153 / `Basis` em soak `1920x1080` `Forward+`;
    - **Conectividade 100% & Fim do Clipping:** `TILE_Arch` conectado a sockets `"wall"`, `WFCSolver.ensure_connectivity_and_doors()` garante alcançabilidade BFS e conversão de bolsões com `3` paredes em arco/porta (`100` seeds validados), colisores dimensionados pela `AABB` real dos `.glb`, `SM_CoastRockCluster` com `StaticBody3D`, cápsula da jogadora `0,44 m` (`safe_margin = 0.04`) e `SpringArm3D` com `SphereShape3D` (`0,24 m`).
  - **Sessão Atual (Água Física, `Terrain3D v1.1.0`, Assets CC0 `Assets2Godot` + Blender 5.2 & VFX AAA `<= 5,42 ms`):**
    - **Água Física na Arena (`arena_water.gdshader`, `M_ArenaWater.tres`):** refração + Beer-Lambert (`IOR 1.333`, `SPECULAR = 0.25`), ruído gradiente analítico (`gnoise_grad`), ondas Gerstner, cáusticas Voronoi projetadas, menisco de contato e sync solar em `DayNightCycle` (`main_isabela_scene.tscn` / `M_ShallowMirrorWater.tres` preservados intactos);
    - **`Terrain3D v1.1.0-stable` + `Assets2Godot` + Blender 5.2:** instalados binários Win/Linux em `addons/terrain_3d/`, `BiomeTerrain3DBuilder` com texturas empacotadas `Terrain3DUtil.pack_image` (triplanar + AO), `9` packs PBR AmbientCG (`pbr_aaa/`), `SM_CoastRockCluster.glb` e `TILE_*.glb` atualizados com rochas/props fotogramétricos Poly Haven em Blender 5.2;
    - **Suite VFX AAA (`AAAVFXLibrary` + 4 `vfx_*.gdshader`):** explosões com fireball `GPUParticles3D` + onda de choque + marca radial suave, muzzle star-flash e fogo/emissores por bioma (`<= 5,42 ms` avg @ `1080p Forward+`, `22/22` suítes PASS).
  - **Sessão Atual (Modo Exploração Mundo Aberto Fases 1–4, Caverna do Astrolábio & `SK_Robot_Tall`):**
    - **Modo Exploração (`explore_world.tscn`, `da37d82`):** mundo aberto `4096×4096 m` (`±2048 m`) com `7` biomas macro-climáticos contínuos via `Texture2DArray` (`9` camadas, `1024×1024`), oásis/lava escavados, ciclo 24h, *streaming* assíncrono `WorkerThreadPool` + `HeightMapShape3D`, `4` perfis determinísticos por *seed*, *Save/Load* completo (`user://explore_save.json`), progressão RPG, bússola superior, mapa topográfico `128×128` `[M]` com *Fast Travel*, cidadelas multi-nível, masmorras instanciadas (`y = -450`), *World Bosses* e eventos de *Drop Pod*;
    - **Caverna Tecnológica Antiga / Caverna do Astrolábio (`(0, 0)`):** `20` `.glb` modulares em `assets/ENV_AncientCavern/`, `9` texturas PBR/holográficas, `7` shaders `cavern_*.gdshader`, anéis concêntricos giratórios no Astrolábio, `VolumetricFog` dinâmico no interior, casca dupla com normais verificadas e `backface_collision = true` (`test_ancient_cavern_center.gd`);
    - **Substituição de `droid_tall` por `SK_Robot_Tall`:** modelo convertido sem espada (`assets/SK_Robot_Tall/SK_Robot_Tall.glb`, `156.028` polígonos, `20` ossos `TwoBoneIK3D`, `17` materiais PBR `VRAM Compressed`), integrado em `droid_tall_enemy.tscn` e `game_balance.json` preservando `SK_Droid_Tall.glb` nas cenas de teste (`28/28` suítes PASS).
  - **Sessão Atual (Skin `isabela_nomad`, Esqueleto Mestre v2 `92` ossos, IK 2 Ossos, Katana Samurai + Zoom `10×`, Sniper/Laser AAA, `free_look` & Correção Rig Facial):**
    - **Skin `isabela_nomad` (`SK_Isabela_Nomad.glb`):** traje couro matelassê + cromo + capuz simulado em GPU CUDA (`st-tech/ppf-contact-solver`) + PBR CC0 2K AmbientCG;
    - **Esqueleto Mestre v2 (`92` ossos, `docs/ISABELA_MASTER_RIG_SPEC.md`) & `CharacterSpringHelper`:** adicionados `Breast_L/R` e `Butt_L/R` em `SK_Isabela_Leeloo.glb` e `SK_Isabela_Nomad.glb` com `SpringBoneSimulator3D` dinâmico;
    - **Katana Samurai, Zoom Óptico `10×` & Novos Modelos Sniper/Laser:** retargeting Mixamo em `Sword_Idle`/`Katana_Combo_1..3` (`SK_Isabela_Anims.glb`), zoom `10×` + luneta HUD na Sniper (`SM_Weapon_Sniper.glb` CS2 AWP) e Halo Infinite Arc Charger (`SM_Weapon_LaserGun.glb`);
    - **IK Analítico Mão Esquerda (`PlayerHandIKHelper`), `free_look` & Rig Facial:** IK 2 ossos em TPS nas 7 armas, câmera orbital livre (`MMB`/`R3`) e correção completa de pesos `Head`/`Neck`, olhos/cílios e texturas limpas em `SK_Isabela`, `SK_Isabela_Leeloo` e `SK_Isabela_Nomad` (`33/33` suítes PASS).
  - **Sessão Atual (Estúdio Look-Dev MetaHuman & Dot-Z Sci-Fi UI Kit):**
    - **Estúdio Look-Dev MetaHuman (`lookdev_*.gd`, `isabela_{skin_sss,eye_lookdev,hair_lookdev}.gdshader`):** ajustes em tempo real de SSS de pele, olho e cabelo com presets persistentes integrados ao seletor de skins (`test_metahuman_lookdev.gd`);
    - **Dot-Z Sci-Fi UI Kit (`dotz_ui_{theme,widgets,backdrop}.gd`, `ui_dotz_{backdrop,panel,bar}.gdshader`):** redesign completo de todas as `19` telas/HUDs com fontes `Orbitron`/`ChakraPetch` (SIL OFL 1.1), `23` SVGs em `assets/ui/dotz/`, `docs/ui_stitch/` (`DESIGN_SYSTEM.md` + `5` telas) e atribuições em `THIRD_PARTY_NOTICES.md` (`35/35` suítes PASS).
- **Próximas etapas planejadas:**
  - Adicionar modelo `.glb` final para `SK_Boss_Anubis` em `assets/` (seguindo `docs/TRILHA_3_PLAN.md` e `docs/references/`).
