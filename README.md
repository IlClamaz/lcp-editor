<div align="center">

<img src="Docs/disco.png" alt="Living Culture Platform Logo" width="160" />

# Living Culture Platform — Godot Editor

An open-source 3D environment authoring, curation, and exploration suite built in **Godot Engine 4.7+** for the **Living Culture Platform (LCP)**.

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Engine: Godot 4.7.2](https://img.shields.io/badge/Godot-4.7.2-478cbf?logo=godotengine&logoColor=white)](https://godotengine.org)
[![Platform: Desktop, VR & Web](https://img.shields.io/badge/Platform-Desktop%20%7C%20OpenXR%20VR%20%7C%20Web-green.svg)]()

</div>

---

## Overview

The **Living Culture Platform Godot Editor** (LCP Editor) bridges semantic cultural heritage databases with real-time 3D environments. It allows domain curators, cultural operators, and archaeologists to author, arrange, and update virtual museum visits that remain continuously synchronized with an **Omeka S** digital repository.

The project is built around the unified **`living_platform_plugin`** add-on, which combines the runtime engine with an embedded **Curator Dock** and editor tooling:

* **[Living Platform Plugin](godot-main-project/addons/living_platform_plugin/README.md)**: The core runtime engine and editor suite. It handles Omeka S REST API synchronization, fingerprint-cached media downloads, automatic collider and curved-screen generation, spatial audio, dynamic event logic, 3D captions, and multi-mode player locomotion (Desktop First-Person, OpenXR VR, and Web/Mobile Orbit).
* **Curator Dock** (`addons/living_platform_plugin/scripts/curator_dock/`): The editorial console embedded into the Godot editor's right dock. It provides a no-code workflow for connecting to Omeka S, filtering environments by Item-Set, downloading/creating scenes, editing object layouts and typed Appearance/Behavior properties (*Mise-en-scène*), previewing 3D captions and animations, inspecting Omeka S events, and uploading sanitized `.tscn` scenes to Nextcloud/WebDAV.
* **Editor Tools & Profiles** (`addons/living_platform_plugin/scripts/editor/`): Accessible from **Project → Tools → Living Culture Platform**, providing Nextcloud password configuration (stored locally in `EditorSettings`), **Curator / Developer / Default** feature profiles, and an automatic **GitHub Release Plugin Updater**.

```
┌────────────────────────────────────────────────────────┐
│                      Omeka S DB                        │
│         (Metadata, Participatory Items, Events)        │
└───────────────▲────────────────────────▲───────────────┘
                │                        │
       REST API │               WebDAV   │ Remote .tscn
                ▼                        ▼
┌───────────────────────────┐    ┌───────────────────────┐
│     Curator Dock          │    │      Nextcloud        │
│   (Editorial Console)     │    │   (Curated Storage)   │
└───────────────┬───────────┘    └───────────┬───────────┘
                │                            │
                ▼                            ▼
┌────────────────────────────────────────────────────────┐
│              Living Platform Plugin                    │
│   (Scene Graph, Media Engine, Captions, VR / Desktop)  │
└────────────────────────────────────────────────────────┘
```

<div align="center">
  <img src="Docs/images/editor_overview.png" alt="LCP Editor in Godot 4.7.2 with 3D Viewport and Curator Dock" width="900" />
  <br />
  <sub><em>LCP Editor workspace in Godot 4.7.2: 3D Viewport with Target floor borders and Visit Points (center) and the Curator Dock (right).</em></sub>
</div>

---

## Documentation Subsystems

Detailed technical and user documentation is organized across dedicated guides:

| Component | Target Audience | Documentation Link |
|-----------|-----------------|--------------------|
| **Living Platform Engine & Curator Dock** | Developers & Technical Artists | **[`living_platform_plugin/README.md`](godot-main-project/addons/living_platform_plugin/README.md)**<br>Full class reference (`LivingItem`, `LivingEnvironment`, `LivingArea`, `LivingObject`, `LivingTargetObject`), typed media visualizers, Curator Dock architecture, player locomotion (`PlayerFPS`, `PlayerXR`, `PlayerOrbit`), 3D captions, and autoload managers. |
| **Curator User Guide (IT)** | Archaeologists & Curators | **[`Docs/LCP Editor - Guida Curatori.md`](Docs/LCP%20Editor%20-%20Guida%20Curatori.md)**<br>Complete Italian-language editorial walkthrough for scene creation, placement, Mise-en-scène, events, previewing, and export. |

---

## Project Structure

```
lcp-editor/
├── README.md                           # Main high-level documentation (this file)
├── LICENSE                             # GNU General Public License v3.0
├── Docs/                               # Curator guide, diagrams, logos, and screenshots
└── godot-main-project/                 # Main Godot 4.7.2 project
    ├── project.godot                   # Engine configuration, autoloads, and plugins
    ├── export_presets.cfg              # Export presets (macOS, Windows, Android/OpenXR, Web)
    ├── addons/
    │   ├── living_platform_plugin/     # Core runtime engine, Curator Dock & editor tools
    │   ├── ffmpeg/                     # Multiplatform GDExtension for MP4 video decoding
    │   ├── godot-xr-tools/             # OpenXR locomotion and VR interaction tools
    │   └── godotopenxrvendors/         # Vendor loaders for OpenXR (Meta Quest, etc.)
    ├── curated_scenes/                 # Local directory for curated scene (.tscn) files
    └── downloaded_living_media/        # Local fingerprint cache for Omeka media & metadata
```

---

## Key Features

* **Bi-directional Omeka S & Nextcloud Synchronization**:
  * Multi-phase build pipeline: tree prefetch, fingerprint-cached media downloads (validating `ETag`, `Last-Modified`, `Content-Length`), and typed scene-tree instantiation.
  * Environments can be filtered by **Item-Set** directly inside the **DATABASE** section of the Curator Dock.
  * Secure Nextcloud authentication via local `EditorSettings` (`LivingNextcloudAuthDialog`) and automatic scene sanitization (`LivingSceneSanitizer`) before upload.
  * Bundled TLS root certificates (`certs/cacert.pem`) for reliable HTTPS connections across platforms.
* **Curator Dock & Typed Mise-en-scène**:
  * **Areas + Objects** tab: Hierarchical scene tree with thumbnails, visibility/lock indicators, and a typed **MISE-EN-SCÈNE** inspector (`State`, `Layout` with Position/Rotation/Scale/Visit Location/Visit Rotation, `Appearance`, and `Behavior`).
  * **Events** tab: Read-only inspector of Omeka S `LivingEvent` rules (triggers, preconditions, actions, and effects) with resolved item titles.
  * **One-Click GitHub Plugin Updater**: Automatically checks GitHub Releases for newer plugin versions and notifies curators via an inline update banner or **Project → Tools → Living Culture Platform**.
  * **Editor Feature Profiles**: Switch between streamlined **Curator** mode, **Developer** mode, or the **Default** Godot layout from the Tools menu.

<div align="center">
  <img src="Docs/images/curator_dock_environment.png" alt="Curator Dock Environment Panel" width="380" />
  &nbsp;&nbsp;
  <img src="Docs/images/viewport_targets_visitpoints.png" alt="3D Viewport with Chalk Target Borders and Visit Points" width="480" />
  <br />
  <sub><em>Left: Curator Dock (Areas + Objects, Events, Mise-en-scène, Restore & Save). Right: 3D Viewport showing procedural chalk Target borders and Visit Points.</em></sub>
</div>

* **Multimodal 3D Media Support**:
  * **Static & Animated 3D Models** (GLB/GLTF): Animated characters support **Autonomous**, **Single Clip**, and **Choreography** modes with Anchor Markers, Patrol Paths, and real-time in-editor animation preview.
  * **Images & Videos** with real-time cylindrical curvature (concave/convex), diagonal scaling, and configurable `trigger_area_distance` controls.
  * **Native MP4 Video Playback** via bundled FFmpeg GDExtension.
  * **360° Panoramic Video** on inverted spherical projection.
  * **Spatial Audio** with 3D attenuation, custom rolloff curves, and low-pass filtering.
  * **Dynamic Crowds** traversing navigation meshes with configurable density (1–40).
  * **Slideshow Carousels** with 3D in-world controls, cross-fade transitions, and decorative frames.
  * **Stargate Portals** for seamless teleports between virtual environments.
  * **Target Markers** (`LivingTargetObject`) with procedural rounded-rectangle/elliptical chalk borders (`target_chalk.gdshader`) and floor labels.
* **Multi-Mode Locomotion & Guided Visits**:
  * Automatically switches between **Desktop FPS** (keyboard/mouse) and **OpenXR VR** (headsets & 6-DOF controllers), plus **Orbit Camera** (`PlayerOrbit`) for Web and mobile model-viewer exports.
  * **Visit Navigator**: Steps through the environment's `visit_path` sequentially (keys `N`/`P`, VR controller buttons, or Web JS bridge), teleporting the user to each object's floor-level `LivingVisitPoint`.
* **In-World 3D Captions**:
  * **Floating HUD**: Short descriptive text floating in front of the camera, adapting scale with distance.
  * **Long Caption**: Detailed descriptive panel and catalog metadata positioned in 3D space with dedicated audio cues.
  * **Editor Preview**: Curators can toggle **Preview Text** directly in the 3D viewport without launching the game.
* **Dynamic State & Cross-Scene Persistence**:
  * `LivingSceneManager` caches visited environments off-tree to preserve dynamic state, video positions, and avatar positions during stargate transitions.
  * `LivingEventManager` and `LivingSessionManager` process trigger-precondition-action events using global `ENTITY:VARIABLE:VALUE` tokens.

---

## Getting Started

### Prerequisites

* **Godot Engine 4.7.2+** (Standard edition — *not* the .NET build), downloadable from the official website: [godotengine.org/download](https://godotengine.org/download/).
* Network access to the target **Omeka S** instance (e.g. `https://omekadev.livingculture.it` or `https://omekas.livingculture.it`) and **Nextcloud/WebDAV** storage.
* *(Optional)* A VR headset supporting **OpenXR** (e.g. Meta Quest via Link/AirLink or PCVR) for immersive exploration.

### Setup

1. Download the project from GitHub:
   * **From GitHub Releases (recommended):** Open [github.com/IlClamaz/lcp-editor/releases/latest](https://github.com/IlClamaz/lcp-editor/releases/latest) and download **`Source code (zip)`** for the full `lcp-editor` Godot project (including `godot-main-project/`, `living_platform_plugin`, `ffmpeg`, and `godot-xr-tools`). *(The `living_platform_plugin-<version>.zip` asset contains only the plugin folder for existing Godot 4.7+ projects and is used automatically by the built-in updater.)*
   * **Or via Git:**
     ```bash
     git clone https://github.com/IlClamaz/lcp-editor.git
     ```
2. **macOS only (first-time ZIP download):** If you downloaded the `.zip` from a browser on macOS, remove Apple's quarantine security attributes before extracting (or on the extracted folder) so that the bundled **FFmpeg** native libraries (`addons/ffmpeg/`) are not blocked by Gatekeeper:
   ```bash
   xattr -cr ~/Downloads/lcp-editor-*.zip
   # or, if already extracted:
   xattr -cr /path/to/lcp-editor
   ```
3. Open **Godot Engine 4.7.2** (downloaded from [godotengine.org/download](https://godotengine.org/download/)) and import the project located in `godot-main-project/` (`project.godot`).
4. Ensure the required plugins are active in **Project → Project Settings → Plugins**:
   - `living_platform_plugin`
   - `godot-xr-tools`
5. The **Curator** dock will appear in the right-hand panel of the editor.
6. *(Optional)* Switch to the streamlined curator interface via **Project → Tools → Living Culture Platform → Editor Feature Profile → Apply Curator Profile**.
7. **Subsequent plugin updates:** After the first installation, you do not need to re-download the ZIP from GitHub. The plugin automatically checks for new GitHub Releases and shows an inline **Update** banner in the **Curator** dock (or via **Project → Tools → Living Culture Platform → Check / Pull Plugin Update (GitHub)...**) to update itself directly inside Godot.
8. In the **DATABASE** section, verify your Omeka S URL, optionally filter by **Item-Set**, select an **Environment**, and choose an existing scene to **DOWNLOAD** or `+` to **CREATE** a new one.

---

## License

This project is licensed under the **GNU General Public License v3.0** — see the [LICENSE](LICENSE) file for details.
