<img src="assets/icon.svg" width="64" height="64" alt="">

# Healy

Ein Heiler-Addon für **WoW: Forever 1.60.1**, Interface-Version **16001**, für **Druiden, Paladine, Priester und Schamanen**. Healy zeigt eigene Gruppen- und Raidfenster mit einer breiten Namenszeile, Lebens- und Ressourcenbalken sowie Buffs und Klassenhinweisen.

**Stand: 0.6.1, mit korrigierter Heilungsvorhersage.** Die WoW-Konsole zeigte einen ständig wiederholten Vergleich geheimer maximaler Lebenspunkte in der älteren `CompactUnitFrame_UpdateHealPrediction`-Routine. Healy verwendet nun eigene Aktualisierungen pro Karte und übergibt Heilungs-/Schildwerte vom nativen Heilungsrechner direkt an Statusbalken. Die alten Blizzard-UpdateAll-/Prediction-Pfade werden auf den Healy-Karten nicht mehr aufgerufen. Logik und Zustandswechsel werden automatisiert geprüft; ein erneuter Test dieser Korrektur im laufenden Client steht noch aus.

## Funktionen

- **Eigene Gruppen- und Raidfenster:** Die Gruppenansicht enthält dich selbst und bis zu vier weitere Mitglieder; allein bleibt deine eigene Karte sichtbar. In einem Raid wechselt Healy automatisch zur Raidansicht mit bis zu 40 Mitgliedern.
- **Klare Karten:** Namen haben eine eigene Zeile bei gleicher Schriftgröße. Darunter liegen Lebens- und Ressourcenbalken; „Tot“, „Offline“ und die optionale Prozentanzeige stehen im Lebensbalken. Rollen- und Bereitschaftssymbole verwenden die native Anzeige. Gruppen- und Raidkarten sind standardmäßig 200 × 64 Pixel groß.
- **Aktive Buffs auch im Kampf:** Native `CustomAuraContainer` zeichnen hilfreiche Auren aller Klassen mit Restzeiten und Stapeln, ohne dass Healy geheime Auradaten auswertet. Die einzeilige Auswahl passt sich der Kartenbreite an; rechts bleibt Platz für eigene Fehlhinweise. Weitere Buffs werden bei Platzmangel nicht angezeigt.
- **Eigene HoTs und Schutzzauber:** Feste Plätze links im Lebensbalken zeigen Verjüngung/Nachwachsen beim Druiden, Erneuerung/Machtwort: Schild beim Priester, Springflut beim Schamanen und Schutzsegen/Freiheitssegen beim Paladin. Native Symbole und Countdowns aktualisieren sich auch im Kampf; Debuffs stehen getrennt rechts.
- **HoT-Heilprognose:** Ein türkisfarbener Streifen schätzt die verbleibende eigene Heilung durch Verjüngung, Nachwachsen, Erneuerung oder Springflut. Direkte Heilanteile von Nachwachsen und Springflut werden dabei nicht nochmals als HoT gezählt. Der Streifen beginnt am aktuellen Lebensstand und endet spätestens am Balkenrand. Vom Client gemeldete eingehende Heilungen aller vier Klassen bleiben separat grün. Die Schätzung verwendet lesbare deutsche/englische Zauberbeschreibungen beziehungsweise eigene Aura-Tooltips und bestätigte eigene Zauber. Nicht lesbare oder mehrdeutige Daten erzeugen keinen Prognosewert. Als Kampf-Workaround bleiben die zuvor bestätigte Gruppenzuordnung und gelernte HoT-Werte zwischengespeichert. Vorübergehend nicht lesbare Lebens-/Verbindungszustände und Zauberlisten-Updates löschen die laufende Schätzung nicht; bestätigte eigene Zauber erneuern sie. Lesbare Zauberbeschreibungen werden auch im Kampf nachgeladen. Trifft der Text erst nach dem bestätigten Cast ein, gilt weiterhin dessen ursprünglicher Anwendungszeitpunkt. Nachgeladene Spielernamen aktualisieren die Zielzuordnung auch im Kampf. Ein tatsächliches Gruppenupdate erzwingt weiterhin eine neue lesbare Zuordnung. Ein im Kampf entfernter HoT kann bis zum erwarteten Ablauf weiter in die Schätzung eingehen; nach Kampfende wird mit den tatsächlichen Auren abgeglichen und bei Bedarf neu gelernt. Ohne lesbar bestätigtes Zauberziel kann auch der Workaround keine neue zielbezogene Prognose erzeugen. Schilde und Totemauslösungen werden nicht als berechenbare HoT-Restheilung behandelt; Paladine nutzen die native Anzeige eingehender Heilung.
- **Gelernte Heilschwellen:** Für Heilzauber auf deinen Aktionsleisten lernt Healy die durchschnittliche Heilung je Anwendung aus eigenen, zuordenbaren Heilereignissen. Kritische Heilung und Overheal zählen mit; verschiedene Zauberränge bleiben getrennt. Eine goldene Linie mit Zaubersymbol markiert **maximales Leben minus durchschnittliche Heilung**. Liegt das aktuelle Leben links davon, ist mindestens diese durchschnittliche Heilmenge frei. Beispiel: Bei 1.000 maximalem Leben und 300 durchschnittlicher Heilung steht die Markierung bei 700 Leben. Duplikate auf mehreren Leisten erscheinen einmal; Makros werden berücksichtigt, wenn der Client ihren Zauber auflösen kann. Schilde, Wiederbelebungen und nicht zuordenbare Auslösungen erzeugen keine Heilmarkierung.
- **Druidenbuffs:** Orange Symbole mit **!** erinnern an fehlendes Mal / Gabe der Wildnis und Dornen. Gabe erfüllt dieselbe Prüfung wie Mal. Dornen wird standardmäßig nur bei zugewiesenen Tanks geprüft.
- **Priesterbuffs:** Fehlende Seelenstärke, Göttlicher Wille und Schattenschutz erhalten eigene Hinweise. Die jeweiligen Gebete erfüllen dieselbe Prüfung wie Einzelbuffs.
- **Paladinsegen:** Die Konfiguration wählt Macht, Weisheit, Könige oder Automatisch. Automatisch erwartet Weisheit bei Mana-Nutzern und Macht bei anderen; gelerntes Könige dient als Alternative. Pro Mitglied wird höchstens ein fehlender Segen angemahnt. Große Segen erfüllen dieselbe Prüfung wie Einzelbuffs. Entfernte Segen werden nicht angeboten.
- **Nur eigene, gelernte Buffs erinnern:** Druiden erhalten keine Priester- oder Paladin-Fehlwarnungen. Für Schamanen wird keine dauerhafte Totempflicht angenommen; aktive Totemeffekte erscheinen in der nativen Buffreihe, soweit der Client sie als hilfreiche Auren führt.
- **Auslaufende Buffs:** Native Restzeittexte wechseln auch im Kampf bei Unterschreiten des Vorlaufs auf Gelb. Der Vorlauf ist von 10 bis 300 Sekunden einstellbar; Standard sind 60 Sekunden. Healy liest die geheimen Restzeiten dabei nicht selbst aus.
- **Verschiebbare Fenster:** Ziehe außerhalb des Kampfes die Kopfzeile **Healy · Gruppe** beziehungsweise **Healy · Raid**. Beide Positionen werden getrennt gespeichert.
- Ein Einstellungsmenü unter **Esc → Optionen → AddOns → Healy** steuert die Anzeigen.
- Einstellungen werden accountweit in `HealyDB` gespeichert.

Die eigene Prüfung auf **fehlende** Klassenbuffs läuft außerhalb des Kampfes und berücksichtigt nur gelernte Zauber der gespielten Klasse. Nicht sichtbare, tote oder getrennte Mitglieder sowie gesperrte oder geheime Auradaten gelten als **unbekannt**. Daraus entsteht kein Hinweis auf einen fehlenden Buff. Beim Wechsel zu eingeschränkten Daten werden nur diese eigenen Warnsymbole entfernt; native Buffs, HoTs und Restzeiten laufen weiter.

Während Healy aktiv ist, werden die bisherigen Blizzard-Gruppen- und Raidfenster samt ihren Klickflächen ausgeblendet. Spieler- und Zielfenster bleiben erhalten. Healy verwendet native geschützte Einheitenknöpfe und Heilungsvorhersage; Buff- und Debuffsymbole fangen keine Mausklicks ab. Zauber löst du weiterhin selbst per Taste oder konfiguriertem Klickzaubern aus.

## Installation

1. WoW vollständig beenden.
2. Den Ordner **`Healy`** aus diesem Projekt in den AddOns-Ordner des Forever-Clients kopieren:

   ```text
   World of Warcraft/
     _forever_/
       Interface/
         AddOns/
           Healy/
             Healy.toc
             Spells.lua
             Buffs.lua
             NativeAuras.lua
             HealPrediction.lua
             HealStats.lua
             HealMarkers.lua
             NativeFrames.lua
             IncomingHeals.lua
             UnitUpdates.lua
             Frames.lua
             Settings.lua
             Core.lua
   ```

3. WoW starten und in der AddOn-Liste **Healy** aktivieren.
4. Mit einer der vier Heilerklassen **Esc → Optionen → AddOns → Healy** öffnen und die gewünschten Anzeigen einstellen.

Es werden keine weiteren Addons benötigt. Kopiere den Addon-Ordner so, dass `Healy.toc` direkt unter `AddOns/Healy/` liegt. Ein zusätzlicher Projektordner dazwischen verhindert das Laden.

Die verknüpfte Entwicklungsinstallation verwendet direkt die Dateien dieses Projekts. Nach dem Wechsel auf **0.6.1** WoW einmal vollständig neu starten; spätere Codeänderungen lassen sich mit `/reload` laden. Bei einer kopierten Installation zuerst die Dateien im Addon-Ordner aktualisieren.

## Einstellungen

Öffne **Esc → Optionen → AddOns → Healy**. Als Abkürzung öffnet **`/healy`** dasselbe Menü; für die Konfiguration sind keine Chatbefehle nötig.

| Einstellung | Wirkung |
| --- | --- |
| **Healy aktivieren** | Erweiterung ein- oder ausschalten |
| **Lebenspunkte in Prozent** | Zusätzliche Lebenspunkteanzeige ein- oder ausschalten |
| **HoT-Heilung im Lebensbalken** | Türkise Schätzung der eigenen verbleibenden HoT-Heilung ein- oder ausschalten |
| **Heilschwellen der Aktionsleiste** | Gelernte durchschnittliche Heilung als Zaubermarkierung im Lebensbalken anzeigen; standardmäßig an |
| **Buffs und Buffhinweise anzeigen** | Aktive Buffs und Hinweise auf fehlende Klassenbuffs ein- oder ausschalten |
| **Gewünschter Paladinsegen** | Beim Paladin genau eine gewünschte Segenfamilie oder Automatisch/Aus wählen |
| **Auslaufende Buffs anzeigen** | Native Restzeittexte bei bald auslaufenden Buffs gelb färben, auch im Kampf |
| **Buffwarnung vor Ablauf** | Vorlauf von 10 bis 300 Sekunden in 10-Sekunden-Schritten wählen; Standard 60 Sekunden |
| **Breite der Gruppen-/Raidfenster** | Kartenbreite von 140 bis 320 Pixel in 10-Pixel-Schritten wählen; Standard 200 Pixel |
| **Höhe der Gruppen-/Raidfenster** | Kartenhöhe von 60 bis 100 Pixel in 4-Pixel-Schritten wählen; Standard 64 Pixel |
| **Dornen → Aus** | Keine Hinweise auf fehlende Dornen |
| **Dornen → Nur Tanks** | Dornen nur für Mitglieder mit zugewiesener Tankrolle prüfen; Standard |
| **Dornen → Alle Gruppenmitglieder** | Dornen für alle Mitglieder prüfen |

Änderungen bleiben nach `/reload` und einem Neustart accountweit gespeichert. Breite und Höhe gelten gemeinsam für Gruppen- und Raidkarten. Geschützte Layoutänderungen, Aktivierung und Änderungen an nativen Aura-Einstellungen werden bei Kampf oder gesperrten Auren zurückgestellt. Die laufende native Anzeige bleibt erhalten; die HoT-Prognose lässt sich sofort ausschalten.

Ist Healy ausgeschaltet, sind die untergeordneten Einstellungen deaktiviert. Klasseneigene Erinnerungsoptionen erscheinen nur bei der passenden Klasse: Dornen beim Druiden, Segen beim Paladin. Die Buffanzeige steuert diese Optionen und die Ablaufwarnungen. Der Vorlaufregler wird nur bei eingeschalteten Ablaufwarnungen bedienbar. Der HoT-Prognoseschalter ist beim Paladin deaktiviert; native eingehende Heilungen bleiben sichtbar.

Wenn eure Gruppe keine Tankrollen zuweist, wähle bei **Dornen** die Option **Alle Gruppenmitglieder**. Die Auswahl steuert die Erinnerungen; bereits aktive Dornen bleibt unabhängig davon in der nativen Buffzeile sichtbar.

Beim Ausschalten von Healy und im Blizzard-Bearbeitungsmodus verschwinden die Healy-Fenster und die ursprünglichen Blizzard-Gruppen- und Raidfenster kehren zurück. Nach dem Verlassen des Bearbeitungsmodus zeigt ein aktiviertes Healy wieder seine eigenen Fenster. Andere Klassen behalten die Blizzard-Anzeige.

Die bisherigen Konfigurationsbefehle bleiben aus Kompatibilitätsgründen verfügbar. **`/healy status`** zeigt weiterhin Einstellungen, Clientversion und die Zahl der erkannten Fenster an.

Die Heilschwellen werden pro Charakter in `HealyDB.healSamples` gespeichert und nach Ausrüstungs- oder Talentwechsel neu gelernt. Direkte und kanalisierte Heilungen werden nach fünf Sekunden ohne weiteres Heilereignis oder beim nächsten gleichen Cast abgeschlossen. Bei bekannten HoTs werden direkter Anteil und Ticks bis zum Entfernen beziehungsweise erneuten Wirken auf dasselbe Ziel summiert; frühes Erneuern verringert entsprechend die tatsächlich gemessene Heilung. Gruppenheilungen zählen je getroffenem Ziel, damit ihre gesamte Gruppenheilung nicht als Einzelziel-Heal angezeigt wird. Ohne abgeschlossene Messung gibt es keine Markierung. Aktionsleistenänderungen werden außerhalb des Kampfes eingelesen.

Das Lernen benötigt zugängliche Combat-Log-Ereignisse. Sperrt der Forever-Client diese APIs oder einzelne Werte, verwirft Healy laufende unvollständige Messungen und verwendet nur bereits gespeicherte Durchschnittswerte. Es gibt keinen Ersatz durch erfundene Messwerte; das Verhalten der öffentlichen Combat-Log-Anbindung muss noch im laufenden Client geprüft werden. Die Markierungen skalieren über native Balken auch bei geheimen maximalen Lebenspunkten und bleiben eine Orientierung: Krits, Zielmodifikatoren und bereits eingehende Heilung können die passende Heilmenge verändern.

## Heilen und Buffen per Mouseover

Diese optionalen Makros für den deutschen Client wirken den jeweiligen Zauber auf ein lebendes, freundliches Mitglied unter dem Mauszeiger. Lege sie auf eine Aktionsleiste und belege sie mit einer Taste. Die Zaubernamen müssen zu deinem Zauberbuch und deiner Clientsprache passen.

**Verjüngung**

```text
#showtooltip Verjüngung
/cast [@mouseover,help,nodead] Verjüngung
```

**Nachwachsen**

```text
#showtooltip Nachwachsen
/cast [@mouseover,help,nodead] Nachwachsen
```

**Mal der Wildnis**

```text
#showtooltip Mal der Wildnis
/cast [@mouseover,help,nodead] Mal der Wildnis
```

Alternativ kannst du Blizzards Klickzaubern verwenden. Die Auslösung bleibt jeweils ein bewusster Tastendruck oder Mausklick.

## Entwicklung und Tests

Der Addon-Code verwendet Lua 5.1. Für die Tests ohne WoW-Client werden Python 3 und [Lupa](https://pypi.org/project/lupa/) mit dessen Lua-5.1-Laufzeit benötigt:

```sh
python3 -m pip install lupa
python3 tests/run.py
```

Die Tests verwenden nachgebildete WoW-APIs. Sie ersetzen keinen Test im Spiel, insbesondere keine Prüfung auf geschützte Aktionen oder visuelle Überschneidungen.

### Prüfung im Forever-Client

- Das Menü über **Esc → Optionen → AddOns → Healy** und über `/healy` öffnen. Alle Schalter, Dornenoptionen und die drei Regler ändern und die unmittelbare Wirkung an Gruppen- und Raidkarten prüfen.
- Healy ausschalten: Unteroptionen müssen deaktiviert sein. Buffanzeige ausschalten: Dornenauswahl und Ablaufwarnungen müssen deaktiviert sein. Ablaufwarnungen ausschalten: Vorlaufregler muss deaktiviert sein. Die gespeicherten Unteroptionen müssen beim Wiedereinschalten erhalten bleiben.
- Frische Standardwerte prüfen: Healy, Lebenspunkte, Buffanzeige und Ablaufwarnungen an; Dornen nur für Tanks; Vorlauf 60 Sekunden; Karten 200 × 64 Pixel. Werte und getrennte Gruppen-/Raidpositionen müssen nach `/reload` und einem vollständigen Neustart erhalten bleiben. Ein Update muss vorhandene Einstellungen erhalten.
- Alle vier Heilerklassen anmelden: Healy muss aktiv sein und die passenden Klassenindikatoren/Erinnerungen anbieten. Nicht-Heiler behalten die Blizzard-Anzeige; das Menü muss sich weiterhin öffnen lassen.
- Allein die eigene Karte, dann eine vollständige Fünfergruppe und Raids mit zehn und 40 Mitgliedern prüfen. Die 45 vorbereiteten Einheitenknöpfe müssen beim Gruppen-/Raidwechsel auch im Kampf stabile Ziele behalten; auf jeden sichtbaren Namen klicken und das tatsächliche Ziel kontrollieren.
- Frisches Mal / Gabe der Wildnis mit langer Laufzeit muss sofort sichtbar sein. Buffs anderer Klassen, HoTs, Stapelzahlen und mehrere Buffs ohne lesbare Restzeit prüfen. Nur gelernte Buffs der gespielten Klasse dürfen zusätzliche Fehlhinweise auslösen.
- Viele aktive Buffs bei schmalen und breiten Karten prüfen: aktive Symbole und Fehlhinweise dürfen sich nicht überlagern. Es gibt zwei Warnplätze beim Druiden, drei beim Priester, einen beim Paladin und keinen beim Schamanen.
- Dornen mit und ohne zugewiesene Tankrolle und in allen drei Einstellungen prüfen.
- Die Warnschwelle eines Buffs im und außerhalb des Kampfes überschreiten: gelben Restzeittext prüfen. Nach Erneuern muss derselbe Text wieder weiß sein; nach vollständigem Ablauf muss außerhalb des Kampfes bei fehlendem Druidenbuff ein orangefarbener Hinweis erscheinen.
- Verjüngung und Nachwachsen auf mehrere Mitglieder wirken: feste HoT-Symbole und türkise Restheilung im Lebensbalken prüfen, auch bei Erneuern, Ablauf und gleichzeitig eingehender direkter Heilung. Bei vollem Leben darf der Prognosestreifen nicht über den Balkenrand hinausragen. Prognoseschalter aus-/einschalten; unbekannte Tooltiptexte, gesperrte Ziele, Gruppenwechsel und HoT-Entfernung prüfen.
- Priester: Erneuerung und Schild, drei gelernte Bufffamilien sowie Einzel-/Gebetsränge prüfen. Schamane: alle gelernten Forever-Springflut-Ränge, direkte Heilung und HoT-Anteil getrennt prüfen. Paladin: native direkte Heilungen, Schutz-/Freiheitssegen, einzelne/große Segen und jede Auswahl im Segenmenü prüfen. Keine mehrfachen Segenpflichten, Schild-Heilprognosen oder dauerhaften Totemwarnungen.
- Lange Namen bei minimaler, voreingestellter und maximaler Breite und Höhe prüfen. Name, Rollen-/Bereitschaftssymbole, Lebensbalken, Ressourcen und Buffzeile müssen innerhalb der Karte bleiben. „Tot“ und „Offline“ müssen im Lebensbalken stehen. Heilungsvorhersage, Absorption und Klickzaubern prüfen.
- Mehrere Ränge eines direkten Heals und einen Mouseover-Makro-Heal auf die Aktionsleisten legen, wiederholt mit und ohne Overheal wirken und die goldenen Schwellen prüfen. HoTs vollständig auslaufen lassen und früh erneuern; Gruppen-/Kanalheilung darf nicht die Summe aller Ziele als Einzelzielwert anzeigen. Markierungen bei veränderter maximaler Gesundheit, schmalen Karten, gleichen Heilwerten und im Kampf auf Überlagerungen prüfen. Schalter, `/reload`, Charakterwechsel, Ausrüstungs-/Talentwechsel und eingeschränkte Combat-Log-Daten prüfen; ohne verwertbare Messung muss die Markierung ausbleiben.
- Kopfzeilen außerhalb des Kampfes verschieben und die getrennten Gruppen-/Raidpositionen prüfen. Im Kampf Maße ändern oder Healy ausschalten: Die Änderung muss nach Kampfende greifen.
- Während Healy aktiv ist, dürfen die alten Blizzard-Gruppen- und Raidfenster weder sichtbar noch als unsichtbare Klickflächen vorhanden sein. Auch nach einem nativen erneuten `Show()` im Kampf prüfen; Spieler- und Zielfenster müssen weiter sichtbar und bedienbar bleiben.
- Healy aus-/einschalten und den Bearbeitungsmodus öffnen/schließen: ursprüngliche Blizzard-Elternrahmen und Sichtbarkeit müssen zurückkehren beziehungsweise wieder ausgeblendet werden. Wechsel im Kampf müssen sicher bis Kampfende warten.
- Entfernte, getrennte und tote Mitglieder prüfen: kein vermeintlich fehlender Buff bei unbekanntem Zustand.
- Kampf beginnen und beenden oder Auraeinschränkungen wechseln: nur eigene Fehlwarnungen müssen sofort verschwinden. Native Buffs, feste HoTs und Countdowns müssen ohne Unterbrechung weiterlaufen. Änderungen an Auraoptionen im Kampf müssen nach Kampfende auch für bisher unsichtbare Raidkarten greifen.
- Gruppenwechsel, neue Mitglieder, Begleiter, Fahrzeuge und gegebenenfalls geänderte Einheitentokens prüfen; keine alten Hinweise an wiederverwendeten Fenstern.
- Kampf-Cache prüfen: HoT vor dem Kampf wirken und im Kampf erneuern; vorübergehend gesperrte Namen/Spielerkennungen ohne Gruppenwechsel sowie Zauberlisten-Updates dürfen den Streifen nicht löschen. Der Streifen muss spätestens zum gespeicherten Ablauf enden. Tod/Disconnect müssen ihn weiterhin entfernen; nach Kampfende müssen entfernte HoTs verschwinden und geänderte Zauberwerte neu eingelesen werden.
- Moderne Zaubererkennung ohne `IsPlayerSpell`-Kompatibilitätswrapper prüfen. Zaubertext vor dem Kampf ungeladen lassen und während des Kampfes vor bzw. nach einem bestätigten Cast laden: Der Streifen muss erscheinen und zur ursprünglichen Ablaufzeit enden. Nachgeladene Spielernamen müssen Castziele auch ohne Gruppenwechsel auflösen.
- Außerhalb des Kampfes in ein Fahrzeug ein-/aussteigen: Lebensbalken, Klickziel und alle Aura-Container müssen dieselbe angezeigte Einheit verwenden. Während gesperrter Aura-Konfiguration dürfen keine Auren des vorherigen Ziels sichtbar bleiben; nach Freigabe müssen Bindung und Warnungen nachgezogen werden. Fahrzeugwechsel im Kampf bleiben bis nach Kampfende aufgeschoben.
- HoT-Prognose im Kampf bei Gruppenaktualisierungen prüfen: Der türkise Streifen muss bei unveränderten Mitgliedern weiterlaufen und beim Umsortieren dem Spieler folgen. Ein neues Mitglied darf keine alte Prognose erben. Bei gesperrten Spielerkennungen bleibt der Streifen verborgen, bis eine lesbare Zuordnung wieder möglich ist; die ursprüngliche Ablaufzeit bleibt erhalten.
- Rollenwechsel und Bereitschaftsprüfung testen. Native Aura-Buttons dürfen keine Mausklicks abfangen. Keine geheimen Texte, Sichtbarkeiten, Stapelzahlen oder Aura-Kinder zur eigenen Auswertung lesen.
- `/reload`, vollständigen Neustart und gespeicherte Einstellungen prüfen; anschließend zusammen mit den tatsächlich verwendeten UI- und Klickzauber-Addons testen.
- Änderungen der Addon-Einschränkungen prüfen und auf Lua-Fehler oder Meldungen zu blockierten Aktionen achten.
- Regression 0.6.1: Login, Gruppen-/Raidwechsel, Lebens-/Maximallebensänderung und Kampfende prüfen. `CompactUnitFrame_UpdateHealPrediction` darf für Healy-Karten nicht mehr aufgerufen werden; grüne Heilungs-, blaue Schild- und türkise HoT-Anzeigen müssen auch bei geheimen Zahlen weiterlaufen. Keine wiederkehrenden `maxHealth`-Vergleiche in der Konsole.

## API-Grundlage

Die Implementierung orientiert sich am Forever-Zweig des Blizzard-UI-Quellcodes:

- [CompactUnitFrame und native Auraanzeige](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_UnitFrame/Shared/CompactUnitFrame.lua)
- [Native CustomAuraContainer](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraContainer.lua) und [CustomAuraButton-Anzeigebindungen](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua)
- [Native geschützte Gruppen-/Raidknöpfe](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_UnitFrame/Shared/CompactRaidGroup.xml)
- [Einheiten-API, einschließlich UnitHealthPercent](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)
- [Nativer Heilungsrechner](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitHealPredictionCalculatorAPIDocumentation.lua)
- [Aktionsleisten-API](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ActionBarFrameDocumentation.lua), [Combat-Log-Einschränkungen](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/CombatLogDocumentation.lua) und [öffentlicher interner Combat-Log-Callback](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/CombatLogInternalDocumentation.lua)
- [Aura-API](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua) und [Secret-Prüfungen](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicateAPIDocumentation.lua)
- [Native Settings-API](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings.lua) und [Abhängigkeiten der Steuerelemente](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingControls.lua)
