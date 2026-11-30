# Projekt Leben – Lebenssimulation (Version 0.2)

Eine Lebenssimulation im freundlichen Cartoon-Stil (inspiriert von Sims und GTA), gebaut mit der
**Godot Engine 4.7.2**. In Version 0.2 erstellst du deinen eigenen Haushalt im Charakter-Editor,
lebst mit mehreren Figuren im Stadtviertel **Sonnental**, nimmst über das **Smartphone** einen Job an
und arbeitest im Fastfood-Restaurant **„Sonnen-Burger“**. Der Spielstand wird lokal gespeichert.

![Gastraum des Sonnen-Burgers](docs/screenshots/dining.jpg)

| Charakter-Editor | Hauptmenü | Smartphone mit Job-App |
|---|---|---|
| ![Editor](docs/screenshots/creator.jpg) | ![Menü](docs/screenshots/menu.jpg) | ![Handy](docs/screenshots/phone.jpg) |
| **Burger belegen** | **Sonnen-Burger von außen** | **Haushalt im HUD** |
| ![Küche](docs/screenshots/kitchen.jpg) | ![Restaurant](docs/screenshots/restaurant.jpg) | ![HUD](docs/screenshots/hud.jpg) |

---

## Spiel starten (Windows)

1. ZIP herunterladen und entpacken:
   - aus dem Chat (`ProjektLeben-v0.2-Windows.zip`), **oder**
   - auf GitHub unter **Actions → Windows-Build → neuester Lauf → Artifacts → `ProjektLeben-Windows`**
     (wird bei jedem Push automatisch gebaut und getestet).
2. `ProjektLeben.exe` starten.
3. Windows SmartScreen meldet evtl. „Der Computer wurde durch Windows geschützt“ (die .exe ist nicht
   signiert): **Weitere Informationen → Trotzdem ausführen**.

**Voraussetzungen:** Windows 10/11 (64 Bit), Grafikkarte mit DirectX 12 oder Vulkan
(fällt automatisch auf Vulkan bzw. OpenGL zurück). Bei Ruckeln im Menü (Esc) die Grafikstufe senken.

**Spielstand:** wird automatisch gespeichert (alle 2 Minuten, beim Verlassen und beim Schließen des
Fensters) und zusätzlich mit **F5** bzw. im Pausemenü. Ort: `%APPDATA%\ProjektLeben\spielstand.json`.

## Steuerung

| Taste | Aktion |
|---|---|
| **W A S D** | Laufen / Auto fahren (Pfeiltasten sind fürs Handy reserviert) |
| **Pfeiltaste hoch** | **Smartphone** öffnen |
| Im Handy: **Pfeiltasten** / Maus · **Enter** / Klick | App bzw. Eintrag wählen · öffnen/ausführen |
| Im Handy: **Rücktaste** · **Pfeil runter** / **Esc** | zurück · Handy weglegen |
| **Tab** | Zwischen den Figuren des Haushalts wechseln |
| **E** | Interagieren: Türen, Stempeluhr, Kasse, Küchenstationen, Tablett, Tische |
| **1 – 7** | Auswahl in der Küche (Getränk, Eissorte, Burger-Zutaten) |
| **Rücktaste** | Küchen-Minispiel abbrechen |
| **Shift** · **Leertaste** · **C** | Sprinten · Springen/Klettern (im Auto: Handbremse) · Ducken |
| **F** · **H** · **L** | Ins Auto ein-/aussteigen · Hupe · Autolicht |
| **M** | Karte (Klick = Wegpunkt) |
| **Maus ziehen** · **Mausrad** | Kamera drehen · Zoom |
| **T** · **Shift+T** | Zeit +1 Stunde · Zeitraffer an/aus |
| **R** | Zurück nach Hause |
| **F5** | Schnellspeichern |
| **F1** · **F3** · **F11** | Hilfe · FPS-Anzeige · Vollbild |
| **Esc** | Pausemenü (Speichern, Haushalt bearbeiten, Grafik, Hauptmenü, Beenden) |

## Neu in Version 0.2

### Charakter-Editor (wie in Sims)
- Statt Mann/Frau: **eigene Figuren gestalten** – Name, Körperform (maskulin/feminin),
  **Größe**, **Statur** (schlank ↔ kräftig), **Muskeln**, **Hautfarbe**.
- **8 Frisuren** (Kurz, Pferdeschwanz, Bob, Lang, Locken, Dutt, Glatze, Stoppeln), **Haarfarbe** und
  **Augenfarbe** (Farbfelder oder eigene Farbe), **Bart** (Schnurrbart/Vollbart), **Brille**.
- **Kleidung:** Oberteil (T-Shirt, Langarm, Top, Hemd, Kleid), Hose/Shorts/Rock, Schuhe – jeweils mit Farbe.
- Live-Vorschau auf der Bühne (mit der Maus drehen, Gesichts-Ansicht), Zufallsknopf für Aussehen und Namen.
- **Haushalt mit bis zu 6 Figuren**; später im Pausemenü unter „Haushalt bearbeiten“ änderbar
  (Geld, Job und Position bleiben erhalten).

### Mehrere Figuren
- Alle Figuren leben gleichzeitig in der Stadt. **Tab** wechselt die gesteuerte Figur.
- Die anderen handeln selbstständig (KI): gehen zur Arbeit und verdienen dort Geld, spazieren durch den
  Park oder die Innenstadt, schauen beim Sonnen-Burger vorbei, gehen abends nach Hause und schlafen.
  Man trifft sie in der Stadt (Namensschild), sie stehen auf Minimap und Karte.
- **Jede Figur hat ihren eigenen Kontostand und Job** (Startkapital 250 €). Das HUD zeigt Name, Geld,
  Job und eine Haushaltsliste mit den Tätigkeiten der anderen.

### Smartphone & Job-App
- **Pfeiltaste hoch** holt das Handy hervor (Uhrzeit, Kontostand, App-Raster). Apps wählt man mit den
  Pfeiltasten oder der Maus. Vorerst funktioniert die **Job-App**; weitere Apps sind als „bald“ markiert.
- Job-App: Stellenangebote ansehen, **Job annehmen**, **kündigen**, **Route zum Arbeitsplatz** (Navi).

### Fastfood-Restaurant „Sonnen-Burger“
An der Ecke Parkring/Südstraße, gegenüber vom Park: Glasfront mit Schiebetür, Theke mit Kasse und
Tablett-Ausgabe, Küchenzeile mit **Fritteuse, Grill, Warmhaltefach, Burger-Station, Getränkespender und
Softeis-Maschine**, Bestell-Bildschirm, Menütafeln, 6 Tische, Tablett-Rückgabe mit Abfall, Stempeluhr,
Kühlung und Lager, Vorplatz mit Sonnenschirmen, Parkplatz und Werbepylon.

### Der Job (Servicekraft)
1. Job in der Job-App annehmen, zum Restaurant gehen und an der **Stempeluhr** (neben dem Durchgang
   zur Küche) **einstempeln** – die Figur trägt dann Uniform mit Mütze.
2. Gäste kommen herein und stellen sich an. An der **Kasse** mit **E** die **Bestellung aufnehmen**.
   Die Bestellung erscheint als Zettel rechts im HUD und auf dem Küchen-Bildschirm, das Tablett liegt
   an der Ausgabe.
3. In der Küche zubereiten:
   - **Getränke:** Sorte wählen (1–3), **E gedrückt halten** und im **grünen Bereich** loslassen
     (zu wenig oder übergelaufen mögen die Gäste nicht).
   - **Burger:** Pattys auf den **Grill** legen, wenn sie braun sind ins **Warmhaltefach** (nicht
     verbrennen lassen!). An der Burger-Station mit **1–7** in der richtigen Reihenfolge belegen:
     Brötchen, Patty, Käse, Salat, Tomate, Bacon, Brötchen (das HUD zeigt das Rezept).
   - **Pommes:** in die Fritteuse, nach ein paar Sekunden goldbraun abfüllen.
   - **Eis:** Sorte wählen und wie beim Getränk zapfen.
4. Jedes Teil mit **E** auf das **Tablett** legen. Ist es komplett, das Tablett nehmen und **zum Tisch**
   der Gäste bringen (der Tisch ist markiert) – **E** serviert.
5. Die Gäste essen, **räumen ihr Tablett selbst zur Rückgabe** und lassen **Geld auf dem Tisch** liegen.
6. **Geld am Tisch abholen** – es wird dem Konto der Figur gutgeschrieben (Rechnung + Trinkgeld; schnell
   und richtig serviert gibt es mehr). Zu lange Wartezeiten verärgern die Gäste.
7. An der Stempeluhr **ausstempeln** (liegengebliebenes Geld wird dabei eingesammelt).

### Weiteres
- **Spielstand lokal** (JSON): Haushalt, Aussehen, Kontostände, Jobs, Positionen, Uhrzeit und Tag.
  Hauptmenü mit „Weiterspielen“ und „Neues Spiel“.
- Steuerung: Laufen und Fahren nur noch mit **W A S D**, die Pfeiltasten gehören dem Handy.

## Was schon vorher da war

| Klettern im Parkour-Park | Nacht in Sonnental |
|---|---|
| ![Klettern](docs/screenshots/climb.jpg) | ![Nacht](docs/screenshots/night.jpg) |

- **Stadtviertel Sonnental** mit Innenstadt, Wohngebiet, Sonnenberg mit Serpentinen, Parkour-Park,
  betretbaren Häusern (Dach blendet aus), Läden, Supermarkt, Parkhaus.
- **Autos** mit Fahrphysik, Ein-/Aussteige-Animation, Tacho und Sounds; **Fußgänger** auf den Gehwegen.
- **Karte (M)** mit Wegpunkt und **Minimap** mit Routenführung.
- Laufen, Sprinten mit Ausdauer, Springen, Ducken, **Klettern** (Kante greifen, hangeln, hochziehen),
  Fallschaden, MMO-Kamera, **Tag/Nacht-Zyklus** (1 Spieltag = 10 Minuten), 4 Grafikstufen.

---

## Weiterentwickeln

1. **Godot 4.7.2** (Standard-Version, nicht .NET) herunterladen: <https://godotengine.org/download>
2. In Godot **Importieren** → `project.godot` aus diesem Ordner wählen.
3. **F5** startet das Spiel. Tipp (Projekt → Projekteinstellungen → Ausführen):
   `-- --start=female --hour=20` überspringt das Menü, `-- --continue` lädt direkt den Spielstand.

### Projektstruktur

```
scenes/main.tscn                Einstiegsszene
scripts/core/                   game.gd (Haushalt, Spielstand, Einstellungen), main.gd (Menü -> Editor -> Welt),
                                sim_data.gd (Figur: Name, Geld, Job), jobs.gd, mesh_factory.gd
scripts/player/                 player.gd (Steuerung, Interaktion, Tragen), character_model.gd (Figur + Animation),
                                appearance.gd (Aussehen: Körper, Frisuren, Kleidung, Farben)
scripts/ai/sim_brain.gd         KI der nicht gesteuerten Figuren
scripts/restaurant/             Sonnen-Burger: Grundriss, Gebäude, Spiellogik, Gäste, Speisen
scripts/city/                   Stadtplan, Straßen, Gebäude, Türen, Deko
scripts/npc/                    Fußgänger, Gehweg-Routen (ped_graph.gd)
scripts/vehicle/                Autos
scripts/ui/                     HUD, Hauptmenü, Charakter-Editor, Smartphone, Restaurant-HUD, Karte, Pausemenü
scripts/world/                  game_world.gd (Spielszene, Figurenwechsel), Tag/Nacht, Navigation
shaders/                        Himmel, Boden, Stadt, Figuren, Gras, Laub
tests/                          automatische Tests + Screenshot-Tools (werden nicht exportiert)
tools/setup_input.gd            schreibt die Tastenbelegung in project.godot
```

### Tests

```bash
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn        # Bewegung/Klettern (39)
godot --headless --path . --fixed-fps 60 res://tests/vehicle_test.tscn       # Auto/Türen (21)
godot --headless --path . --fixed-fps 60 res://tests/map_test.tscn           # Karte/Navi (12)
godot --headless --path . --fixed-fps 60 res://tests/restaurant_test.tscn    # Fastfood-Job komplett (31)
godot --headless --path . --fixed-fps 60 res://tests/household_test.tscn     # Haushalt/KI (9)
godot --headless --path . --fixed-fps 60 res://tests/ui_flow_test.tscn       # Menü, Editor, Handy, Speichern (32)
```

Die Tests simulieren echte Tastendrücke – z. B. spielt `restaurant_test` eine komplette Schicht:
Job im Handy annehmen, einstempeln, Bestellung aufnehmen, Burger/Getränk/Pommes/Eis zubereiten,
servieren, Gäste essen und räumen ab, Geld kassieren, ausstempeln.

### Windows-.exe bauen

- **Automatisch:** GitHub Actions baut bei jedem Push (`.github/workflows/windows-build.yml`).
  Ein Tag wie `v0.2` erzeugt zusätzlich ein GitHub-Release mit ZIP.
- **Lokal:** In Godot *Editor → Export-Vorlagen verwalten* installieren, dann *Projekt → Exportieren →
  Windows Desktop*. Oder per Kommandozeile:

```bash
godot --headless --path . --export-release "Windows Desktop" build/windows/ProjektLeben.exe
```

### Technische Notizen

- Alles ist **prozedural** erzeugt (keine externen 3D-Modelle): Figuren, Frisuren, Kleidung, Gebäude,
  Restaurant-Einrichtung, Speisen. Meshes der Figuren werden nach Parametern zwischengespeichert.
- Das Restaurant: feste Geometrie im Stadt-Mesh (wenige Draw-Calls), bewegliche Teile und Gäste als
  eigene Knoten; Gäste laufen kinematisch über Wegpunkte.
- KI-Figuren laufen über ein Routen-Netz aus den Gehwegen (Dijkstra) und öffnen Türen selbst.
- Physik: Jolt Physics, 60 Hz mit Physik-Interpolation. Renderer: Forward+ (Windows: Direct3D 12).

## Lizenzen

- Schrift **Nunito** – SIL Open Font License 1.1, siehe `assets/fonts/Nunito-OFL.txt`.
