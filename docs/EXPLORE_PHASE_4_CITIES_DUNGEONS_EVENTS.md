# Fase 4 — Cidades Multi-Tier, Masmorras Instanciadas, World Bosses & Eventos

## 1. Objetivo
Transformar o mundo em um ambiente vivo e memorável estilo *Skyrim*, com Cidades/Cidadelas monumentais de múltiplos níveis, Cavernas e Bunkers subterrâneos exploráveis por portal, Bosses regionais por bioma e eventos dinâmicos no mundo aberto.

---

## 2. Cidades Majestosas Multi-Tier (`scripts/game/explore_city_builder.gd`, `< 240` L)
- Seleciona `1` assentamento por macro-região como **Cidadela Principal** (`plateau_radius_m = 72–88 m`, `blend_radius_m = 48 m`, malha WFC `8×8` ou `10×10`):
  - **Anel Externo / Muralha:** portão `EXP_City_Gate` alinhado ao vetor da estrada MST de chegada + barreiras e postes.
  - **Pátio Inferior:** tendas de mercado (`EXP_City_Market_Stall`), `BR_Casino_Rotunda`, praças e *crates* de suprimento.
  - **Terraço Superior:** conectado por rampas largas contínuas (inclinação `<= 26°`, compatível com cápsula `0,44 m`), pontes (`EXP_City_Bridge`), `EXP_City_Terrace_Tower`, `EXP_City_Citadel`, `EXP_FastTravel_Beacon` e iluminação com `OmniLight3D` pontuais.

---

## 3. Cavernas & Bunkers Instanciados (`explore_dungeon_manager.gd` `< 240` L + `explore_dungeon_builder.gd` `< 230` L)

### Portais na Superfície
- Encostados em encostas e afloramentos rochosos: `EXP_Portal_Cave_Mouth.glb` (cavernas naturais de gelo/lava/arenito) e `EXP_Portal_Bunker_Hatch.glb` (bunkers pré-colapso perto de ruínas/Nave-Mãe), com prompt `[E] Entrar em <Nome>`.

### Instância Subterrânea Isolada (`y = -450.0 m`)
- Construída sob demanda dentro de `DungeonInstanceRoot` com módulos `EXP_Dungeon_Corridor`, `EXP_Dungeon_Chamber`, `EXP_Dungeon_Altar` e `EXP_Loot_Chest` (teto livre `>= 4.5 m` para evitar colisão abrupta do `SpringArm3D` de `0.24 m`):
  - **Layout:** Entrada → `2–3` câmaras de combate (Droids + Mechs temáticos do bioma) → Câmara do Chefe + Baú de Recompensa (na 1ª conclusão garante draft de upgrade Épico/Lendário).
  - **Isolamento Completo (`set_dungeon_mode(active: bool)`):**
    1. Pausa streaming de chunks de `ExploreWorldManager` e oculta `TerrainChunks`/`Settlements`/`SkylineLandmarks`;
    2. Pausa `ExploreEnemySpawner` da superfície;
    3. Oculta `ToxicAshBasinWater` e planos de oásis da superfície;
    4. Alterna `ExploreAtmosphere` para iluminação subterrânea (sem `DirectionalLight3D` solar nem neblina diurna alaranjada; usa `OmniLight3D`s e neblina de caverna escura);
    5. Ao sair pelo portal, restaura posição/ângulo exatos na superfície, reativa superfície e salva.
    6. Se o jogador salvar dentro de uma masmorra, `ExploreSaveManager` registra `surface_return_pos` seguro para restauração limpa no reload.

---

## 4. World Bosses Regionais & Eventos Dinâmicos (`scripts/game/explore_world_events.gd`, `< 230` L)

### Correções Obrigatórias em Scripts Compartilhados (Preservando o Survival!)
1. **`scripts/game/orbital_drop_pod.gd` (`L43,54,78,81`):** usar `var ground_y := target_pos.y` (no Survival `target_pos.y == 0.0`, preservando 100% do comportamento atual!) para que cápsulas no Modo Exploração caiam exatamente sobre montanhas e vales em qualquer altitude.
2. **`scripts/game/boss_visuals_helper.gd` (`L232`):** `spawn_shockwave()` deve posicionar o anel em `Vector3(pos.x, pos.y + 0.15, pos.z)` em vez de `0.15` fixo.
3. **`scripts/game/boss_sentinel.gd` (`L155`):** aceitar `ground_sampler: Callable` opcional para ajustar a altura Y do `Shadow Blink` em terreno acidentado.

### World Bosses & Eventos
- **World Bosses:** 1 boss temático por região (`white_reaper` no gelo/cidadela, `valkyrie_skull` na caldeira/pirâmide, `anubis_phantom` com fallback no deserto/Nave-Mãe). Ao se aproximar a `< 65 m`, vincula automaticamente o `HUDBossBar` e exibe marcador especial na bússola. Derrotar concede XP alto, draft Lendário e marca `defeated_bosses[id] = true`.
- **Eventos Dinâmicos (`90–150 s`):**
  - Queda de `OrbitalDropPod` a `45–75 m` do jogador com feixe sinalizador e bônus de XP/caixa se destruída antes de abrir;
  - Patrulhas móveis de Mechs seguindo segmentos reais das estradas MST.

---

## 5. Entregáveis & Verificação da Fase 4
- **Assets Blender:** `11` `.glb`s (`EXP_City_*`, `EXP_Portal_*`, `EXP_Dungeon_*`, `EXP_Loot_Chest`).
- **Teste automatizado (`tests/test_explore_cities_dungeons_events.gd`):**
  - Valida construção de Cidadela Multi-Tier e rampas transitáveis;
  - Valida entrada → combate → baú → saída da masmorra (incluindo `set_dungeon_mode` ocultando água/sol e restaurando superfície);
  - Valida `OrbitalDropPod` pousando exatamente em `target_pos.y = +24.0 m` e `BossSentinel` vinculando ao `HUDBossBar` em terreno elevado;
  - Regressão total das `23+` suítes incluindo `test_trilha_3_boss_skins_radar.gd` e `test_playable_arena_e2e.gd`.
- **Verificação visual `Forward+` (`1920×1080`):** 3 capturas — Cidadela Multi-Tier, Interior de Masmorra e World Boss + `OrbitalDropPod` em montanha.
