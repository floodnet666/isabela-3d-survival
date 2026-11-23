# Fase 3 — Progressão RPG, Registro de POIs, Bússola, Mapa & *Fast Travel*

## 1. Objetivo
Dar propósito e recompensa contínua à exploração: a jogadora ganha XP combatendo e descobrindo novos locais, sobe de nível escolhendo upgrades, navega por uma bússola superior estilo *Skyrim* + mapa topográfico `[M]`, e desbloqueia *Fast Travel* para os setores já visitados.

---

## 2. Progressão RPG & Correções do HUD (`scripts/game/explore_progression.gd`, `< 200` L)
- **Correções prévias no código existente:**
  - `explore_enemy_spawner.gd:226`: corrigir `_db.get_pickup_cfg(pid)` → `_db.get_pickup(pid)`.
  - `explore_hud.gd:72` & `game_over_modal_ui.gd:125`: passar `"elapsed_s"` (em vez de `"elapsed_time_s"`) para o cronômetro real funcionar no Game Over.
  - `explore_hud.gd:86`: passar o ID da arma equipada no `WeaponLoadout` para `_crosshair.update_crosshair()`.
- **Ciclo de XP e Upgrades:**
  - Conecta `ExploreEnemySpawner.enemy_killed` e `ExplorePOIRegistry.poi_discovered` a `ExploreProgression.add_xp()`.
  - Ao atingir `xp_to_next`, emite `upgrade_modal_opened`, abre `UpgradeModalUI` (já existente), pausa a árvore e aplica `player.apply_upgrade_result(res)` + `heal_on_kill`.
- **HUD Modularizado (`scripts/game/explore_hud_widgets.gd`, `< 210` L):**
  - Reutiliza `HUDWeaponBar` (os 7 slots com munição/calor da laser) e barra de XP discreta no `ExploreHUD`.
  - Garante que `ExploreHUD._unhandled_input()` ignore `"pause"` enquanto `UpgradeModalUI` ou `ExploreMapModalUI` estiverem abertos.

---

## 3. Registro de POIs & Descoberta (`scripts/game/explore_poi_registry.gd`, `< 230` L)
- Indexa deterministicamente ao carregar a seed todos os POIs dentro de `[-world_bounds_half_m, +world_bounds_half_m]`:
  - **Cidades/Cidadelas**, **Assentamentos Secundários**, **Oásis**, **Pirâmides**, **Entradas de Caverna/Bunker** e **`EXP_FastTravel_Beacon`s**.
- A cada `0.35 s`, verifica a distância da jogadora aos POIs próximos:
  - Ao entrar no `discovery_radius_m`, marca como descoberto (`discovered_pois[id] = true`), concede XP bônus (`75–150 XP`), dispara banner `"LOCAL DESCOBERTO: <NOME>"` + SFX `level_up`/`pickup` e aciona auto-save.

---

## 4. Bússola Superior & Mapa Mundial com Viagem Rápida

### Bússola Estilo *Skyrim* (`scripts/game/explore_compass_bar.gd`, `< 170` L)
- Desenhada via `_draw()` no topo central (`width = 460 px`, posicionada sem sobrepor `HUDRadar` à direita nem `HUDBossBar` abaixo).
- Mostra direções cardeais (`N, NE, E, SE, S, SW, W, NW`) relativas ao `yaw` da câmera e projeta marcadores de POIs dentro de `900 m`:
  - Contorno vazado = **não descoberto**;
  - Ícone preenchido por tipo (Cidade, Oásis, Caverna, Boss, Beacon) = **descoberto**.

### Mapa Mundial & *Fast Travel* (`scripts/game/explore_map_modal_ui.gd`, `< 240` L)
- Aberto via tecla **`[M]`**:
  - **Geração Assíncrona:** calcula textura topográfica `128 × 128` em `WorkerThreadPool` logo após carregar o mundo usando apenas `raw_height_and_river()` + `classify_biome()` (cacheada em `ImageTexture`, sem travar a thread principal), e desenha estradas MST, posição/direção da jogadora e ícones de POIs vetorialmente em `_draw()`.
  - **Regra de *Fast Travel*:** substitui o teleporte irrestrito `[T]`. Clicar em qualquer POI **já descoberto** habilita `"VIAGEM RÁPIDA"` (bloqueada se houver inimigos ativos a `< 18 m` — *"Não é possível viajar rapidamente com inimigos por perto"*). Ao confirmar, avança a hora do dia proporcionalmente à distância, chama `teleport_to_coords()` e salva.

---

## 5. Entregáveis & Verificação da Fase 3
- **Asset:** `EXP_FastTravel_Beacon.glb` em `assets/ENV_ExploreBiomes/`.
- **Teste automatizado (`tests/test_explore_progression_and_map.gd`):**
  - Valida correção de `get_pickup()`, ganho de XP por abate e por descoberta de POI, abertura e seleção de carta no `UpgradeModalUI`;
  - Valida projeção da bússola para `yaw` e marcações descoberto vs. não descoberto;
  - Valida geração assíncrona do mapa `128×128`, bloqueio de *Fast Travel* para POI não descoberto ou com inimigo próximo, e sucesso para POI descoberto em área segura.
