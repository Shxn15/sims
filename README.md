# Projekt Leben – Lebenssimulation (Version 0.4 · „Auto-Update“)

Eine Lebenssimulation im freundlichen Cartoon-Stil (inspiriert von Sims und GTA), gebaut mit der
**Godot Engine 4.7.2**. Version 0.4 dreht sich ganz ums Auto: **komplett neue, detaillierte
Automodelle** (fünf Typen), **fünf Werkstattgaragen** in der Stadt, in die man hineinfährt, um sein Auto
zu **tunen** (Motor, Turbo, Getriebe, Bremsen, Fahrwerk, Reifen, Karosserie) und **umzugestalten**
(Lack in vielen Farben und Lackarten, Felgen, Motorhauben, Front- und Heckschürzen, Spoiler, Schweller,
Innenraum, Scheinwerferfarbe, Unterbodenbeleuchtung, Tönung). Autos haben jetzt **Werte**
(Geschwindigkeit, Beschleunigung, Handling, Bremsen, Robustheit), können **kaputtgehen** (Kratzer,
Beulen, abfallende Teile, Motorschaden) und werden in der Werkstatt **repariert**. Der **Kofferraum**
lässt sich öffnen, und die **Reifengeräusche** beim Lenken wurden komplett überarbeitet.

![Werkstatt-Menü: Spoiler](docs/screenshots/v04_menu_spoiler.jpg)

| Fünf neue Automodelle | … von hinten | Werkstatt von außen |
|---|---|---|
| ![Aufstellung](docs/screenshots/v04_lineup.jpg) | ![Heck](docs/screenshots/v04_lineup_rear.jpg) | ![Werkstatt](docs/screenshots/v04_exterior.jpg) |
| **Werkstatt innen** | **Motor tunen (Haube offen)** | **Lackfarbe wählen** |
| ![Innen](docs/screenshots/v04_interior.jpg) | ![Motor](docs/screenshots/v04_menu_perf.jpg) | ![Lack](docs/screenshots/v04_menu_paint.jpg) |
| **Felgen** | **Innenraum: Luxussitze** | **Unterbodenbeleuchtung** |
| ![Felgen](docs/screenshots/v04_menu_rims.jpg) | ![Sitze](docs/screenshots/v04_menu_interior.jpg) | ![Neon](docs/screenshots/v04_menu_neon.jpg) |
| **Lackart (Perlmutt, Metallic, Matt …)** | **Fertig getunt** | **Unfall: Beulen, Teile ab, Rauch** |
| ![Lackart](docs/screenshots/v04_menu_finish.jpg) | ![Getunt](docs/screenshots/v04_menu_tuned.jpg) | ![Unfall](docs/screenshots/v04_crash.jpg) |

---

## Spiel starten (Windows)

1. ZIP herunterladen und entpacken:
   - aus dem Chat (`ProjektLeben-v0.4-Windows.zip`), **oder**
   - auf GitHub unter **Actions → Windows-Build → neuester Lauf → Artifacts → `ProjektLeben-Windows`**
     (wird bei jedem Push automatisch gebaut und getestet).
2. `ProjektLeben.exe` starten.
3. Windows SmartScreen meldet evtl. „Der Computer wurde durch Windows geschützt“ (die .exe ist nicht
   signiert): **Weitere Informationen → Trotzdem ausführen**.

**Voraussetzungen:** Windows 10/11 (64 Bit), Grafikkarte mit DirectX 12 oder Vulkan
(fällt automatisch auf Vulkan bzw. OpenGL zurück). Bei Ruckeln im Menü (Esc) die Grafikstufe senken.

**Spielstand:** wird automatisch gespeichert (alle 2 Minuten, beim Verlassen und beim Schließen des
Fensters) und zusätzlich mit **F5** bzw. im Pausemenü. Ort: `%APPDATA%\ProjektLeben\spielstand.json`.
Spielstände aus Version 0.2/0.3 werden übernommen (Haushalt, Geld, Jobs, Standardauto); die Figuren starten wieder zu Hause.

## Steuerung

| Taste | Aktion |
|---|---|
| **W A S D** | Laufen / Schwimmen / Auto, Yacht und Jetski fahren (Pfeiltasten sind fürs Handy reserviert) |
| **F** | Ein-/Aussteigen: **Auto, Yacht, Jetski** (auf offenem Meer: ins Wasser springen; im Wasser: wieder aufsteigen) |
| **Pfeiltaste hoch** | **Smartphone** öffnen (Apps: Jobs, Kontakte, Auto) |
| Im Handy: **Pfeiltasten** / Maus · **Enter** / Klick | App bzw. Eintrag wählen · öffnen/ausführen |
| Im Handy: **Rücktaste** · **Pfeil runter** / **Esc** | zurück · Handy weglegen |
| **Tab** | Zwischen den Figuren des Haushalts wechseln |
| **E** | Interagieren: Türen, Stempeluhr, Kasse, Küchenstationen, Tablett, Tische · am Heck eines Autos: **Kofferraum** auf/zu |
| **Werkstatt** | Mit dem Auto durchs Rolltor hineinfahren und anhalten – das Werkstatt-Menü öffnet sich |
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

## Neu in Version 0.4

### Neue, detaillierte Automodelle
- Alle Autos sind **komplett neu modelliert**: Die Karosserie entsteht aus vielen Querschnitten
  (glatte, gewölbte Flächen statt Kisten) mit echten **Radläufen**, ausgestellten Kotflügeln,
  Schulterlinie, Kabine mit **A/B/C-Säulen**, bündigen Scheiben und Zierleisten.
- **Fünf Typen**: Kleinwagen (runder Fünftürer mit Heckklappe), **Sportwagen** (geschwungenes GT-Coupé
  mit langer Haube und Fließheck), **neu: Supersportwagen** (flacher Keil mit Mittelmotor, Lufteinlässen
  und **Scherentüren**), **Pickup-Truck** (hohe Haube, großer Chromgrill, Doppelkabine, Ladefläche,
  Trittbretter, Kotflügelverbreiterungen) und **Familienvan** (große Glasfläche, Dachreling).
- Details: Scheinwerfer mit Tagfahrlicht, Rückleuchten mit Rückfahr- und Blinkerfeld, dritte
  Bremsleuchte, Kühlergrill mit Wabengitter, Kennzeichen mit EU-Feld und Schrift, Spiegel, Türgriffe,
  Scheibenwischer, Tankdeckel, Auspuff, Antenne, Radhäuser.
- **Räder**: Reifen mit Flanke und Profil, **10 Felgendesigns**, Bremsscheiben und Bremssättel hinter
  den Speichen (größer mit besseren Bremsen).
- **Innenraum**: Armaturenbrett mit leuchtenden Instrumenten und Bildschirm, Mittelkonsole mit
  Schalthebel, Pedale, Türverkleidungen, Himmel, Teppich, Sitze.
- **Türen, Motorhaube und Kofferraum/Heckklappe/Ladeklappe** sind eigene Teile mit Materialstärke.
  **Kofferraum öffnen**: zu Fuß ans Heck stellen und **E** drücken (beim Pickup geht die Ladeklappe nach
  unten auf, beim Supersportwagen die Motorabdeckung).

### Werkstattgaragen
- **Fünf Werkstätten** in der Stadt verteilt (auf der Karte als „Werkstatt“): Schrauber-Werkstatt West,
  Tuning-Werk Ost, Garage am Südring, Strand-Garage und Bergwerkstatt Nord.
- Gebäude mit rotem Ziegel, **Rolltor** (öffnet sich automatisch, wenn man davorsteht), Leuchtschrift.
  Innen wie eine echte Werkstatt: hell gestrichene Ziegelwände mit Relief, Betonboden mit Sprenkeln und
  Ölflecken, Leuchtstoffröhren, sechseckige Wandleuchten, Montagegrube mit Gitterrost, Schwerlastregal
  mit Reifen, Spinde, Werkbank mit Lochwand und Werkzeug, Schraubstock, roter Werkzeugschrank,
  Ölfässer, Schleifbock, Werkzeugwagen, Rangierwagenheber, Kompressor, Fenster, Uhr.
- **Mit dem Auto hineinfahren und anhalten** → das Werkstatt-Menü öffnet sich. Beim Verlassen steht
  das Auto gewendet am Tor.

### Tuning (Leistung) und Werte
- Jedes Auto hat Werte: **Höchstgeschwindigkeit, Beschleunigung, Handling, Bremsen, Robustheit**
  (Balken im Menü, dazu km/h und 0–100-Zeit). Die Vorschau zeigt sofort, was ein Teil bringt
  (grün = besser, rot = schlechter).
- Teile in Stufen: **Motor** (4 Stufen), **Turbo** (mit Pfeifen und Abblasventil), **Getriebe**,
  **Bremsen**, **Fahrwerk** (tiefer, weniger Seitenneigung, Fahrhilfe), **Reifen** (mehr Grip),
  **Karosserie-Verstärkung** (weniger Schaden).
- **Handling mit guten Teilen sehr gut**: Fahrwerk und Reifen erhöhen Grip, Lenkansprechen und
  Stabilität (das Heck bricht kaum noch aus, das Auto liegt wie ein Brett).

### Optik (Tuning)
- **Lackfarbe**: 40 Farben plus eigene Farbe (Farbton/Sättigung/Helligkeit).
- **Lackart**: Glanz, **Metallic** (funkelnde Partikel), **Perlmutt** (schimmert je nach Blickwinkel in
  einer Effektfarbe), **Matt**, Seidenmatt, **Chrom**, Candy.
- **Felgen** (10 Designs) und **Felgenfarbe** (Chrom, Schwarz, Gold, Gunmetal …), **Bremssättel**.
- **Motorhaube** (Lüftungsschlitze, Lufthutze, Power-Dome, Carbon), **Frontschürze** (Sport-Lippe,
  Rennsport-Splitter mit Canards, Offroad-Rammschutz mit Zusatzscheinwerfern), **Heckschürze & Auspuff**
  (Sport-/Rennsport-Diffusor, Offroad-Heck mit Anhängerkupplung), **Spoiler** (Abrisskante,
  Entenbürzel, GT-Flügel, Dachspoiler), **Seitenschweller** (Sport, Carbon).
- **Innenraum**: Farbe, Bezug (Stoff, Leder, Alcantara, Carbon & Leder) und Sitze (Standard, Sportsitze,
  Luxus gesteppt).
- **Scheinwerferfarbe** (Halogen, Xenon, Eisblau, Gelb, Lila, Grün, Pink), **Unterbodenbeleuchtung** mit
  9 Farben (leuchtet auf die Straße), **Scheibentönung**.
- Alles kostet Geld (Preise im Menü). Ein Auto, in das man investiert, wird zum **eigenen Auto**
  (Auto-App) und wird mit allen Teilen gespeichert.

### Schaden & Reparatur
- Bei Unfällen bekommt das Auto je nach Aufprallstelle **Kratzer**, abgeplatzten Lack, Schmutz,
  **leichte oder starke Beulen** (die Karosserie verformt sich wirklich) und bei schweren Treffern
  **fallen Teile ab**: Stoßstangen, Motorhaube, Spiegel, Spoiler, Heckklappe, Türen – sie bleiben auf
  der Straße liegen. Scheiben bekommen Risse, ein Scheinwerfer fällt aus.
- **Motorschaden**: weniger Leistung, das Auto raucht unter der Haube; starker Seitenschaden lässt das
  Auto leicht ziehen.
- **Reparatur** in jeder Werkstatt (Kosten nach Schaden): Beulen raus, Lack neu, Teile wieder dran.

### Reifengeräusche beim Lenken überarbeitet
- Das alte Quietschen war ein reiner Sinuston und klang piepsig. Neu: ein **rauschbasiertes
  Reifenquietschen** (mehrere unruhige Gummi-Resonanzen, tiefer), dazu ein leises **Schieben** der Reifen
  in schnellen Kurven und das **Abrollgeräusch** auf dem Asphalt.
- Der Lenkwinkel wird nach Tempo und Reifengrip begrenzt: **normale Kurven quietschen nicht mehr** –
  erst beim echten Driften (Handbremse) oder Blockieren. Bessere Reifen = engere Kurven bei Tempo.
- Neue Werkstattklänge: Rolltor, Ratsche, Lackierpistole, Kasse, Leuchtstoffröhren-Brummen, klappernde
  Teile, Turbo.

## Neu in Version 0.3

### Strandviertel „Sonnenstrand“ (Miami/L.A.-Stil)
- Die Stadt wächst nach **Süden**: Von der Ringstraße führen **Korallenweg**, **Strandallee**
  (Verlängerung der Südstraße) und **Delfinweg** hinunter zur **Flamingoallee** und zum
  **Ozean-Boulevard** direkt am Meer.
- **Ozean-Boulevard** direkt am Strand mit Palmenreihen, pastellfarbenen **Art-déco-Hotels** mit
  Neon-Schriftzügen (nachts leuchtend), Cafés und Läden; an der **Flamingoallee** stehen Hochhäuser,
  in den Seitenstraßen Strandvillen.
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
- **Yachthafen** im Westen mit Stegen, Kaimauer, Hafenmeisterei und Molen: **Yachten** liegen
  an den Stegen, **Jetskis** am Jetski-Steg – und weitere Jetskis **am Strand** geparkt.
- Mit **F** einsteigen (Yacht: an Bord gehen und ans Steuer; Jetski: aufsitzen) und mit **W A S D** über
  das Meer fahren. Eigene Wasserphysik mit Auftrieb an mehreren Rumpfpunkten, Wellen, Gleitfahrt,
  Schräglage in Kurven (Jetski), Schaum am Rumpf, Motor- und Gischt-Geräusche und Schiffshorn (**H**).
- Auf offenem Meer **F**: ins Wasser springen; schwimmend mit **F** wieder auf den Jetski/die Yacht.

### Neue Autos
- Vier Typen: **Kleinwagen**, **Sportwagen** (flach, breit, Heckflügel – der schnellste),
  **Pickup-Truck** (hoch, große Räder, Doppelkabine, Ladefläche) und **Familienvan** (hoch, vier
  Türen, Dachreling, Platz für die ganze Familie). Jeder Typ hat eigene Fahrwerte (Beschleunigung,
  Höchstgeschwindigkeit, Gewicht, Lenkung).
- Die Autos stehen in der ganzen Stadt auf Parkplätzen, Einfahrten und im Parkhaus.

### Umfahren: Laternen, Bäume und Palmen
- **Straßenlaternen**, **Bäume** und **Palmen** kann man mit dem Auto **umfahren**: sie kippen
  physikalisch um, das Auto wird nur etwas abgebremst (mit Geräusch). Nach einer Weile stehen sie
  wieder, sobald du weit genug weg bist.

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
  Bord (Sitzplätze am Heck), auf dem Jetski **hinten aufsitzen** (halten sich am Fahrer fest).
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
scripts/ai/sim_brain.gd         KI der nicht gesteuerten Figuren (Alltag, Treffen: folgen, mitfahren)
scripts/restaurant/             Sonnen-Burger: Grundriss, Gebäude, Spiellogik, Gäste, Speisen
scripts/city/                   Stadtplan (city_layout.gd, city_plan.gd), Straßen, Gebäude, Türen, Deko,
                                Strandviertel (coast_buildings.gd, beach_gen.gd), umfahrbare Laternen/Bäume
                                (breakable_props.gd)
scripts/npc/                    Fußgänger, Gehweg-Routen (ped_graph.gd), Badegäste (beach_life.gd)
scripts/vehicle/                Fahrzeuge: vehicle.gd (Sitze, Insassen), car.gd (Fahrphysik, Schaden), Boote (Yacht, Jetski),
                                car_model.gd (Automodell, Türen/Kofferraum, Beulen), car_body_gen.gd (Karosserie-
                                Generator), car_shapes.gd (Formdaten der 5 Typen), car_parts_gen.gd (Felgen, Reifen,
                                Sitze, Tuning-Teile), car_tuning.gd (Teile, Preise, Werte, Spielstand), car_debris.gd,
                                vehicle_manager.gd (Parken, Detailstufen, Auto-App-Lieferung, Kofferraum)
scripts/workshop/workshop.gd    Werkstattgarage (Gebäude, Einrichtung, Rolltor, Einfahrt-Erkennung)
scripts/ui/                     HUD, Hauptmenü, Charakter-Editor, Smartphone, Restaurant-HUD, Karte, Pausemenü,
                                workshop_menu.gd (Werkstatt-Menü)
scripts/world/                  game_world.gd (Spielszene, Figurenwechsel), Tag/Nacht, Navigation, Meer
                                (ocean.gd, ocean_waves.gd), Treffen (meeting.gd)
shaders/                        Himmel, Boden (mit Sand), Stadt, Figuren, Gras, Laub, Wasser, Auto (Lackarten, Schaden),
                                Autoglas, Werkstatt (Ziegel mit Relief, Beton, Rolltor ...)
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
godot --headless --path . --fixed-fps 60 res://tests/ui_flow_test.tscn       # Menü, Editor, Handy, Speichern (34)
godot --headless --path . --fixed-fps 60 res://tests/boat_test.tscn          # Strand, Jetski, Yacht, Schwimmen (22)
godot --headless --path . --fixed-fps 60 res://tests/meeting_test.tscn       # Kontakte, Treffen, Mitfahrer, Auto-App,
                                                                              # Autotypen, Umfahren (38)
godot --headless --path . --fixed-fps 60 res://tests/garage_test.tscn        # Werkstatt, Tuning, Schaden, Reparatur,
                                                                              # Kofferraum, Reifengeräusche (50)
```

Die Tests simulieren echte Tastendrücke – z. B. spielt `restaurant_test` eine komplette Schicht:
Job im Handy annehmen, einstempeln, Bestellung aufnehmen, Burger/Getränk/Pommes/Eis zubereiten,
servieren, Gäste essen und räumen ab, Geld kassieren, ausstempeln. `meeting_test` lädt über die
Kontakte-App zwei Figuren ein, fährt mit ihnen Auto, Jetski und Yacht, ruft das Auto per Auto-App und
fährt eine Laterne und eine Palme um.

`garage_test` fährt mit dem Auto in eine Werkstatt, kauft Motor, Fahrwerk, Reifen, Lack, Felgen, Spoiler,
Neon usw., prüft die Werte, fährt gegen eine Wand (Beulen, abgefallene Teile, Motorrauch), repariert,
öffnet den Kofferraum und prüft, dass normale Kurven nicht mehr quietschen.

Screenshots (brauchen eine Grafikausgabe): `res://tests/garage_shots.tscn -- --out=ORDNER` (Version 0.4),
`res://tests/car_preview.tscn -- --out=ORDNER` (Automodelle im Fotostudio), `res://tests/coast_shots.tscn`
(Version 0.3) und `res://tests/city_shots.tscn`.

### Windows-.exe bauen

- **Automatisch:** GitHub Actions baut bei jedem Push (`.github/workflows/windows-build.yml`).
  Ein Tag wie `v0.4` erzeugt zusätzlich ein GitHub-Release mit ZIP.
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
- **Meer:** ein Wasser-Mesh folgt der Kamera (dichtes Gitter nahe der Küste, grobes aus der Ferne);
  Wellen werden im Shader und identisch in GDScript (`OceanWaves`) berechnet, damit Boote und
  Schwimmer genau auf der sichtbaren Oberfläche liegen. Tiefe und Schaum über die Tiefentextur.
- **Boote:** RigidBody mit Auftrieb an 8–12 Rumpfpunkten, Längs-/Querwiderstand (Kiel), Schub am Heck,
  Gierraten-Regelung zum Lenken und Aufricht-Momenten; ohne Fahrer hält eine Feder das Boot an
  seinem Liegeplatz.
- **Umfahren:** Laternen/Bäume sind Teil statischer Körper und MultiMeshes. Ein Formtest vor dem
  Aufprall erkennt den Treffer, schaltet die Kollisionsform ab und ersetzt das Objekt durch eine
  fallende Kopie – das Auto kracht also nicht frontal gegen ein festes Hindernis.
- **Detailstufen:** Gebäude- und Gelände-Chunks bekommen beim Laden automatisch LOD-Stufen, Badegäste
  und Fußgänger ebenfalls; Innenräume, Details, Bäume und Deko haben Sichtweiten.
- **Automodelle (v0.4):** Die Karosserie ist ein Loft aus Querschnitten (Unterbau + Kabine). Jedes
  Viereck wird einem Teil zugeordnet (Karosserie, Türen, Haube, Kofferraum, Stoßstangen, Glas); Teile
  bekommen eine Innenseite und Kanten (Materialstärke). Meshes werden je Typ/Variante einmal erzeugt und
  geteilt; jedes Auto hat ein eigenes Material (Lack, Licht, Schaden als Shader-Parameter).
- **Beulen:** Beim Aufprall werden die Vertices der betroffenen Teile in einer Kopie des Meshes zur
  Wagenmitte hin verschoben (weicher Abfall, leichtes Knittern) und die Normalen neu berechnet. Kratzer,
  abgeplatzter Lack und Schmutz kommen aus dem Shader (Schaden je Zone). Abfallende Teile werden zu
  Physik-Trümmern; die Reparatur stellt die Original-Meshes wieder her.
- **Werte/Tuning:** `CarTuning.physics()` rechnet aus Typ, Teilen und Schaden die Fahrwerte; die
  angezeigte Beschleunigung kommt aus einer kleinen Längsdynamik-Simulation (0–100 km/h).
- Physik: Jolt Physics, 60 Hz mit Physik-Interpolation. Renderer: Forward+ (Windows: Direct3D 12).

## Lizenzen

- Schrift **Nunito** – SIL Open Font License 1.1, siehe `assets/fonts/Nunito-OFL.txt`.
