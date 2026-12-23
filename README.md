# app-hub — publier une app Flutter sur l'App Store et Google Play en un clic

> **EN** — A reusable GitHub Actions workflow that bumps your Flutter app version, builds iOS and Android, ships them with fastlane (TestFlight / App Store, Google Play tracks), then commits and tags the release. One button per app, zero secrets in this repo.

Un bouton **« Publier »** dans l'onglet *Actions* de chaque app. Il :

1. incrémente la version de `pubspec.yaml` (`patch`, `minor`, `major` ou seulement le numéro de build), en partant du **plus grand numéro de build déjà présent sur les stores** ;
2. compile et envoie **en parallèle** :
   - **Android** : App Bundle signé → Google Play (piste `internal`, `alpha`, `beta` ou `production`) ;
   - **iOS** : IPA signée avec *match* → **TestFlight** ou **App Store** (envoi en review) ;
   - avec des **notes de version** (saisies ou générées depuis les commits), les **flavors**, les **extensions iOS** et **Shorebird** (code push) ;
3. **seulement si tout a réussi**, committe le nouveau `pubspec.yaml` et pose le tag `v1.3.3+41`.

Avant tout build, le hub vérifie les options et la présence des secrets : une erreur de configuration échoue en quelques secondes, pas après 20 minutes de compilation. Si un envoi échoue, rien n'est committé : vous corrigez et relancez. Le tag pointe sur le commit exact qui a été compilé.

```
App (workflow_dispatch "Publier")
  └─ uses: ashigue/app-hub/.github/workflows/release.yml@v1
        ├─ version   : vérifie, lit les stores, calcule 1.3.2+40 -> 1.3.3+41, prépare les notes
        ├─ android   : flutter build appbundle -> fastlane supply
        ├─ ios       : flutter build ios -> match + gym -> pilot / deliver
        └─ release   : commit pubspec.yaml + tag (si tout est vert)
```

## Ce que contient ce dépôt

| Chemin | Rôle |
|---|---|
| `.github/workflows/release.yml` | le workflow réutilisable (le « hub ») |
| `fastlane/Fastfile` | les recettes d'envoi iOS et Android (partagées, rien à copier) |
| `Gemfile` | installe fastlane sur la machine GitHub |
| `.github/dependabot.yml` | propose chaque mois la mise à jour des actions et de fastlane |
| `templates/.github/workflows/release.yml` | **le seul fichier à copier dans chaque app** : le bouton « Publier » |
| `templates/android/app/signing-snippet.gradle.kts` | signature release Android à fusionner |
| `docs/COMMENT-CA-MARCHE.md` | explication simple, fichier par fichier, du Ruby et du shell |
| `scripts/set-shared-secrets.sh` | pose les secrets communs sur plusieurs dépôts d'un coup |
| `docs/SECRETS.md` | **la checklist pas à pas des secrets** |

Aucun secret ni identifiant d'app n'est stocké ici : tout ce qui est propre à **votre** app passe par le workflow appelant et les secrets de **votre** dépôt.

## Démarrage rapide

1. **Copiez `templates/.github/workflows/release.yml`** dans votre app (même chemin). Pas de Ruby ni de fastlane à ajouter dans l'app.
2. Dans `.github/workflows/release.yml`, **adaptez** :
   - `ios-bundle-id` (ex. `com.example.monapp`) ;
   - `android-package-name` ;
   - éventuellement `app-path` si l'app est dans un sous-dossier (monorepo).
3. **Signature Android** : fusionnez `signing-snippet.gradle.kts` dans `android/app/build.gradle.kts`.
4. **Secrets** : suivez [`docs/SECRETS.md`](docs/SECRETS.md) (12 secrets, dont 8 communs à toutes vos apps).
5. Commitez, puis **Actions → Publier → Run workflow**.

Conseil pour le premier essai : `platforms: android` + piste `internal`, puis `ios` vers `testflight`.

## Ce que chaque utilisateur doit adapter

| Quoi | Où | Pourquoi |
|---|---|---|
| Bundle ID iOS, package Android | workflow appelant | identifie votre app sur les stores |
| Clé API App Store Connect, Team ID | secrets du dépôt | envoi sur App Store Connect sans mot de passe ni 2FA |
| Dépôt *match* + phrase de passe | secrets du dépôt | certificats et profils iOS partagés, chiffrés |
| Keystore d'envoi Android | secrets du dépôt | signature de l'App Bundle |
| Compte de service Google Play | secrets du dépôt | envoi sur la Play Console |
| `version: x.y.z+n` dans `pubspec.yaml` | votre app | point de départ du calcul de version |
| Protection de branche | réglages GitHub | autoriser `github-actions[bot]` à pousser le commit de version |

## Options du workflow

| Entrée | Défaut | Valeurs |
|---|---|---|
| `bump` | `patch` | `patch`, `minor`, `major`, `build` |
| `platforms` | `both` | `both`, `ios`, `android` |
| `android-track` | `internal` | `internal`, `alpha`, `beta`, `production` |
| `android-release-status` | `completed` | `completed`, `draft` (app jamais publiée) |
| `ios-destination` | `testflight` | `testflight`, `appstore` |
| `ios-bundle-id` | — | votre bundle ID |
| `android-package-name` | — | votre package |
| `app-path` | `.` | dossier de l'app dans le dépôt |
| `flutter-version` | dernière stable | ex. `3.38.0` |
| `ios-runner` | `macos-26` | runner macOS |
| `xcode-version` | `latest-stable` | version de Xcode |
| `flavor` | — | flavor Flutter ; iOS : scheme = flavor, configuration `Release-<flavor>` |
| `target` | `lib/main.dart` | point d'entrée Dart, ex. `lib/main_prod.dart` |
| `ios-extensions` | — | `NomCible=bundle.id`, séparés par des virgules (widget, notifications…) |
| `shorebird` | `false` | crée la release avec `shorebird release` pour pouvoir envoyer des patchs ensuite (secret `SHOREBIRD_TOKEN`) |
| `sync-build-number` | `true` | lit le dernier numéro de build sur Google Play et App Store Connect |
| `release-notes` | générées | texte libre ; vide = messages des commits depuis le dernier tag |
| `release-notes-locale` | `fr-FR` | langue des notes |
| `ios-testflight-changelog` | `false` | notes aussi sur TestFlight (attend le traitement Apple : 10-30 min de Mac en plus) |
| `hub-repository` | `ashigue/app-hub` | à changer si vous forkez |
| `hub-ref` | `v1` | même valeur que dans `uses: ...@` |

Le workflow expose aussi les sorties `version` (ex. `1.3.3+41`) et `release-notes` pour enchaîner d'autres jobs.

## Pré-requis et limites

- Apple exige Xcode 26 / SDK iOS 26 pour tout envoi depuis le 28 avril 2026 : le runner par défaut est `macos-26`.
- Avec `sync-build-number: false`, le numéro de build de `pubspec.yaml` doit être ≥ au dernier envoyé sur chaque store.
- Une app jamais publiée sur Google Play : le premier AAB s'envoie à la main dans la Play Console.
- Chaque extension iOS doit avoir son profil dans *match* (`fastlane match appstore --app_identifier com.example.app,com.example.app.widget`).
- Seuls les binaires et les notes de version partent : pas d'autres métadonnées ni de captures d'écran.
- Les notes de version sont limitées à 500 caractères (limite de Google Play).

## Sécurité

- Aucun secret dans ce dépôt ; les fichiers sensibles (keystore, clé JSON) sont effacés à la fin de chaque job.
- Toutes les actions externes sont épinglées sur un commit précis, mises à jour via Dependabot.
- Les jobs n'ont que le droit de lecture, sauf le dernier qui pousse le commit et le tag de version.

## Utiliser une version figée

Les apps appellent `@v1`. Pour ne dépendre d'aucune mise à jour, forkez ce dépôt ou épinglez un commit précis (`@<sha>`, et la même valeur dans `hub-ref`). Un fork privé demande en plus un token pour que le workflow puisse lire `fastlane/` : le plus simple est de garder le fork public.

## Licence

MIT
