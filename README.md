# Ce jour-là 📸

Chaque jour, cette petite app pour Mac te montre les photos prises **le même jour les années d'avant**.
Tu gardes, tu jettes, ou tu mets un cœur. En quelques minutes par jour, ta photothèque se nettoie.

## À lire avant

- **Supprimer, c'est supprimer vraiment.** La photo part dans « Supprimés récemment » de l'app Photos.
  Tu as 30 jours pour la récupérer. Avec les photos iCloud, elle disparaît aussi de ton iPhone.
- Rien n'est supprimé sans ton accord : tu relis ta sélection, tu valides, puis macOS demande confirmation.
- Le coup de cœur, lui, est enregistré tout de suite dans Photos.
- L'app n'envoie tes photos nulle part.
- Pour que tu puisses revoir ce que tu as jeté, elle garde une **petite copie** de chaque photo supprimée pendant
  30 jours. Pour récupérer une photo : clique sa miniature, puis dans Photos → « Supprimés récemment » → Récupérer.

## Ce qu'il te faut

- Un Mac avec **macOS 14 ou plus récent** (menu Pomme → « À propos de ce Mac »).
- Tes photos dans l'app **Photos** du Mac.
- Une dizaine de minutes, une seule fois.

## Installation

Pas de panique : tu vas copier-coller quelques lignes dans le **Terminal**
(l'app du Mac où l'on tape des ordres au lieu de cliquer).
Pour l'ouvrir : `Cmd + Espace`, tape « Terminal », Entrée.

**1. Installe les outils d'Apple** (ce qui sert à fabriquer l'app). Colle la ligne, Entrée, puis « Installer » :

```bash
xcode-select --install
```

S'il répond qu'ils sont déjà installés, tant mieux. Sinon, attends la fin avant de continuer.

**2. Télécharge l'app.** Sur la page GitHub : bouton vert **Code** → **Download ZIP**.
Si le Mac ne l'a pas déjà décompressé, double-clique le ZIP. Renomme le dossier obtenu en `ce-jour-la`, et glisse-le dans ton **dossier personnel**
(celui qui porte ton prénom). Pas dans Téléchargements ni sur le Bureau.

**3. Fabrique l'app et ouvre-la**, une ligne à la fois :

```bash
cd ~/ce-jour-la
```

```bash
bash build.sh && open -n "Ce jour-là.app" --args --simulation
```

L'app s'ouvre en **mode essai** : tu peux tout tester, rien n'est modifié dans Photos.

macOS demande l'accès à tes photos : accepte.
Ensuite, clic droit sur l'icône dans le Dock → Options → **Garder dans le Dock**.

## Passer en vrai

Quitte l'app d'essai (`Cmd + Q`), puis :

```bash
cd ~/ce-jour-la && open "Ce jour-là.app"
```

## Comment on s'en sert

| Pour | Trackpad ou souris | Clavier |
|---|---|---|
| Garder | glisser à droite | → |
| Supprimer | glisser à gauche | ← |
| Coup de cœur (favori dans Photos) | bouton ♥, ou cliquer-glisser vers le haut | ↑ |
| Revenir en arrière | bouton « Retour » | Z |

- À la fin, un **récapitulatif** : clique une photo pour changer d'avis, puis **Valider la sélection**.
- Le **bilan** montre un calendrier : plus c'est vert, plus tu as fait de ménage.
- **Une case rouge** = un jour sauté. Clique dessus pour le rattraper.
- Un cœur mis par erreur s'enlève dans le récapitulatif.
- Le signe **≈** = une autre photo a été prise juste à côté (peut-être un doublon).

## Ouverture automatique (facultatif)

L'app s'ouvre tout de suite, puis à chaque ouverture de session, et se tait si le tri du jour est fait.
Son icône affiche la date du jour (le Dock clignote une fois par jour, c'est normal).

```bash
cd ~/ce-jour-la && bash demarrage.sh on
```

Pour arrêter : la même ligne avec `off` à la place de `on`. Si tu déplaces le dossier, relance `on`.

## Désinstaller

```bash
cd ~/ce-jour-la && bash demarrage.sh off
```

Puis mets le dossier `ce-jour-la` à la corbeille.
Pour effacer aussi les petites copies restantes : dans le Finder, menu **Aller** → **Aller au dossier**,
colle `~/Library/Application Support/CeJourLa` et mets ce dossier à la corbeille.

## Si ça coince

- **« Accès à Photos refusé »** : Réglages Système → Confidentialité et sécurité → Photos → active « Ce jour-là ».
- **Erreur à l'étape 3** : l'étape 1 n'est sans doute pas terminée.
- **Aucune photo** : tu n'en as pas pris ce jour-là les années d'avant. Reviens demain.
