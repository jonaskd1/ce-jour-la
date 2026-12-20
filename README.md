# Souvenirs du jour (Mac)

Trie les photos prises le même jour du calendrier les années précédentes.
Swipe ← supprimer / → garder (ou flèches du clavier, Z = retour), récapitulatif modifiable,
puis « Valider la sélection » : les photos partent dans « Supprimés récemment » (macOS demande une confirmation).

- Construire : `./build.sh` puis `open Souvenirs.app`
- Tester sans rien supprimer : `open -n Souvenirs.app --args --simulation`
- Lister seulement : `open -W -n --stdout "$PWD/liste.txt" Souvenirs.app --args --liste`
- Autre jour : `--date MM-JJ`

- Lancement à la connexion : `./demarrage.sh on` / `off` (se tait si le tri du jour est déjà fait ;
  « fait » = suppression validée, ou rien à supprimer, ou aucune photo ce jour-là)
- Trackpad : balayage horizontal à deux doigts = swipe
- Tri « fait » pour la journée dès que la première passe est terminée (récapitulatif atteint) ; plus de relance ce jour-là.
- Bilan par mois (photos supprimées et volume) : bouton « Bilan » dans le récapitulatif.
