<div align="center">

<img src="../assets/AppIcon_256.webp" width="112" height="112" alt="Icône Miro" />

# Miro

**Un traducteur Liquid Glass discret et natif pour macOS.**

*Les langues, reflétées avec une clarté optique.*

[English](../README.md) · [简体中文](./README.zh-CN.md) · [繁體中文](./README.zh-TW.md) · [日本語](./README.ja.md) · [한국어](./README.ko.md) · **Français** · [Deutsch](./README.de.md) · [Español](./README.es.md) · [Português](./README.pt.md) · [Русский](./README.ru.md) · [Italiano](./README.it.md) · [العربية](./README.ar.md)

</div>

<br />

<div align="center">
  <img src="../assets/showcase/hero-demo.webp" width="960" alt="Orbe de traduction au survol de Miro, Liquid Glass multi-îlots, diffusion en direct et dock d’actions liquide" />
</div>

<br />

## Philosophie

La plupart des outils de traduction encombrent votre écran de fenêtres rigides, de barres d’outils surchargées et de bruit visuel. **Miro** ramène la traduction à l’essentiel : survoler, saisir, lire, et rester dans votre élan.

Conçu nativement en Swift et SwiftUI pour **macOS 26+**, Miro adopte le langage matériel **Liquid Glass** d’Apple — flottant en îlots de verre indépendants qui réfractent la lumière directement au-dessus de votre espace de travail.

---

## Points forts

### Liquid Glass flottant multi-îlots
- **Architecture en verre détaché** : une barre orbitale scindée en haut, une carte éditoriale sans bordure et un dock d’actions flottant, séparés par de véritables espaces d’air qui laissent respirer votre fond d’écran et vos documents.
- **Métamorphose fluide à deux états** : invoquez Miro sous la forme d’une fine capsule Spotlight de 58 pt pour la saisie rapide ; validez votre texte et regardez-la se déployer en une surface de traduction complète avec typographie adaptative, **phonétique IPA UK / US cliquable** et pastilles grammaticales.
- **Harmonie Clair et Sombre** : reflets optiques de contour, contrastes et translucidité calibrés avec précision en mode Clair comme en mode Sombre, avec les styles de verre **Standard** et **Transparent** ainsi que quatre teintes réfractives Prism (`Glacier`, `Aurora`, `Amber` et `Pure`).

### Dock d’actions liquide et élastique
- **Physique de fusion par glissement** : trois capsules de verre flottantes — `Copier`, `Source | Cible` et `Écouter` — composent un dock liquide élastique sous votre traduction.
- **Contrôle bilingue sans effort** : la capsule met automatiquement en avant votre langue étrangère selon votre langue maternelle ; glissez-la vers la gauche pour copier ou vers la droite pour écouter la langue source ou cible, avec fusion organique du verre, confirmation émeraude et spectre acoustique en direct.

<br />

<div align="center">
  <img src="../assets/showcase/features-showcase.webp" width="960" alt="Modes Clair et Sombre Liquid Glass de Miro, thèmes Prism, matrice multi-moteurs, raccourcis personnalisés et 12 langues" />
</div>

<br />

### Orbe optique de traduction au survol
- **Capture sans clic** : sélectionnez un texte dans un navigateur, un PDF ou un éditeur et l’orbe miniature à double lentille de Miro apparaît en haut à droite du curseur — passez simplement dessus pour traduire instantanément, sans jamais polluer votre presse-papiers.
- **Précision Accessibilité et respect du triple clic** : l’inspection approfondie WebKit/Chromium reconnaît les vraies sélections de texte, préserve la sélection par double et triple clic, et ignore automatiquement le Finder, les boutons et les curseurs.

### Matrice multi-moteurs et phonétique hors ligne
- **Traduction gratuite sans configuration** : prête dès le premier lancement avec Google en moteur principal et secours automatique, découpage sémantique concurrent pour les textes longs, **cache LRU instantané à 0 ms**, **phonétique IPA UK / US hors ligne** avec lecture audio au clic et balises grammaticales.
- **Vos propres modèles IA en streaming** : connectez **DeepSeek**, **OpenRouter**, **Gemini**, **SiliconFlow**, **Ollama** en local ou tout point de terminaison Chat Completions compatible OpenAI, avec diffusion en direct jeton par jeton et test de connexion intégré.

### Détection intelligente sur 12 langues et langue maternelle
- **Maîtrise des textes mixtes et de la langue maternelle** : détecte et traduit automatiquement **12 langues** — anglais, chinois simplifié, chinois traditionnel, japonais, coréen, français, allemand, espagnol, portugais, russe, italien et arabe — en s’appuyant sur votre **Langue maternelle** pour le routage, la phonétique étrangère et la lecture par défaut.
- **Inversion bidirectionnelle en un clic** : évite les collisions entre langues identiques et inverse instantanément la langue source et la langue cible.

### Raccourcis globaux, mise à jour native et gestion fluide des fenêtres
- **Détection des conflits en direct** : enregistrez vos propres raccourcis globaux pour afficher le panneau flottant avec mise au point automatique (`⌥ Space`) et traduire le texte sélectionné (`⌥ D`), appliqués immédiatement avec vérification des conflits.
- **Mise à jour automatique intégrée** : vérifie GitHub Releases avec **contrôle SHA-256**, effectue le remplacement atomique et le redémarrage en un clic, puis réconcilie les autorisations d’accessibilité si macOS les réinitialise.
- **Priorité des réglages et barre des menus** : les préférences restent au premier plan et restituent le panneau de traduction à leur fermeture ; icône Retina double lentille, pause en un clic de l’orbe, instance unique, lancement à l’ouverture de session et **8 langues d’interface**.

---

<div align="center">
  <sub>Conçu pour macOS 26+ · Façonné avec Swift, SwiftUI et Liquid Glass natif · <a href="https://github.com/xhornleo/Miro/releases/latest">Dernière version</a></sub>
</div>
