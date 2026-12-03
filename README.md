# Amt & Ordnung

Bürokratie-Satire als Kartenspiel. Dasselbe Deck in zwei Formen:

- **3D-Spiel** (Godot 4) — First-Person am Kellertisch, allein gegen drei Bots oder mit bis
  zu drei Freunden übers Netz. Komplett spielbar.
- **Druckdeck** (PDF) — 65 Karten zum Papier-Testen, 8 Seiten A4.

![Kellertisch](out/game/kellertisch.png)

---

## 3D-Spiel

### Starten

```powershell
godot --path .          # oder: Ordner in Godot 4.7 öffnen, F5
```

Beim ersten Start importiert Godot die Assets (einmalig ~30 s). Dann erscheint das Menü:
**Allein gegen 3 Bots**, **Tisch eröffnen** oder **Beitreten** (siehe *Mit Freunden spielen*).

### Steuerung

| Eingabe | Wirkung |
|---|---|
| **Klick auf Aktionskarte** | ausspielen (Amtshilfe fragt nach dem Ziel) |
| **Klick auf Dokumente** | auswählen; 2, 3 oder 5 gleiche → Dialog „Paar / Drilling / Volle Akte spielen" |
| **Klick auf Ziehstapel** oder **Leertaste** | Karte ziehen — beendet den Zug |
| **Klick auf Mitspieler oder Namensschild** | Ziel wählen (Schilder der möglichen Ziele pulsieren rot) |
| **F** oder Klick auf „Formfehler!" | im Reaktionsfenster (3,5 s) eine Aktion annullieren |
| **Rechte Maustaste halten + bewegen** | umsehen (auch Pfeiltasten / Q E) |
| **R** | neue Partie (im Netz nur der Host) |
| **M** | zurück ins Menü (im Netz: Tisch verlassen bzw. schließen) |
| **Esc** | beenden |

Die Maus bleibt sichtbar, damit die Karten ansteuerbar sind. Deshalb ist das Umsehen an
die rechte Maustaste gebunden — ein versteckter Zeiger und Karten-Hover schließen sich
technisch aus.

### Eine Partie

Vier Plätze im Uhrzeigersinn: **du**, links **Pfennig** (Brille, vorsichtig), gegenüber
**Krause** (Hut, ausgewogen), rechts **Brandl** (riskant). Du beginnst. Regeln: GDD § 4.

![Partie am Kellertisch](out/game/partie.png)

Oben steht, wer dran ist (bei Fristverlängerung mit Zahl der offenen Züge), links oben
Stapelgröße, Bescheide im Stapel und Ablage, links unten das Protokoll. Die Namensschilder
zeigen die Kartenzahl, gelb = am Zug. Nicht spielbare Handkarten sind abgedunkelt
(Widerspruch wirkt automatisch, Formfehler nur als Reaktion).

### Mit Freunden spielen

Bis zu vier Leute an einem Tisch, jeder am eigenen Rechner. Einer eröffnet den Tisch
(Host), die anderen treten bei. Leere Plätze füllen Bots — abschaltbar, dann spielen nur
Menschen (2–4).

![Netzpartie aus Sicht eines Mitspielers](out/game/netzpartie.png)

1. **Alle brauchen denselben Stand** dieses Projekts (gleicher Commit). Ein abweichender
   Stand mit anderem Nachrichtenformat wird beim Beitreten abgewiesen.
2. **Host:** Menü → *Tisch eröffnen*. Die Lobby zeigt die Adressen, die du weitergibst
   (mit *Kopieren*). Windows fragt beim ersten Mal nach der Firewall → **Zugriff zulassen**.
3. **Freunde:** Namen eintragen, Adresse des Hosts eintragen, *Beitreten*.
4. **Host:** *Partie starten*. Nach der Partie: *Neue Partie* oder *Zur Lobby* (nur dort
   können neue Leute dazukommen).

Jeder sieht sich selbst unten und die anderen im Uhrzeigersinn. Die Namensschilder
zeigen die echten Namen; der Host sitzt als Figur in Blau am Tisch.

**Welche Adresse?** Spiel läuft über UDP-Port **24642**.

| Situation | So klappt es |
|---|---|
| gleiches WLAN / LAN | Adresse unter *Heimnetz* (z. B. `192.168.178.23`) |
| übers Internet, Router mit UPnP | Die Lobby fragt den Router automatisch nach einer Portfreigabe und zeigt unter *Internet* die öffentliche IP. Wird beim Schließen des Tisches wieder entfernt |
| übers Internet ohne UPnP | im Router UDP-Port 24642 auf den Host-Rechner weiterleiten, dann die öffentliche IP des Hosts nehmen |
| Anschluss ohne eigene IPv4 (DS-Lite/CGNAT, die Lobby sagt es) oder nichts davon klappt | **[Tailscale](https://tailscale.com)** — alle installieren und melden sich im selben Tailnet an; dann die Adresse unter *Tailscale* (`100.x.y.z`). Am zuverlässigsten, kein Router-Gefummel |
| alle haben IPv6 | Adresse unter *IPv6*, sofern der Router des Hosts eingehende Verbindungen erlaubt |

Anderer Port: `godot --path . -- --host --port=25000`, Freunde geben dann `adresse:25000`
ein (IPv6: `[adresse]:25000`).

**Wenn jemand rausfliegt:** Ein Bot übernimmt seinen Platz und kennt dieselben Karten;
die Partie läuft weiter. Bricht der Host weg, landen alle mit einer Meldung im Menü.

**Wer kennt was?** Der Host führt die Partie: Er mischt, wendet die Regeln an und steuert
die Bots. Jeder Mitspieler bekommt nur, was er am echten Tisch sähe — seine Hand, die
Kartenzahlen der anderen, die Ablage, gezogene Bescheide. Fremde Handkarten, die
Deckreihenfolge und wohin jemand einen Bescheid zurücklegt, verlassen den Host nie. Der
Host-Rechner selbst kennt technisch alles; für eine Freundesrunde reicht das.

**Für Mitspieler ohne Godot:** fertige Windows-ZIP unter *Releases* auf GitHub
(entpacken, `AmtUndOrdnung.exe` starten, Hinweise in `LIESMICH.txt`). Neu bauen:

```powershell
powershell -ExecutionPolicy Bypass -File tools/release/build_windows.ps1 -Version 0.4
# -> build/Amt-und-Ordnung-v0.4-Windows.zip (braucht die Godot-Export-Vorlagen 4.7.2)
```

Schneller testen ohne Menü:

```powershell
godot --path . -- --host --name=Kim
godot --path . -- --join=192.168.178.23 --name=Anna
```

### Was schon steht

| | |
|---|---|
| Regeln | vollständig nach GDD § 4: alle 14 Kartentypen, Formfehler-Kette (Parität entscheidet), Fristverlängerung stapelt, Kombos 2/3/5, Nachmischen der Ablage, Ausscheiden, Sieg (`src/rules/`) |
| Bots | merken sich gesehene Deckpositionen (Akteneinsicht, eigenes Zurücklegen), weichen bei Gefahr aus, klauen gezielt Widersprüche, kontern mit Formfehler nur, wenn es ihnen nützt (`bot_brain.gd`) |
| Tisch | Ziehstapel wächst und schrumpft mit, Ablage zeigt die obersten Karten offen; Karten fliegen zwischen Händen und Stapeln. Ein gezogener Bescheid erscheint groß vor dir |
| Hand | beliebig viele Karten, ruht tief und hebt sich unter der Maus; Auswahl für Kombos |
| Gegner | 3 Figuren aus Ellipsoiden und Kapseln mit Gesicht und Händen am Kartenfächer (Kartenzahl live). Atmen, Blinzeln, Blickwechsel; schauen zum Stapel, wenn sie ziehen, und zum Opfer eines Angriffs. Ausgeschiedene sacken zusammen (`bot_rig.gd`) |
| Oberfläche | Comic-HUD in Bangers/Comic Neue: Banner, Status, Protokoll, Dialoge mit Countdown, Stempel (FORMFEHLER!, AUFLAGENBESCHEID!, RAUS!); Menü und Lobby im selben Stil |
| Netz | bis 4 Plätze über ENet/UDP, Host führt die Partie, Clients sehen nur ihre eigene Sicht; alle warten auf die langsamste Animation, damit niemand vorauseilt; Abbruch → Bot übernimmt; UPnP-Portfreigabe (`src/net/`) |
| Raum | Keller mit prozeduralen Oberflächen (Estrich, Kalkputz, Ölfarbe-Sockel, Holzmaserung), Kellerfenster, Rohre, Lampe, Regal, Aktenschrank, Tür, Uhr, Kalender |
| Licht | warme Hängelampe, Funzel, kühles Fensterlicht; SDFGI, Volumennebel, SSAO/SSIL, AgX, Staubpartikel, DOF |

### Tests und Debug-Modi

```powershell
# Regel-Tests + 2000 simulierte Bot-Partien (2–5 Spieler) + 400 Netzpartien über die
# Client-Sicht (prüft, dass keine verdeckte Karte durchsickert), ~1 min
godot --headless --path . --script res://tests/run_tests.gd

# echte Netzpartie: Host und zwei Clients auf diesem Rechner, ohne Fenster, ~1–2 min
# (-Klicks: zufällige Klicks auf den Menschen-Plätzen statt Bots)
powershell -ExecutionPolicy Bypass -File tests/net_smoke.ps1 -Klicks

# komplette Partie im Zeitraffer, Bots auf allen Plätzen
godot --headless --path . -- --smoke --seed=5

# dasselbe, dein Platz wird über zufällige Klicks gespielt (Dialoge, Zielwahl, Kombos)
godot --headless --path . -- --smoke --human-sim --seed=12

# zuschauen: ein Bot spielt deinen Platz, doppelte Geschwindigkeit
godot --path . -- --autoplay --speed=2

# prüft, ob der Maus-Raycast alle Handkarten trifft
godot --path . --resolution 1600x900 -- --selftest
```

Erwartung: `ALLE TESTS GRÜN`, `Smoke-Test: OK` (Exit-Code 0), `NETZTEST: OK`,
`Hover-Test: 5 von 5 Karten korrekt getroffen`. Die Simulation prüft nach jedem Ereignis, dass keine Karte verschwindet
oder doppelt auftaucht, und dass jeder Kartentyp und jede Kombo mindestens einmal vorkommt.

Screenshots ohne Maus — zu einem festen Zeitpunkt oder bei einem Spielereignis:

```powershell
godot --path . --resolution 1600x900 -- --screenshot --hud --hover=1 --out=res://out/game/shot.png

godot --path . --resolution 1600x900 -- --screenshot --hud --autoplay --speed=3 --seed=5 `
      --shot-on=bescheid --shot-delay=0.45 --out=res://out/game/bescheid.png
```

`--shot-on=TYP[:ART[:SPIELER]]` nimmt Ereignisse aus `match_runner.gd`, z. B. `win`,
`formfehler`, `play:akteneinsicht:0`. Weitere Schalter: `--seed=N`, `--speed=X`,
`--frames=N`, `--yaw=`, `--pitch=`, `--sim-delay=S`. Debug-Modi starten ohne Menü allein;
mit `--host` / `--join=ADRESSE` laufen sie als Netzpartie (`--wait-players=K` startet die
Partie, sobald K Mitspieler da sind; `--no-upnp` lässt den Router in Ruhe), `--menu`
zeigt trotzdem das Menü.

### Aufbau

```
project.godot              Godot-Projekt (Forward+, 1600 × 900)
scenes/main.tscn           Einstiegsszene, nur ein Node3D mit Skript
src/main.gd                Aufbau, Menü, Partie starten (allein/Host/Client), Eingabe, Debug-Modi
src/rules/rules.gd         Regelwerk: Deck, Hände, Operationen, Invarianten (keine Grafik)
src/rules/match_runner.gd  Spielablauf: Züge, Reaktionskette, Ziehen, Ausscheiden, Sieg
src/rules/bot_brain.gd     Entscheidungen der Bots
src/human_player.gd        dieselbe Schnittstelle wie der Bot, wartet auf Klicks/Tasten
src/game_view.gd           macht aus Ereignissen Animation, Protokoll, Stempel, Schilder
src/table.gd               Ziehstapel, Ablage, aufgedeckter Bescheid, Kartenflüge
src/hud.gd                 Comic-Oberfläche (Banner, Status, Protokoll, Dialog, Stempel)
src/hand.gd                Kartenfächer, Hover-Raycast, Auswahl
src/card_info.gd           Kartennamen und Texturen aus data/cards.json
src/room.gd                Keller, Möbel, Tisch, Staub
src/bot.gd                 Gegnerfigur aus Ellipsoiden und Kapseln
src/bot_rig.gd             Atmen, Blinzeln, Blick, Kartenfächer, Ausscheiden
src/scene_kit.gd           Baukasten (Meshes, Haut/Stoff/Holz/Putz-Materialien, Licht, Stuhl)
src/net/net.gd             Autoload „Net“: ENet-Verbindung, Lobby, Nachrichten, UPnP
src/net/perspective.gd     Sicht eines Platzes: Indizes drehen, Geheimes entfernen
src/net/host_session.gd    Host: verteilt Ereignisse, wartet auf alle, stellt Fragen
src/net/remote_player.gd   Host: Mitspieler am anderen Rechner (Bot-Ersatz bei Abbruch)
src/net/client_session.gd  Client: arbeitet Ereignisse und Fragen des Hosts ab
src/net/mirror_rules.gd    Client: Partie aus eigener Sicht, fremde Karten als Platzhalter
src/net/lobby_ui.gd        Menü und Lobby
tests/run_tests.gd         Regel-Tests und Massensimulation (auch über die Client-Sicht)
tests/net_smoke.ps1        echte Netzpartie mit drei Prozessen
assets/faces/*.png         Kartenvorderseiten + Rückseite als Texturen (714 × 999 px)
assets/fonts/              Bangers, Comic Neue (OFL) für das HUD
```

Regeln und Darstellung sind getrennt: `match_runner` fragt Entscheidungen bei
`bot_brain` oder `human_player` an und wartet mit `await presenter.show(ev)` auf die
Animation. In den Tests antworten beide sofort, im Spiel warten sie auf Eingabe und Tweens.

Im Netz bleibt das so: Auf dem Host steht `host_session` an der Stelle des Präsentators
und `remote_player` an der Stelle eines Spielers. Auf dem Client laufen dieselbe
`game_view` und derselbe `human_player`, nur auf `mirror_rules` statt auf den echten
Regeln — sie merken nicht, dass sie im Netz spielen.

Alles Geometrische wird im Code gebaut — es gibt keine Modell-Dateien. Das ist Absicht:
so bleibt der Prototyp ohne 3D-Modellierung änderbar.

### Kartenoberflächen neu rendern

Die Texturen entstehen aus derselben HTML-Vorlage wie das Druck-PDF, damit Spiel und
Papierdeck identisch aussehen:

```powershell
python tools/build-cards/faces.py
godot --headless --path . --import    # sonst zeigt das Spiel die alten Texturen
```

Ändert man `data/cards.json` oder `style.css`, danach **beides** neu bauen: `faces.py`
für das Spiel, `build.py` für das PDF.

---

## Druckdeck

| Datei | Zweck |
|---|---|
| `out/amt-und-ordnung-karten.pdf` | **Druckvorlage**, 8 Seiten A4 |
| `out/preview-sheet1.png` | Bildschirmvorschau Seite 1 |
| `out/preview-detail.png` | Nahaufnahme von 3 Karten |
| `build/cards.html` | HTML-Quelle (im Browser ansehbar) |

### Drucken

1. PDF auf **A4, 100 % Skalierung** drucken (nicht „an Seite anpassen").
2. **250–300 g/m²** Karton.
3. An den Kartenkanten schneiden: 63 × 88 mm (Standard-TCG-Format).
4. In **63,5 × 88,9 mm Sleeves** stecken — dann sind die Karten gemischt und fühlen sich echt an.

### Karten ändern

Alles Inhaltliche steht in `data/cards.json` — Text, Anzahl, Farbe, Icon:

```json
{
  "id": "widerspruch",
  "name": "Widerspruch",
  "category": "rettung",
  "copies": 6,
  "icon": "schild",
  "effect": "Entschärfe einen Auflagenbescheid. …",
  "flavor": "Frist: ein Monat. Sie haben vier Sekunden.",
  "art": "widerspruch"
}
```

### Grafik

Die 14 Illustrationen liegen als PNG in `art/`. Der Builder skaliert sie beim Einbau auf
1100 px Breite und bettet sie als JPEG ein — sonst würde das PDF durch die 65-fache
Verwendung explodieren.

**Bildaufbereitung** (`tools/build-cards/comic_fx.py`): Die Originale bleiben unverändert.
Liegt ein Motiv als Hochformat-Panel auf leerem Rand, schneidet der Builder es aus und
setzt es mit Tuscherahmen auf einen Raster-Hintergrund in der Kartenfarbe. Für Bilder
ohne Comic-Look gibt es zusätzlich `python tools/build-cards/build.py --comic-fx`
(Tusche verdicken, Palette, Rasterpunkte). Die aktuellen Illustrationen brauchen das nicht.
Lautmalerei („ZACK!“) steht als Feld `sfx` in `cards.json` und wird als
echte Schrift gesetzt, nicht ins Bild gemalt.

Schriften: *Bangers* (Titel, SFX) und *Comic Neue* (Text), beide SIL Open Font License,
liegen in `tools/build-cards/fonts/` und werden eingebettet.

Ersetzen ohne Codeänderung: `art/<id>.png` austauschen (oder `.jpg` / `.webp` daneben
legen). Die SVGs sind nur Fallback, falls ein Bild fehlt.

- Format: 16:9, mindestens 900 px breit
- Der Bildausschnitt wird mittig auf 57 × 40 mm beschnitten (`background-size: cover`)
- IDs stehen im Feld `art` in `cards.json`
- Bild-Briefing: `art/PROMPTS.md`

---

## Struktur

```
amt-und-ordnung/
├── project.godot            Godot-Projekt
├── scenes/ src/             erscheint oben
├── assets/faces/            Karten-Texturen für das 3D-Spiel
├── data/cards.json          Karteninhalte (Quelle für Spiel und Druck)
├── art/                     Illustrationen (vom 3D-Spiel ignoriert, .gdignore)
├── tools/build-cards/
│   ├── art_gen.py           erzeugt die 14 SVG-Platzhalter + Icons
│   ├── style.css            Kartenlayout (63 × 88 mm)
│   ├── build.py             JSON → HTML → PDF
│   ├── faces.py             JSON → PNG-Texturen für das Spiel
│   └── preview.py           PNG-Vorschauen
├── build/cards.html         generiert
├── out/                     PDF, Vorschauen, Spiel-Screenshots
└── docs/GDD.md              Game Design Document
```

## Layout der Karte

| Zone | Höhe | Inhalt |
|---|---|---|
| Kopf | 10 mm | Symbol (7 mm) oben links, Formularzeile, Kartentitel |
| Artwork | 40 mm | Comic-Illustration, Kategorie-Stempel unten rechts |
| Wirkung | flexibel | Effekttext im Formularfeld |
| Flavor | ~5 mm | kursiver Begleittext |
| Fußzeile | 4,5 mm | Kartennummer, Anzahl im Deck |

## Voraussetzungen

- **Godot 4.7** für das 3D-Spiel (Mitspieler können stattdessen die Windows-ZIP nehmen)
- Python 3.10+ für Druckvorlage und Karten-Texturen
- `playwright` (`pip install playwright`) — nutzt das installierte Chrome, kein Browser-Download
- `pillow` und `numpy` (`pip install pillow numpy`) — verkleinern die Illustrationen und erzeugen den Comic-Look
