# Sanctuary 3D PBR — Prototype Godot 4.8 Forward+

Sanctuaire de montagne japonais explorable en **3D semi-réaliste PBR** (Godot **4.8 Forward+**, Vulkan/Metal, ciel HDRI golden-hour, tonemapping AgX, SSAO, brouillard volumétrique) avec **14 héros anime/manga 3D jouables en live**, un **sélecteur de personnages intégré** et un **mode test de gestes de combat**.

---

## Galerie des 14 personnages dans le jeu

Tous les modèles sont en **4K PBR** avec squelette auto-riggé et **7 animations fusionnées** (`Idle`, `Walk`, `Run`, `Jump`, `Attack`, `Kick`, `Victory`).

| Personnage | Personnage |
| :---: | :---: |
| **01 — Ronin** (1.78 m)<br>![Ronin](captures/hero/02_hero_torii_idle.png) | **02 — Naruto** (1.72 m)<br>![Naruto](captures/naruto/02_naruto_torii_idle.png) |
| **03 — Luffy** (1.74 m)<br>![Luffy](captures/luffy/02_luffy_torii_idle.png) | **04 — Sasuke** (1.68 m)<br>![Sasuke](captures/sasuke/02_sasuke_torii_idle.png) |
| **05 — Meliodas** (1.52 m)<br>![Meliodas](captures/meliodas/02_meliodas_torii_idle.png) | **06 — Shanks** (1.95 m)<br>![Shanks](captures/shanks/02_shanks_torii_idle.png) |
| **07 — Natsu** (1.71 m)<br>![Natsu](captures/natsu/01_natsu_torii_idle.png) | **08 — Kaito** (1.88 m)<br>![Kaito](captures/kaito/01_kaito_torii_idle.png) |
| **09 — Erza** (1.72 m)<br>![Erza](captures/erza/01_erza_torii_idle.png) | **10 — Diane** (1.92 m)<br>![Diane](captures/diane/01_diane_torii_idle.png) |
| **11 — Shinra** (1.73 m)<br>![Shinra](captures/shinra/01_shinra_torii_idle.png) | **12 — Acnologia** (1.98 m)<br>![Acnologia](captures/acnologia/01_acnologia_torii_idle.png) |
| **13 — Itachi** (1.78 m)<br>![Itachi](captures/itachi/01_itachi_torii_idle.png) | **14 — Escanor** (2.05 m)<br>![Escanor](captures/escanor/01_escanor_torii_idle.png) |

---

## Sélecteur de personnages & Gestes de combat

### Sélecteur visuel intégré (`C`)
Un panneau latéral translucide affiche les **14 héros** (index, nom, taille mesurée) avec changement instantané au clic sans saut de caméra, accompagné d'une barre d'actions de combat en bas d'écran.

![Sélecteur de personnages et barre de combat](captures/showcase/01_selector_ui.png)

### Test des gestes de combat en live
Chaque geste combine animation avec fondu fluide (`0.10s`), impulsion vers l'avant, effets visuels d'impact lumineux, secousse caméra subtile, **ralenti 0.35x** (`T`) et **caméra combat 3/4 face** (`M`) pour inspecter le réalisme des articulations et des frappes.

| Frappe / Poing (`F` / Clic G) — Luffy | Coup de pied (`K` / Clic D) — Erza |
| :---: | :---: |
| ![Luffy Poing](captures/showcase/02_combat_punch_luffy.png) | ![Erza Coup de pied](captures/showcase/03_combat_kick_erza.png) |

| Combo 3 coups (`E`) — Escanor | Vue complète Torii — Shanks |
| :---: | :---: |
| ![Escanor Combo](captures/showcase/04_combat_combo_escanor.png) | ![Shanks Torii](captures/showcase/05_shanks_torii_idle.png) |

---

## Contrôles

| Touche / Bouton | Action |
| :--- | :--- |
| **WASD / Flèches** | Marcher |
| **Shift** | Courir |
| **Espace** | Sauter |
| **Souris** (clic gauche pour capturer, **Échap** pour libérer) / **Q & X** | Tourner la caméra 3e personne |
| **C** ou bouton **Personnages [C]** | Ouvrir / fermer le sélecteur visuel des 14 héros |
| **Tab / Shift+Tab** ou **[ / ]** ou **1–0** | Changer de personnage rapidement |
| **F** / **Clic gauche** | **Poing / Frappe** (`Attack` + impulsion + flash & étincelles) |
| **K** / **Clic droit** | **Coup de pied** (`Kick` + lunge + onde de choc) |
| **E** | **Combo 3 coups** (`Attack` → `Kick` → `Attack` lourd avec hit-stop) |
| **R** | **Esquive / Dash** (impulsion directionnelle + poussière au sol) |
| **G** | **Garde** (posture défensive + aura bouclier translucide) |
| **V** | **Victoire** (`Victory`) |
| **T** | **Ralenti 0.35x** (inspecter les mouvements au ralenti) |
| **M** | **Caméra Combat / Orbite 360°** (basculer en vue 3/4 face rapprochée) |
| **H** | Afficher / masquer le HUD |

---

## Lancer le projet

```bash
godot --path .
```

Ou ouvrir `project.godot` dans **Godot 4.4+ / 4.8** (moteur **Forward+** Vulkan/Metal) et lancer la scène principale (`res://scenes/main.tscn`, touche **F5**).
