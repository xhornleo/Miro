<div align="center">

<img src="../assets/AppIcon_256.webp" width="112" height="112" alt="Miro App-Symbol" />

# Miro

**Ein ruhiger, nativer Liquid Glass Übersetzer für macOS.**

*Sprachen, mit optischer Klarheit gespiegelt.*

[English](../README.md) · [简体中文](./README.zh-CN.md) · [繁體中文](./README.zh-TW.md) · [日本語](./README.ja.md) · [한국어](./README.ko.md) · [Français](./README.fr.md) · **Deutsch** · [Español](./README.es.md) · [Português](./README.pt.md) · [Русский](./README.ru.md) · [Italiano](./README.it.md) · [العربية](./README.ar.md)

</div>

<br />

<div align="center">
  <img src="../assets/showcase/hero-demo.webp" width="960" alt="Miro Auswahl-Orb mit Hover-Übersetzung, schwebendes Multi-Island Liquid Glass, Live-Streaming und elastisches Aktions-Dock" />
</div>

<br />

## Philosophie

Die meisten Übersetzungstools überladen den Bildschirm mit starren Fenstern, dicht gepackten Symbolleisten und visueller Unruhe. **Miro** reduziert das Übersetzen auf reine Absicht: darüberfahren, tippen, lesen und im Arbeitsfluss bleiben.

Nativ in Swift und SwiftUI für **macOS 26+** entwickelt, greift Miro Apples **Liquid Glass** Materialsprache auf – schwebend als eigenständige, lichtbrechende Glasinseln direkt über deinem Arbeitsbereich.

---

## Highlights

### Schwebendes Multi-Island Liquid Glass
- **Freistehende Glasarchitektur**: Eine geteilte obere Steuerleiste, eine randlose redaktionelle Hauptkarte und ein schwebendes Aktions-Dock – getrennt durch echte Luftspalten, durch die Hintergrundbild und Dokumente atmen können.
- **Fließendes Zwei-Zustands-Morphing**: Rufe Miro als schlanke 58-pt-Spotlight-Kapsel für die Schnelleingabe auf; nach dem Absenden entfaltet sie sich nahtlos zu einer vollständigen Übersetzungsfläche mit adaptiver Typografie, anklickbarer **UK / US IPA-Lautschrift** und Wortart-Chips.
- **Harmonie im Hell- und Dunkelmodus**: Präzise abgestimmte optische Kantenreflexe, Kontrastverhältnisse und Glastransparenz für Hell- und Dunkelmodus – mit den Glas-Stilen **Standard** und **Klar** sowie vier lichtbrechenden Prism-Akzentthemen (`Glacier`, `Aurora`, `Amber` und `Pure`).

### Elastisches Liquid-Jelly-Aktions-Dock
- **Drag-to-Bond-Physik**: Drei schwebende Glaskapseln – `Kopieren`, `Quelle | Ziel` und `Vorlesen` – bilden ein elastisches, flüssiges Dock unterhalb deiner Übersetzung.
- **Mühelose Steuerung beider Sprachen**: Hebt automatisch die Fremdsprache anhand deiner Muttersprache hervor; ziehe die mittlere Sprachkapsel nach links zum Kopieren oder nach rechts zum Vorlesen – begleitet von organischer Glasverschmelzung, smaragdgrüner Bestätigung und animierter Klangwellen-Anzeige.

<br />

<div align="center">
  <img src="../assets/showcase/features-showcase.webp" width="960" alt="Miro im Hell- und Dunkelmodus mit Liquid Glass, Prism-Themen, Multi-Engine-Matrix, eigenen Kurzbefehlen und 12 Sprachen" />
</div>

<br />

### Hover-to-Translate Linsen-Orb
- **Erfassung ohne Klick**: Markiere Text in Browsern, PDFs oder Editoren und Miros kompakter Doppellinsen-Orb erscheint rechts oberhalb des Zeigers – einfach darüberfahren und sofort übersetzen, ganz ohne die Zwischenablage zu verändern.
- **Bedienungshilfen-Präzision & Dreifachklick-Schutz**: Tiefe WebKit/Chromium-Prüfung erkennt echte Textmarkierungen zuverlässig, bewahrt Doppel- und Dreifachklick-Auswahlen und ignoriert Finder-Klicks, Tasten und Schieberegler automatisch.

### Multi-Engine-Matrix & Offline-Lautschrift
- **Kostenlose Übersetzung ohne Einrichtung**: Sofort einsatzbereit mit Google als Primärroute und automatischem Fallback, paralleler semantischer Aufteilung langer Texte, sofortigem **0-ms-LRU-Übersetzungscache**, Offline-**UK / US IPA-Lautschrift** mit Klick-Aussprache sowie Wörterbuch-Wortarten.
- **Eigene KI-Modelle mit Live-Streaming**: Verbinde **DeepSeek**, **OpenRouter**, **Gemini**, **SiliconFlow**, lokales **Ollama** oder jeden OpenAI-kompatiblen Chat-Completions-Endpunkt – inklusive Token-für-Token-Streaming und integriertem Verbindungstest.

### Intelligente Erkennung für 12 Sprachen & Muttersprache
- **Gemischte Texte & Muttersprache**: Erkennt und übersetzt automatisch zwischen **12 Sprachen** – Englisch, Chinesisch (vereinfacht), Chinesisch (traditionell), Japanisch, Koreanisch, Französisch, Deutsch, Spanisch, Portugiesisch, Russisch, Italienisch und Arabisch – und nutzt deine **Muttersprache** für Routing, fremdsprachige Lautschrift und Standard-Aussprache.
- **Bidirektionaler Tausch mit einem Klick**: Verhindert Kollisionen gleicher Ausgangs- und Zielsprachen und kehrt die Sprachrichtung augenblicklich um.

### Globale Kurzbefehle, Auto-Updater & durchdachter Fensterfluss
- **Konfliktprüfung in Echtzeit**: Zeichne eigene globale Kurzbefehle zum Ein- und Ausblenden des automatisch fokussierten Panels (`⌥ Space`) sowie zum Übersetzen markierter Texte (`⌥ D`) auf – sofort wirksam und mit Live-Konflikterkennung.
- **Integrierter Auto-Updater**: Prüft GitHub Releases nativ mit **SHA-256-Verifizierung**, ersetzt und startet per Klick atomar neu und gleicht Bedienungshilfen-Rechte nach Updates automatisch ab.
- **Smarte Fensterpriorität & Menüleiste**: Einstellungen bleiben im Vordergrund und stellen das Panel beim Schließen wieder her; eigenes Retina-Doppellinsen-Symbol, Ein-Klick-Pause für den Orb, Einzelinstanz-Schutz, Start bei Anmeldung und **8 Oberflächensprachen**.

---

<div align="center">
  <sub>Entwickelt für macOS 26+ · Gefertigt mit Swift, SwiftUI und nativem Liquid Glass · <a href="https://github.com/xhornleo/Miro/releases/latest">Neueste Version</a></sub>
</div>
