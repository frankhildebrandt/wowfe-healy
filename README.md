# Healy

Healy ersetzt für Druiden, Paladine, Priester und Schamanen die Gruppen- und Raidfenster in **WoW: Forever 1.60.1** (Interface 16001). Du siehst Leben, Ressourcen, Buffs und eingehende Heilung direkt auf der Karte jedes Mitglieds.

![Eine Heilerin wirkt in einem Bergpass einen Heilzauber auf ihre Gruppe.](assets/healy.jpg)

## Installation

1. Beende WoW und kopiere den Ordner `Healy` nach `_forever_/Interface/AddOns/`. Die Datei `Healy.toc` muss direkt unter `AddOns/Healy/` liegen.
2. Starte den Forever-Client und aktiviere **Healy** in der AddOns-Liste.
3. Öffne die Einstellungen mit `/healy` oder über **Esc → Optionen → AddOns → Healy**.

## Im Spiel

- **Gruppen und Raids.** Allein siehst du deine eigene Karte. In Gruppen und Raids erscheinen bis zu 40 Mitglieder. Ziehe die Kopfzeile außerhalb des Kampfes, um die Position für Gruppe oder Raid getrennt zu speichern.
- **Heilprognose.** Grün zeigt vom Client gemeldete eingehende Heilung. Türkis schätzt die verbleibende Heilung deiner eigenen Verjüngung, deines Nachwachsens, deiner Erneuerung oder Springflut. Ein im Kampf vorzeitig entfernter Effekt kann bis zum erwarteten Ablauf sichtbar bleiben.
- **Buffs.** Aktive Auren zeigen Restzeit und Stapel auch im Kampf. Außerhalb des Kampfes erinnert ein oranges Ausrufezeichen an fehlende, gelernte Klassenbuffs. Für Dornen kannst du die Tankrolle voraussetzen, für Paladine den gewünschten Segen wählen.
- **Bedienung.** Kartengröße, Prozentanzeige und Buffwarnungen lassen sich accountweit einstellen. Geschützte Layoutänderungen greifen nach Kampfende. Mit `/healy status` prüfst du Einstellungen, Clientversion und erkannte Fenster.

Die Karten unterstützen Blizzards Klickzaubern und Mouseover-Makros. Lege zum Beispiel dieses Makro im deutschen Client auf eine Taste, um Verjüngung auf das freundliche, lebende Ziel unter dem Mauszeiger zu wirken.

```text
#showtooltip Verjüngung
/cast [@mouseover,help,nodead] Verjüngung
```

[Entwicklung und Tests](AGENTS.md) · [MIT-Lizenz](LICENSE)
