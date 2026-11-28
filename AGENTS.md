# An Healy arbeiten

## Client und Quellen

- Ziel ist WoW: Forever im Clientverzeichnis `_forever_`. Interface, Version, Blizzard-Abhängigkeiten und Lua-Ladereihenfolge stehen in `Healy/Healy.toc`. Bei einem Buildproblem zuerst `/healy status` oder `GetBuildInfo()` im betroffenen Client prüfen.
- Nutze für API-Fragen den vorhandenen Skill `wow-lua-api`. Lokal verknüpfte Skills bleiben außerhalb des Repositorys. Prüfe Signaturen und Einschränkungen im zum Build passenden Forever-Snapshot. Native Aufrufbeispiele liegen unter `Blizzard_UnitFrame` und `Blizzard_AuraContainer`, generierte Verträge unter `Blizzard_APIDocumentationGenerated`. [Forever-UI-Quellen](https://github.com/Gethe/wow-ui-source/tree/forever/Interface/AddOns)

## Regeln aus dem Spielbetrieb

- Geschützte Einheitenknöpfe außerhalb des Kampfes vorbereiten. Gesperrte Layout- oder Attributänderungen nach Kampfende nachholen. Beim Fahrzeugwechsel müssen Auracontainer der tatsächlich angezeigten Einheit (`displayedUnit`) folgen.
- Combat Lockdown und geheime Rückgabewerte getrennt prüfen. Geheime Lebens-, Heilungs- und Aurawerte nur an dafür vorgesehene native Anzeigen weiterreichen. Unlesbare Auren gelten als unbekannt. Eine Fehlwarnung setzt eine lesbare Prüfung voraus.
- Für eingehende Heilung den nativen Rechner verwenden. Der sichere Combat-Log-Zugriff steht Blizzard-Code zur Verfügung. Plane keine auf ausgelesenen Combat-Log-Ereignissen beruhenden Heilschwellen.
- Eigene laufende HoTs der Identität des Mitglieds zuordnen. Ein Gruppenplatz kann im Kampf neu belegt werden. Bei Cast-Zielen die Forever-Formen `Name`, `Name-Realm` und `Name Realm` sowie mehrdeutige Kurznamen berücksichtigen. Zaubertexte mit deutschen und englischen Beispielen prüfen.

## Änderungen prüfen

- Die Lua-5.1-Suite aus dem Repo-Stamm mit `python3 tests/run.py` starten. Fehlt Lupa, in einer virtuellen Python-Umgebung mit `python3 -m pip install lupa` installieren. Regressionen im passenden `tests/*_spec.lua` abbilden.
- Für eine Entwicklungsinstallation den Ordner `Healy` mit `_forever_/Interface/AddOns/Healy` verknüpfen. Bei einer Kopie vor dem Test die Dateien aktualisieren. Lua-Änderungen per `/reload` laden, bei geänderter TOC-Dateiliste den Client neu starten.
- Bei Frame- oder Auraveränderungen im Spiel Solo-, Gruppen- und Raidansicht, Kampfwechsel, Klickziele und Blizzard-Bearbeitungsmodus prüfen. Mock-Tests und tatsächlich durchgeführte Clientprüfungen im Ergebnis getrennt benennen.
