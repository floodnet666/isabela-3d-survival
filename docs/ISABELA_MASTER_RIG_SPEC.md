# Spec — Esqueleto Mestre da Isabela (`Armature_Isabela` v2)

Este documento define o contrato estrutural do **Esqueleto Mestre** usado por todas as variantes jogáveis da Isabela (e futuras malhas substitutas) no Godot `4.7.2-stable`.

---

## 1. Contrato de Ossos (`92` ossos = `84` base + `8` física corporal)

### Ossos Base Obrigatórios (`84` ossos — legado preservado)
- **Cadeia Central:** `Root`, `Hips`, `Spine`, `Chest`, `UpperChest`, `Neck`, `Head`, `Jaw`, `LeftEye`, `RightEye`
- **Membros Inferiores:** `LeftUpperLeg`, `LeftLowerLeg`, `LeftFoot`, `LeftToes`, `RightUpperLeg`, `RightLowerLeg`, `RightFoot`, `RightToes`
- **Membros Superiores & Dedos:** `LeftShoulder`, `LeftUpperArm`, `LeftLowerArm`, `LeftHand` (+ 15 falanges `Left*`), `RightShoulder`, `RightUpperArm`, `RightLowerArm`, `RightHand` (+ 15 falanges `Right*`)
- **Física de Cabelo (7 cadeias × 4 ossos = 28 ossos, filhos de `Head`):**
  - `Hair_Front_L_01..04`, `Hair_Front_R_01..04`
  - `Hair_Side_L_01..04`, `Hair_Side_R_01..04`
  - `Hair_Back_L_01..04`, `Hair_Back_C_01..04`, `Hair_Back_R_01..04`

### Ossos Opcionais de Física Secundária Corporal (`8` ossos)
Adicionados sem alterar rest pose nem quebrar nenhuma track de `SK_Isabela_Anims.glb`:

| Cadeia | Osso Raiz | Osso Folha (`end_bone`) | Pai | Coordenadas Base Blender (Z-up, Frente `-Y`, `+X` = Left) |
| --- | --- | --- | --- | --- |
| Seio Esquerdo | `Breast_L` | `Breast_L_End` | `UpperChest` | head `(0.092, -0.052, 1.268)` → tail `(0.102, -0.158, 1.254)` → end `(0.105, -0.203, 1.248)` |
| Seio Direito | `Breast_R` | `Breast_R_End` | `UpperChest` | head `(-0.092, -0.052, 1.268)` → tail `(-0.102, -0.158, 1.254)` → end `(-0.105, -0.203, 1.248)` |
| Glúteo Esquerdo | `Butt_L` | `Butt_L_End` | `Hips` | head `(0.070, 0.005, 0.935)` → tail `(0.075, 0.092, 0.925)` → end `(0.077, 0.135, 0.920)` |
| Glúteo Direito | `Butt_R` | `Butt_R_End` | `Hips` | head `(-0.070, 0.005, 0.935)` → tail `(-0.075, 0.092, 0.925)` → end `(-0.077, 0.135, 0.920)` |

---

## 2. Regras de Weight Painting & Animação
1. **Pesos suaves (sem efeito gelatina):**
   - `Breast_L`/`Breast_R`: pico máximo `0.50` no centro do busto, decaimento gaussiano suave (`0.0` fora do raio de influência), transferido proporcionalmente de `UpperChest`/`Chest`/`Spine` mantendo soma `1.0`.
   - `Butt_L`/`Butt_R`: pico máximo `0.42` no centro do glúteo, decaimento gaussiano suave, transferido proporcionalmente de `Hips`/`LeftUpperLeg`/`RightUpperLeg` mantendo soma `1.0`.
   - Os ossos `*_End` são **não-deformantes (`use_deform = False`)** — servem apenas como *tip* de cadeia para o `SpringBoneSimulator3D`.
   - Roupas flexíveis (`SK_Isabela_Top`, `SK_Isabela_Lingerie`, `SK_Isabela_Leeloo_Legs`, `SK_Isabela_Nomad_Suit`) recebem a **mesma função espacial de pesos** que `SK_Isabela_Body` para evitar clipping. Placas rígidas (`SK_Isabela_Nomad_ChestArmor`, `Hardware`) não recebem peso de `Breast_*`.
2. **Isolamento de Animação (`AnimLibraryLoader`):**
   - Tracks com prefixos `Hair_`, `Breast_`, `Butt_` e ossos `LeftEye`/`RightEye` são removidos ao carregar `SK_Isabela_Anims.glb`, deixando `SpringBoneSimulator3D` livre de conflito.
3. **Presets de Física (`CharacterSpringHelper` — escala Godot `SpringBoneSimulator3D` `0..4`):**
   - `"off"`: apenas cadeias de cabelo ativas (física corporal desativada).
   - `"subtle"`: `Breast` (`stiffness=3.40, drag=0.80, gravity=0.02`), `Butt` (`stiffness=3.80, drag=0.84, gravity=0.01`).
   - `"natural"` *(padrão)*: `Breast` (`stiffness=2.40, drag=0.72, gravity=0.035`), `Butt` (`stiffness=2.90, drag=0.78, gravity=0.02`).

---

## 3. Contrato Futuro (Customização In-Game — Fases 1–4)
- **Blendshapes de Expressão:** `52` ARKit (`eyeBlink*`, `browDown*`, etc.) exclusivos de `PlayerAnimator`.
- **Blendshapes de Morfologia (Fase 1):** prefixo obrigatório `morph_*` (`morph_shoulder_width`, `morph_bust_size`, `morph_waist_slim`, `morph_hip_width`, `morph_glute_size`, `morph_athletic`).
- **Slots de Material Padrão:** `M_Isabela_Body`, `M_Isabela_Eyes`, `M_Isabela_Hair`, `M_Isabela_Hair_Scalp`, `M_Isabela_Eyelashes`.
- **Proteção de Legado:** `assets/SK_Isabela/SK_Isabela.glb`, `scenes/main_isabela_scene.tscn` e `scenes/test_fase1..5_*.tscn` permanecem inalterados.
