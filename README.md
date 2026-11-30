# Projekt Leben – Lebenssimulation (Prototyp v0.1)

Eine Lebenssimulation im freundlichen Cartoon-Stil (inspiriert von Sims und GTA), gebaut mit der
**Godot Engine 4.7.2**. Version 0.1 ist ein Test-Spielplatz für die Grundmechaniken: Charakterwahl,
Laufen, Sprinten, Springen, Ducken, Klettern, MMO-Kamera, Tag/Nacht-Zyklus und HUD.

![Spawn-Ansicht](docs/screenshots/spawn.jpg)

| Charakterauswahl | Klettern | Abendstimmung |
|---|---|---|
| ![Menü](docs/screenshots/menu.jpg) | ![Klettern](docs/screenshots/climb.jpg) | ![Abend](docs/screenshots/sunset.jpg) |
| **An der Kante hängen** | **Nacht mit Laternen** | **Sprinten** |
| ![Hängen](docs/screenshots/hang.jpg) | ![Nacht](docs/screenshots/night.jpg) | ![Sprinten](docs/screenshots/sprint.jpg) |

---

## Spiel starten (Windows)

1. ZIP herunterladen und entpacken:
   - aus dem Chat (`ProjektLeben-v0.1-Windows.zip`), **oder**
   - auf GitHub unter **Actions → Windows-Build → neuester Lauf → Artifacts → `ProjektLeben-Windows`**
     (wird bei jedem Push automatisch gebaut und getestet).
2. `ProjektLeben.exe` starten.
3. Windows SmartScreen meldet evtl. „Der Computer wurde durch Windows geschützt" (die .exe ist nicht
   signiert): **Weitere Informationen → Trotzdem ausführen**.

**Voraussetzungen:** Windows 10/11 (64 Bit), Grafikkarte mit DirectX 12 oder Vulkan
(fällt automatisch auf Vulkan bzw. OpenGL zurück). Bei Ruckeln im Menü (Esc) die Grafikstufe senken.

## Steuerung

| Taste | Aktion |
|---|---|
| **W A S D** / Pfeiltasten | Laufen (relativ zur Kamera) |
| **Shift** (halten) | Sprinten – verbraucht Ausdauer |
| **Leertaste** | Springen · vor einer Kante: **Klettern** |
| **C** | Ducken an/aus |
| **Linke Maustaste ziehen** | Kamera um die Figur drehen (Laufrichtung bleibt) |
| **Rechte Maustaste ziehen** | Kamera drehen **und** Lauf-/Blickrichtung mitsteuern |
| **Beide Maustasten** | Vorwärts laufen |
| **Mausrad** | Zoom |
| Beim Hängen: **W** / **A D** / **S** | Hochziehen / Hangeln / Loslassen |
| **T** · **Shift+T** | Zeit +1 Stunde · Zeitraffer an/aus |
| **R** | Zurück zum Startpunkt |
| **F1** · **F3** · **F11** | Hilfe · FPS-Anzeige · Vollbild |
| **Esc** | Pausemenü (Grafikstufe, Vollbild, Charakter wechseln, Beenden) |

## Was Version 0.1 kann

- **Charakterauswahl** Mann/Frau auf einer Bühne (überfahrener Charakter winkt).
- **Prozedurale Cartoon-Charaktere**: runde, Sims-artige Figuren mit Gesicht (blinzelnde Augen,
  Brauen, Mund), Frisuren (Mann: Kurzhaar mit Tolle, Frau: Pferdeschwanz mit Haar-Physik).
- **Prozedurale Animationen**: Atmen, Umschauen, Gehen, Rennen, Ducken, Sprung, Fall, Landung,
  Hängen, Hangeln, Hochziehen, Überklettern – mit Arm-IK, damit die Hände wirklich an der Kante greifen.
- **Bewegung**: kamerarelativ, Sprinten mit **Ausdauer** (leert sich, Erschöpfung, lädt wieder auf),
  Springen, Ducken (passt durch niedrige Stellen), automatisches **Treppensteigen**, zu steile
  Schrägen rutscht man hinunter.
- **Klettern**: Kante greifen, festhalten, seitlich hangeln, mit dem Körper hochziehen; niedrige
  Hindernisse werden direkt überklettert.
- **Leben**: Fallschaden bei tiefen Stürzen, langsame Regeneration, bei 0 Leben „ohnmächtig" und
  Neustart am Startpunkt.
- **MMO-Kamera** mittig hinter der Figur, mit Kollision (kein Blick durch Wände) und Zoom.
- **Himmel mit Tag/Nacht-Zyklus**: 1 Spieltag = **10 Minuten**, Uhrzeit oben rechts. Sonnenauf- und
  -untergang, Wolken, Mond und Sterne, Laternen gehen abends an.
- **HUD**: Leben und Ausdauer oben links, Uhrzeit oben rechts, Kontext-Hinweise (z. B.
  „[Leertaste] Klettern"), Hilfe-Overlay.
- **Grafik**: Forward+-Renderer, weiche Schatten, Umgebungsverdeckung (SSAO), indirektes Licht
  (SSIL), Bloom, Luftperspektive, Gras mit Wind, 4 Qualitätsstufen im Pausemenü.

## Das Testgelände

Der gekachelte Platz (1-m-Fugen, blaue Linien alle 5 m) enthält Stationen zum Ausprobieren:

| Station | Was man testen kann |
|---|---|
| **Höhen-Test** | Kisten von 0,5 m bis 3,0 m: Überklettern, Kante greifen, Hängen |
| **Kletterturm** | 3 Stufen à 2,2 m – Stufe für Stufe hochklettern, oben Fallschaden testen |
| **Hangelwand** | 12 m lange, 2,6 m hohe Wand zum Hangeln; daneben eine hohe Wand mit Trittkiste |
| **Treppe & Rampe** | 10 Stufen auf eine Plattform, 20°-Rampe hinunter |
| **Schrägen** | 15° und 30° begehbar, 50° zu steil |
| **Sprung-Parcours** | Plattformen mit Lücken von 1,0 bis 3,0 m (große Lücken nur mit Sprint) |
| **Hindernisse** | Mauern 0,8 m / 1,1 m, Kiste 1,3 m, Kistentreppe |

---

## Weiterentwickeln

1. **Godot 4.7.2** (Standard-Version, nicht .NET) herunterladen: <https://godotengine.org/download>
2. In Godot **Importieren** → `project.godot` aus diesem Ordner wählen.
3. **F5** startet das Spiel. Tipp: Mit `-- --start=female --hour=20` (Projekt → Projekteinstellungen
   → Ausführen) kann man das Menü überspringen und eine Uhrzeit setzen.

### Projektstruktur

```
scenes/main.tscn                Einstiegsszene
scripts/core/                   game.gd (globaler Zustand/Einstellungen), main.gd (Ablauf), mesh_factory.gd
scripts/player/                 player.gd (Steuerung, Ausdauer, Leben, Klettern), character_model.gd (Figur + Animation)
scripts/camera/camera_rig.gd    MMO-Kamera
scripts/world/                  game_world.gd, test_level.gd (Gelände/Parcours/Deko), day_night_cycle.gd, street_lamp.gd
scripts/ui/                     HUD, Charakterauswahl, Pausemenü, UI-Stile
shaders/                        Himmel, Boden, Blöcke, Laub, Gras
tests/                          automatische Tests + Screenshot-Tools (werden nicht exportiert)
```

Wichtige Werte (Laufgeschwindigkeit, Sprunghöhe, Ausdauer, Tageslänge …) stehen als `@export`-Variablen
oben in `player.gd`, `day_night_cycle.gd` und `camera_rig.gd`.

### Tests

```bash
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn
```

```bash
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --female
```

```bash
godot --headless --path . --fixed-fps 60 res://tests/ui_flow_test.tscn
```

Die Tests simulieren echte Tastatureingaben (39 Prüfungen: Laufen, Sprint/Ausdauer, Springen, Ducken,
Überklettern, Kante greifen, Hängen, Hangeln, Loslassen, Treppe, Rampe, Schrägen, Fallschaden,
Regeneration, Ohnmacht/Respawn, Kamera-Maustasten, Tageslänge) bzw. den UI-Ablauf
(Menü → Spiel → Pause → Grafikstufe → zurück ins Menü).

### Windows-.exe bauen

- **Automatisch:** GitHub Actions baut bei jedem Push (`.github/workflows/windows-build.yml`).
  Ein Tag wie `v0.2` erzeugt zusätzlich ein GitHub-Release mit ZIP.
- **Lokal:** In Godot *Editor → Export-Vorlagen verwalten* installieren, dann *Projekt → Exportieren →
  Windows Desktop*. Oder per Kommandozeile:

```bash
godot --headless --path . --export-release "Windows Desktop" build/windows/ProjektLeben.exe
```

### Technische Notizen

- Alles ist **prozedural** erzeugt (keine externen 3D-Modelle): Figuren, Bäume, Gelände, Himmel.
  Die Figur (`CharacterModel`) ist gekapselt und kann später durch ein echtes animiertes Modell
  (z. B. aus Blender/Mixamo) ersetzt werden, ohne die Steuerung umzubauen.
- Physik: Jolt Physics, 60 Hz mit Physik-Interpolation (flüssig auch auf 144-Hz-Monitoren).
- Renderer: Forward+, unter Windows standardmäßig Direct3D 12 (automatischer Rückfall auf Vulkan/OpenGL).

## Lizenzen

- Schrift **Nunito** – SIL Open Font License 1.1, siehe `assets/fonts/Nunito-OFL.txt`.
