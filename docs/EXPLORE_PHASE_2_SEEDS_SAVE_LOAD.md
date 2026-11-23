# Fase 2 — Limites do Mundo, Seeds, Perfis de Mundo & Save/Load

## 1. Objetivo
Permitir que o jogador pare e retome a exploração exatamente de onde parou, gere mundos por *seed* aleatória ou personalizada, e altere a composição do mapa via **Perfis de Mundo** (*mais cidades*, *mais floresta/ermo*, *extremos elementais* ou *equilibrado*), dentro de um mundo vasto e delimitado.

---

## 2. Mundo Delimitado & Perfis de Mundo (`scripts/game/explore_world_profile.gd`, `< 180` L)
- **Limites do Mundo (`world_bounds_half_m`, padrão `2048.0` → `4096 × 4096 m`):**
  - Sem *wrap-around* toroidal (evita custo de ruído 4D e costuras de MST).
  - Nos últimos `40 m` antes de `±world_bounds_half_m`, aplica barreira suave de vento/tempestade radioativa com aviso no HUD e empurrão de retorno para a jogadora; `ExploreEnemySpawner` não gera inimigos fora dos limites.
- **4 Perfis de Mundo (aplicados deterministicamente sobre `explore_world_spec.json` mantendo a seed):**
  1. `balanced`: distribuição padrão dos 7 biomas e cidades.
  2. `urban_sprawl`: aumenta `spawn_probability` (`0.78 → 0.94`), `plateau_radius_m` (`+30%`), peso de `ruined_concrete_sprawl` e `mothership_wreck`.
  3. `wilderness_frontier`: reduz cidades (`spawn_probability → 0.36`), amplia escalas florestais/desérticas e eleva frequência de oásis e montanhas.
  4. `elemental_extremes`: acentua amplitude térmica e de relevo para expandir `cryo_glacier` e `volcanic_caldera`.

---

## 3. Fluxo de Sessão & Save/Load Exato

### Correção de Ordem de Inicialização
Como `ExploreWorldManager` é filho de `ExploreWorld` em `explore_world.tscn`, seu `_ready()` roda **antes** de `ExploreCoordinator._ready()`. Por isso:
1. **`scripts/game/explore_session_state.gd` (`< 90` L):** guarda estado estático da partida selecionada (`seed`, `world_profile_id`, `pending_save: Dictionary`, `is_loading_save: bool`) antes de `change_scene_to_file("res://scenes/game/explore_world.tscn")`.
2. **`ExploreWorldManager._ready()`:** lê `ExploreSessionState`, aplica `seed` e `world_profile_id` ao `sampler` e posiciona imediatamente o `Player` na coordenada salva **antes** de construir os chunks síncronos iniciais (zero construção descartada em `(0,0)`).

### `scripts/game/explore_save_manager.gd` (`< 230` L)
- Persiste `user://explore_save.json` (com `set_save_path_for_test(path)` para testes isolados) contendo:
  - `schema_version`: `1`
  - `seed`, `world_profile_id`, `saved_at_unix`
  - `world`: `time_of_day_hours`, `elapsed_s`
  - `player`: `pos` (`[x,y,z]`), `yaw`, `pitch`, `hp`, `max_hp`, `shield_hp`, `max_shield_hp`, `is_fps_mode`, `selected_slot`, `weapon_states` (munição de carregador/reserva e carga de bateria laser dos 7 slots, lida/restaurada sem inflar `weapon_loadout.gd` que está em `292`L)
  - `progression`: `level`, `xp`, `xp_to_next`, `kills`, `score`, `upgrades_stacks`
  - `discovery`: `discovered_pois`, `cleared_dungeons`, `defeated_bosses`, `opened_chests`
- **Gatilhos de Save:**
  - Auto-save a cada `45 s`;
  - Ao descobrir POI, concluir masmorra ou derrotar World Boss;
  - Botão **"SALVAR EXPLORAÇÃO"** no modal de pausa e auto-save ao voltar ao Menu Principal.

---

## 4. Modal de Lançamento no Menu Principal (`scripts/game/explore_launch_modal_ui.gd`, `< 240` L)
- Ao clicar em `"MODO EXPLORAÇÃO"` em [main_menu_controller.gd](file:///d:/Godot/isabela_scene_test/scripts/game/main_menu_controller.gd), abre `ExploreLaunchModalUI` em vez de entrar direto:
  - **Card "Continuar Exploração"** (visível quando existe save válido, exibindo Seed, Perfil, Nível, POIs descobertos e tempo jogado);
  - **Card "Novo Mundo"**: caixa de texto para `Seed`, botão **"Seed Aleatória"** e seletor dos 4 Perfis de Mundo;
  - Preserva integralmente `MainMenuController.get_menu_buttons().size() == 4` e `get_explore_button() != null`.

---

## 5. Entregáveis & Verificação da Fase 2
- **Teste automatizado (`tests/test_explore_save_and_seeds.gd`):**
  - Valida contenção de limites em `±world_bounds_half_m`;
  - Valida que a mesma seed com perfis diferentes (`urban_sprawl` vs `wilderness_frontier`) altera estatísticas de biomas/assentamentos mantendo determinismo;
  - Executa ciclo completo `Save → Reset → Load`, verificando restauração exata de posição, `yaw/pitch`, HP, escudo, munição dos 7 slots, hora do dia e inicialização direta de `ExploreWorldManager` no local salvo;
  - Valida que `MainMenuController.get_menu_buttons().size() == 4` permanece intacto.
