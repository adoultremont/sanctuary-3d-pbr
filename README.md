# Sanctuary 3D PBR — Prototype Godot 4 Forward+

Prototype d'un sanctuaire de montagne japonais explorable en **3D semi-réaliste PBR** (inspiration *Ghost of Tsushima* / *Sekiro*), construit avec **Godot 4.8 Forward+**.

## Lancer sur Mac
1. Ouvrir **Godot 4.x** (recommandé : Godot 4.4+ / 4.8, moteur **Forward+** avec Vulkan/Metal).
2. Importer le projet via `project.godot` dans `sanctuary-3d-pbr/`.
3. Lancer la scène principale (`res://scenes/main.tscn`, touche **F5**).

### Contrôles
- **WASD / Flèches** : marcher
- **Shift** : courir
- **Espace** : sauter
- **Souris** (clic gauche pour capturer, **Échap** pour libérer) ou **Q / E** : tourner la caméra 3e personne
- **H** : afficher / masquer le HUD

## Contenu & Assets CC0 / PBR
- **Rendu** : Godot 4 **Forward+** — ciel HDRI (`kiara_1_dawn_2k.hdr`), lumière golden-hour avec ombres douces 2048px, tonemapping **AgX**, **SSAO**, **Volumetric Fog**, brouillard de profondeur, glow subtil, nuages de vallée dérivants et feuilles d'érable/pétales en `GPUParticles3D`.
- **Textures 2K PBR (Poly Haven CC0)** :
  - `leafy_grass` (albedo, normal, roughness, AO)
  - `brown_mud_leaves_01` (sentier forestier)
  - `cobblestone_floor_08` (dalles, marches et lanternes en pierre)
  - `rock_face_03` (falaises en projection triplanaire sans étirement)
- **Modèles 3D PBR** :
  - Poly Haven CC0 GLTF : `rock_moss_set_02`, `boulder_01`, `fern_02`, `fir_tree_01`, `tree_small_02` (avec variante feuillage érable rouge/ambre du Japon)
  - Architecture & floraison : `torii_sanctuary.glb`, `pagoda_sanctuary.glb`, `sakura_tree.glb` + lanternes *tōrō* en pierre texturées PBR avec lumières vacillantes.
- **Shaders sur mesure** :
  - `shaders/terrain_pbr.gdshader` : terrain sculpté 4 couches PBR + triplanaire sur les pentes raides
  - `shaders/grass_wind.gdshader` : 34 000 touffes d'herbe (`MultiMeshInstance3D`) animées par vagues de vent avec rétro-éclairage
  - `shaders/water_pond.gdshader` : étang réfléchissant (normales animées, profondeur, Fresnel, écume)
  - `shaders/waterfall.gdshader` : cascade multi-rubans animée + brume montante
  - `shaders/cloud_layer.gdshader` : nuages d'altitude dérivants

## Re-capturer les 4 vues (1280×720)
```bash
godot --rendering-method forward_plus --windowed --resolution 1280x720 -- --capture
```
Les 4 captures sont générées dans `captures/`.
