# Projekt Leben – Lebenssimulation (Version 0.3)

Eine Lebenssimulation im freundlichen Cartoon-Stil (inspiriert von Sims und GTA), gebaut mit der
**Godot Engine 4.7.2**. Version 0.3 erweitert die Stadt Sonnental im Süden um das Strandviertel
**„Sonnenstrand“** im Miami-/L.A.-Stil: breiter Sandstrand mit Badegästen, Palmenpromenade,
Ozean-Boulevard mit Art-déco-Hotels, Yachthafen und ein großes Meer, auf dem man mit **Yachten und
Jetskis** fahren kann. Dazu kommen **vier Autotypen**, **umfahrbare Laternen und Bäume**, die
**Auto-App** (Auto zu sich rufen) und die **Kontakte-App** für Treffen: eingeladene Figuren folgen dir,
fahren im Auto mit, kommen mit an Bord der Yacht und sitzen hinten auf dem Jetski.

![Sonnenstrand mit Badegästen](docs/screenshots/beach.jpg)

| Ozean-Boulevard | Ozean-Boulevard bei Nacht | Palmenpromenade |
|---|---|---|
| ![Boulevard](docs/screenshots/boulevard.jpg) | ![Nacht](docs/screenshots/boulevard_night.jpg) | ![Promenade](docs/screenshots/promenade.jpg) |
| **Yachthafen** | **Zu zweit auf dem Jetski** | **Mit Gästen auf der Yacht** |
| ![Hafen](docs/screenshots/harbor.jpg) | ![Jetski](docs/screenshots/jetski_duo.jpg) | ![Yacht](docs/screenshots/yacht_party.jpg) |
| **Treffen: Freunde begleiten dich** | **Kontakte-App** | **Auto-App** |
| ![Treffen](docs/screenshots/meeting.jpg) | ![Kontakte](docs/screenshots/phone_contacts.jpg) | ![Auto-App](docs/screenshots/phone_car.jpg) |
| **Mitfahrer im Familienvan** | **Laterne umgefahren** | **Karte mit Strandviertel** |
| ![Mitfahrer](docs/screenshots/car_passengers.jpg) | ![Umfahren](docs/screenshots/knock.jpg) | ![Karte](docs/screenshots/worldmap.jpg) |

---

## Spiel starten (Windows)

1. ZIP herunterladen und entpacken:
   - aus dem Chat (`ProjektLeben-v0.3-Windows.zip`), **oder**
   - auf GitHub unter **Actions → Windows-Build → neuester Lauf → Artifacts → `ProjektLeben-Windows`**
     (wird bei jedem Push automatisch gebaut und getestet).
2. `ProjektLeben.exe` starten.
3. Windows SmartScreen meldet evtl. „Der Computer wurde durch Windows geschützt“ (die .exe ist nicht
   signiert): **Weitere Informationen → Trotzdem ausführen**.

**Voraussetzungen:** Windows 10/11 (64 Bit), Grafikkarte mit DirectX 12 oder Vulkan
(fällt automatisch auf Vulkan bzw. OpenGL zurück). Bei Ruckeln im Menü (Esc) die Grafikstufe senken.

**Spielstand:** wird automatisch gespeichert (alle 2 Minuten, beim Verlassen und beim Schließen des
Fensters) und zusätzlich mit **F5** bzw. im Pausemenü. Ort: `%APPDATA%\ProjektLeben\spielstand.json`.
Spielstände aus Version 0.2 werden übernommen (Haushalt, Geld, Jobs); die Figuren starten wieder zu Hause.

## Steuerung

| Taste | Aktion |
|---|---|
| **W A S D** | Laufen / Schwimmen / Auto, Yacht und Jetski fahren (Pfeiltasten sind fürs Handy reserviert) |
| **F** | Ein-/Aussteigen: **Auto, Yacht, Jetski** (auf offenem Meer: ins Wasser springen; im Wasser: wieder aufsteigen) |
| **Pfeiltaste hoch** | **Smartphone** öffnen (Apps: Jobs, Kontakte, Auto) |
| Im Handy: **Pfeiltasten** / Maus · **Enter** / Klick | App bzw. Eintrag wählen · öffnen/ausführen |
| Im Handy: **Rücktaste** · **Pfeil runter** / **Esc** | zurück · Handy weglegen |
| **Tab** | Zwischen den Figuren des Haushalts wechseln |
| **E** | Interagieren: Türen, Stempeluhr, Kasse, Küchenstationen, Tablett, Tische |
| **1 – 7** | Auswahl in der Küche (Getränk, Eissorte, Burger-Zutaten) |
| **Rücktaste** | Küchen-Minispiel abbrechen |
| **Shift** | Sprinten (auch beim Schwimmen) |
| **Leertaste** | Springen/Klettern · im Wasser: auf Steg/Kaimauer klettern · im Auto: Handbremse |
| **C** | Ducken |
| **H** · **L** | Hupe/Schiffshorn · Licht |
| **M** | Karte (Klick = Wegpunkt) |
| **Maus ziehen** · **Mausrad** | Kamera drehen · Zoom |
| **T** · **Shift+T** | Zeit +1 Stunde · Zeitraffer an/aus |
| **R** | Zurück nach Hause |
| **F5** | Schnellspeichern |
| **F1** · **F3** · **F11** | Hilfe · FPS-Anzeige · Vollbild |
| **Esc** | Pausemenü (Speichern, Haushalt bearbeiten, Grafik, Hauptmenü, Beenden) |

## Neu in Version 0.3

### Strandviertel „Sonnenstrand“ (Miami/L.A.-Stil)
- Die Stadt wächst nach **Süden**: über die **Südstraße** (Verlängerung) oder die Ringstraße geht es
  hinunter zur **Flamingoallee** und zum **Ozean-Boulevard** direkt am Meer.
- **Ozean-Boulevard** mit Mittelstreifen voller Palmen, pastellfarbenen **Art-déco-Hotels** mit
  Neon-Schriftzügen (nachts leuchtend), Hochhäusern, Strandvillen, Cafés und Läden.
- **Palmenpromenade** – eine Fußgängerzone nach dem Vorbild der Lincoln Road in Miami Beach:
  Palmen-Inseln, pinke Bänke, orange Sonnenschirme, Zebra-Pflaster, weiße moderne Gebäude.
- **Strandpromenade** mit Wellenpflaster, Laternen und Bänken; Holzstege führen über den Sand.
- Sehr viele **Palmen** (drei Sorten) entlang der Straßen, am Strand und an der Promenade.

### Strand, Meer & Schwimmen
- Langer **Sandstrand** mit **Sonnenliegen**, Sonnenschirmen, bunten **Strandtüchern**,
  Rettungsschwimmer-Türmen, Strandbar, Duschen, Beachvolleyball und Jetski-Verleih.
- **160 Badegäste**: liegen auf Liegen und Handtüchern, sonnen sich, spielen Volleyball, spazieren am
  Wasser, stehen in den Wellen und schwimmen im Meer.
- Großes **Meer** bis zum Horizont mit Wellen, Schaum an der Brandung, Meeresrauschen und
  Tiefenfärbung. Man kann ins Wasser laufen und **schwimmen** (Shift = schneller); mit der Leertaste
  klettert man auf Stege und Kaimauern.
- Autos, die ins Meer fahren, gehen unter (aussteigen und an Land schwimmen).

### Boote: Yachten und Jetskis
- **Yachthafen** im Westen mit Stegen, Kaimauer, Hafenmeister-Haus und Leuchtturm: **Yachten** liegen
  an den Stegen, **Jetskis** am Jetski-Steg – und weitere Jetskis **am Strand** geparkt.
- Mit **F** einsteigen (Yacht: an Bord gehen und ans Steuer; Jetski: aufsitzen) und mit **W A S D** über
  das Meer fahren. Eigene Wasserphysik mit Auftrieb an mehreren Rumpfpunkten, Wellen, Gleitfahrt,
  Schräglage in Kurven (Jetski), Bugwelle und Gischt, Motorsounds und Schiffshorn (**H**).
- Auf offenem Meer **F**: ins Wasser springen; schwimmend mit **F** wieder auf den Jetski/die Yacht.

### Neue Autos
- Vier Typen: **Kleinwagen**, **Sportwagen** (schnell, tief, Heckspoiler), **Pickup-Truck**
  (hoch, Ladefläche) und **Familienvan** (vier Sitze, Schiebe-Optik). Jeder Typ hat eigene Fahrwerte
  (Beschleunigung, Höchstgeschwindigkeit, Gewicht, Lenkung) und eigene Motorsounds.
- Die Autos stehen in der ganzen Stadt auf Parkplätzen, Einfahrten und im Parkhaus.

### Umfahren: Laternen, Bäume und Palmen
- **Straßenlaternen**, **Bäume** und **Palmen** kann man mit dem Auto **umfahren**: sie kippen
  physikalisch um, das Auto wird nur etwas abgebremst (mit Geräusch). Nach einer Weile stehen sie
  wieder (abseits des Blickfelds).

### Smartphone: Auto-App
- **„Zu mir rufen“**: Dein Standardauto wird gebracht und **immer am Straßenrand** in deiner Nähe
  geparkt (freier Platz auf der Fahrbahn, rechts außen). Das Handy sagt, in welcher Straße es steht.
- **„Route zum Auto“** setzt das Navi; das Auto ist auf Minimap und Karte markiert.
- In einem anderen Auto sitzend: **„Als Standardauto speichern“** (z. B. einen Sportwagen).

### Smartphone: Kontakte & Treffen
- Die **Kontakte-App** zeigt die Figuren deines **Haushalts** und der Nachbarsfamilie **Sommer**
  (Sophie, Jonas und Luca – sie wohnen in einer Strandvilla im neuen Viertel und leben ihren eigenen
  Alltag).
- Kontakt anklicken → **„Zum Treffen einladen“**: Die Figur kommt zu dir und **begleitet dich**
  (läuft, rennt, schwimmt hinterher). Mehrere Figuren gleichzeitig möglich.
- Begleiter **steigen mit ein**: im Auto auf den **Beifahrersitz** bzw. die Rückbank, auf der Yacht an
  Bord (Sitzbank am Heck), auf dem Jetski **hinten aufsitzen** (hält sich am Fahrer fest).
  Steigst du aus, steigen sie auch aus.
- **„Verabschieden“** bzw. **„Treffen beenden“** schickt sie wieder ihrer Wege.

## Neu in Version 0.2

- **Charakter-Editor** wie in Sims: Körperform, Größe, Statur, Muskeln, Hautfarbe, 8 Frisuren,
  Haar-/Augenfarbe, Bart, Brille, Kleidung mit Farben; **Haushalt mit bis zu 6 Figuren**.
- **Mehrere Figuren** gleichzeitig in der Stadt (**Tab** wechselt), die anderen handeln selbstständig
  (Arbeit, Park, Innenstadt, schlafen). Jede Figur hat eigenes Geld und einen eigenen Job.
- **Smartphone mit Job-App** und der Job als Servicekraft im Fastfood-Restaurant **„Sonnen-Burger“**:
  einstempeln, Bestellung an der Kasse aufnehmen, Getränke zapfen, Burger belegen, Pommes frittieren,
  Softeis, servieren, Geld am Tisch abholen.
- **Spielstand lokal** (JSON) mit Hauptmenü „Weiterspielen“/„Neues Spiel“.

| Charakter-Editor | Gastraum des Sonnen-Burgers | Burger belegen |
|---|---|---|
| ![Editor](docs/screenshots/creator.jpg) | ![Gastraum](docs/screenshots/dining.jpg) | ![Küche](docs/screenshots/kitchen.jpg) |

<details>
<summary>Der Job im Sonnen-Burger Schritt für Schritt</summary>

1. Job in der Job-App annehmen, zum Restaurant gehen und an der **Stempeluhr** (neben dem Durchgang
   zur Küche) **einstempeln** – die Figur trägt dann Uniform mit Mütze.
2. Gäste kommen herein und stellen sich an. An der **Kasse** mit **E** die **Bestellung aufnehmen**.
   Die Bestellung erscheint als Zettel rechts im HUD und auf dem Küchen-Bildschirm, das Tablett liegt
   an der Ausgabe.
3. In der Küche zubereiten:
   - **Getränke:** Sorte wählen (1–3), **E gedrückt halten** und im **grünen Bereich** loslassen.
   - **Burger:** Pattys auf den **Grill**, wenn sie braun sind ins **Warmhaltefach** (nicht verbrennen
     lassen!). An der Burger-Station mit **1–7** in der richtigen Reihenfolge belegen.
   - **Pommes:** in die Fritteuse, nach ein paar Sekunden goldbraun abfüllen.
   - **Eis:** Sorte wählen und wie beim Getränk zapfen.
4. Jedes Teil mit **E** auf das **Tablett** legen, dann das Tablett **zum markierten Tisch** bringen.
5. Die Gäste essen, räumen ab und lassen **Geld auf dem Tisch** liegen – abholen (Rechnung + Trinkgeld).
6. An der Stempeluhr **ausstempeln**.

</details>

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
