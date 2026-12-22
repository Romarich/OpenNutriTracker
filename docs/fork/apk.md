# Installer l'appli du fork (APK et Obtainium)

Le workflow `.github/workflows/fork-apk.yml` compile un APK signé à chaque push
et le publie dans les **Releases** du fork.

| Push sur | Ce qui est publié |
| -------- | ----------------- |
| `main` | Une release normale, marquée « Latest » : la version que tu utilises au quotidien. |
| Une autre branche (une PR à tester) | Une **pre-release** : GitHub l'affiche comme telle et elle ne devient jamais « Latest ». |

Une release se modifie après coup : titre, notes, case « Set as a
pre-release », fichiers joints, ou suppression pure et simple (crayon sur la
page de la release).

## L'appli installée

C'est la variante `develop` : nom **ONT Develop**, identifiant
`com.opennutritracker.ont.opennutritracker.develop`. Elle s'installe à côté
de l'appli officielle sans la remplacer, avec ses propres données. Pour y
reprendre ton historique : export ZIP depuis l'appli officielle
(Réglages > Exporter), puis import dans ONT Develop.

Chaque build reçoit un numéro de version qui augmente (`versionCode` =
100100 + numéro du run), donc une nouvelle version s'installe toujours
par-dessus la précédente. Les runs 1 à 8 utilisaient 100000. La version
test.50 (100050) a été compilée hors GitHub le 22/12/2026, quand les
Actions étaient coupées sur le fork : même clé, même commande
(`flutter build apk --release --flavor develop`), puis signée avec
`apksigner`. Si ça se reproduit, garder un numéro entre 100008 et 100100.

## Mise en place (une seule fois)

1. Dans GitHub : **Romarich/OpenNutriTracker > Settings > Secrets and
   variables > Actions > New repository secret**, créer les quatre secrets
   `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
   `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
2. Garder la clé (`fork-release.jks`) et son mot de passe en lieu sûr. Si elle
   est perdue, Android refusera les mises à jour : il faudra désinstaller
   (et perdre les données non exportées) pour installer une build signée
   avec une nouvelle clé.
3. Optionnel : `SUPABASE_PROJECT_URL` et `SUPABASE_PROJECT_ANON_KEY` pour la
   recherche dans la base d'aliments Supabase (ta propre instance, voir
   `docs/supabase-self-hosting.md`). Sans eux, la recherche Open Food Facts
   et le scan de code-barres marchent quand même.

## Obtainium

Ajouter l'appli avec l'URL `https://github.com/Romarich/OpenNutriTracker`.

- **Include prereleases** désactivé : seulement les versions de `main`.
- Activé : aussi les builds de test des PR.

Le dépôt est public, donc aucun jeton GitHub n'est nécessaire.
