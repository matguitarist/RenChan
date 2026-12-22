# RenChan

> [English version](README.md)

Une app Mac gratuite et open source qui rassemble vos romans visuels Ren’Py dans une bibliothèque native et les lance nativement sur Apple Silicon — y compris les jeux publiés uniquement pour Windows ou Linux — avec filtres d’écran, mods et sauvegardes sans jamais modifier vos fichiers d’origine.

**[Télécharger RenChan](https://github.com/matguitarist/RenChan/releases/latest/download/RenChan.dmg)** · macOS 26 ou plus récent.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/library-dark.webp">
  <img src="docs/screenshots/library-light.webp" alt="Bibliothèque RenChan affichant des romans visuels, leurs jaquettes, statuts, notes et étiquettes">
</picture>

## Ce qu’il fait

- **Bibliothèque unifiée :** glissez un dossier de jeu, une `.app` ou une archive (`.zip`, `.7z`, `.rar`) sur la fenêtre ; parcourez en grille de jaquettes ou en liste triable avec statut, note, étiquettes, remarques et jaquettes personnalisées.
- **Moteurs officiels automatiques :** détecte la version de Ren’Py de chaque jeu, télécharge le SDK officiel correspondant depuis [renpy.org](https://www.renpy.org) (vérifié par SHA-256) et lance le jeu nativement sur votre Mac. Ren’Py n’est jamais inclus dans l’app.
- **Copies sûres et mods :** exécute les jeux depuis une copie isolée (clonée sur APFS) afin que l’original reste intact ; gérez vos mods et filtres d’écran par jeu.
- **Sauvegardes et reprise rapide :** sauvegarde vos parties et données persistantes avant toute modification, et permet de reprendre le dernier jeu directement depuis le menu ou le Dock.
- **Français et anglais :** suit macOS ou se choisit dans les Réglages, avec mises à jour automatiques Sparkle.

Les détails techniques sont décrits dans [docs/research/runtime.md](docs/research/runtime.md).

## Compiler

```zsh
./build.sh --open                     # compile, signe et installe ~/Applications/RenChan.app
swift test --scratch-path ~/Library/Developer/RenChan/test-build
tools/selftest.sh                     # tests intégrés
```

## Licence

MIT. Voir [LICENSE](LICENSE). Ren’Py est © Tom Rothamel et contributeurs, sous sa propre [licence](https://www.renpy.org/doc/html/license.html).
