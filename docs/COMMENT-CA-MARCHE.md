# Comment ça marche : le Ruby et le shell expliqués simplement

Ce dépôt contient trois langages :

- **YAML** (`.github/workflows/release.yml`) : la description des étapes que GitHub exécute. C'est le chef d'orchestre.
- **Shell / bash** (les blocs `run: |` dans le YAML, et `scripts/set-shared-secrets.sh`) : des commandes de terminal, comme celles que vous tapez sur Mac.
- **Ruby** (`fastlane/Fastfile`, `Gemfile`) : uniquement parce que **fastlane**, l'outil standard pour parler aux stores, est écrit en Ruby. Vous n'avez pas besoin de savoir programmer en Ruby : le Fastfile est une liste de réglages, pas un programme.

Aucun Ruby ni shell n'est à copier dans vos apps : seul le petit fichier YAML du bouton l'est.

---

## `Gemfile` (Ruby, 4 lignes)

L'équivalent du `pubspec.yaml` pour Ruby. Il dit : « installe fastlane, version 2.x ». Sur la machine GitHub, l'étape `ruby/setup-ruby` le lit et installe fastlane automatiquement (avec cache, donc rapide les fois suivantes).

---

## `fastlane/Fastfile` (Ruby)

Un fichier fastlane se lit comme une recette. Les seules notions Ruby à connaître :

| Ce que vous voyez | Ce que ça veut dire |
|---|---|
| `lane :deploy do ... end` | une recette nommée « deploy » ; `do` ouvre, `end` ferme (comme `{ }` en Dart) |
| `platform :ios do ... end` | les recettes iOS ; idem pour `:android` |
| `ENV.fetch("X")` | lit la variable d'environnement X ; s'arrête avec une erreur claire si elle manque |
| `ENV["X"]` | pareil, mais vide sans erreur si elle manque (variable facultative) |
| `match(type: "appstore", ...)` | appelle l'action fastlane `match` avec des paramètres nommés (comme en Dart) |
| `bundle_id = ...` | une variable locale |
| `# ...` | un commentaire |
| `def nom ... end` | une petite fonction réutilisable (en haut du fichier : `asc_api_key`, `release_notes`…) |
| `x.empty? ? a : b` | « si x est vide alors a sinon b » (comme `x.isEmpty ? a : b` en Dart) |
| `begin ... rescue ... end` | comme `try { } catch { }` en Dart : en cas d'erreur, on continue avec une valeur par défaut |
| `{ "a" => 1 }` | une Map (dictionnaire), comme `{"a": 1}` en Dart |

### Fonctions en haut du fichier

- **`release_notes`** / **`notes_locale`** : lisent les notes de version et leur langue préparées par le workflow.
- **`write_output`** : écrit un résultat dans un fichier, que le shell relit ensuite.
- **`asc_api_key`** : la connexion à App Store Connect par clé API, réutilisée par plusieurs recettes.
- **`ios_extensions`** : transforme `"MonWidget=com.x.widget, Notif=com.x.notif"` en Map `{ "MonWidget" => "com.x.widget", ... }`.

### Recettes « numéro de build » (`latest_build_number`)

- **Android** : `google_play_track_version_codes` demande à Google Play les numéros de build présents sur chaque piste (internal, alpha, beta, production) ; on garde le plus grand. Une piste vide ne bloque rien (`rescue`).
- **iOS** : `latest_testflight_build_number` demande à App Store Connect le dernier numéro de build envoyé.
- Le résultat est écrit dans un fichier ; le workflow prend le plus grand des deux pour que le nouveau build soit accepté par les deux stores.

### Recette Android (`platform :android` → `lane :deploy`)

Une seule action : **`upload_to_play_store`**. Elle prend le fichier `.aab` déjà compilé par Flutter et l'envoie sur la piste choisie (internal, beta, production…) avec la clé du compte de service. Elle n'envoie ni textes de fiche ni captures.

S'il y a des notes de version, la recette crée d'abord le fichier que Google Play attend (`<langue>/changelogs/<numéro de build>.txt`) dans un dossier temporaire, puis active l'envoi des notes.

### Recettes iOS (`signing`, `upload_ipa`, `deploy`)

La recette iOS est coupée en trois pour servir aussi aux apps Shorebird :

- **`signing`** = étapes 1 à 4 ci-dessous. Si demandé, elle écrit aussi un `ExportOptions.plist` (le fichier qui dit à Xcode quel profil utiliser), dont `shorebird release ios` a besoin.
- **`upload_ipa`** = étape 6 : envoie une `.ipa` déjà prête.
- **`deploy`** = `signing` + étape 5 (compilation Xcode) + `upload_ipa`. Utilisée sans Shorebird.

Avec Shorebird, le workflow enchaîne `signing` → `shorebird release ios` (qui compile et signe l'IPA) → `upload_ipa`.

Le détail des étapes :

Six actions, dans l'ordre :

1. **`setup_ci`** : crée un trousseau (keychain) temporaire sur le Mac de GitHub, pour y ranger le certificat.
2. **`app_store_connect_api_key`** : se connecte à App Store Connect avec la clé API (fichier `.p8`). Pas de mot de passe ni de code 2FA.
3. **`match`** : télécharge le certificat de distribution et les profils de l'app **et de ses extensions** depuis votre dépôt `certificates` (chiffré), et les installe. `readonly: true` = le CI ne crée jamais rien, il ne fait que lire.
4. **`update_code_signing_settings`** (une fois par cible : `Runner` + chaque extension) : règle le projet Xcode en signature manuelle avec le bon profil. Uniquement sur la machine GitHub : rien n'est modifié dans votre dépôt.
5. **`build_app`** (alias *gym*) : compile avec Xcode et produit le fichier `.ipa` signé. Avec un flavor, le scheme est le nom du flavor et la configuration `Release-<flavor>`.
6. **`upload_to_testflight`** ou **`upload_to_app_store`** : envoie l'IPA.
   - App Store : remplit « Nouveautés » avec les notes, soumet à la review et publie automatiquement une fois validée.
   - TestFlight : n'attend pas le traitement Apple, sauf si `ios-testflight-changelog` est activé (Apple n'accepte la note qu'une fois le build traité).

---

## `.github/workflows/release.yml` (YAML + shell)

Quatre « jobs » (machines) :

```
version ──┬── android ──┐
          └── ios ──────┴── release
```

`android` et `ios` tournent en même temps. `release` ne tourne que si aucun des deux n'a échoué.

### Job `version` : 4 blocs shell

**« Vérifier les options et les secrets »**
- `one_of` : une petite fonction qui vérifie qu'une option fait partie des valeurs autorisées (ex. `android-track` = internal, alpha, beta ou production).
- `require` : vérifie que chaque secret nécessaire n'est pas vide. `${!v}` veut dire « la valeur de la variable dont le nom est dans v ».
- Pour `ios-extensions`, chaque entrée doit ressembler à `NomCible=bundle.id` (vérifié avec une expression régulière `=~`).
- À la fin, s'il y a au moins une erreur, `exit 1` arrête tout **avant** de lancer un build coûteux.

**« Lire les derniers numéros de build sur les stores »** (si `sync-build-number`)
- Lance les recettes `latest_build_number` ci-dessus pour chaque plateforme choisie et relit leur résultat avec `cat`.
- `$(( a > b ? a : b ))` : garde le plus grand des deux.

**« Incrémenter la version de pubspec.yaml »**
- `grep -E '^version:' pubspec.yaml` : trouve la ligne `version: ...`.
- `sed -E 's/...//'` : enlève `version:`, les espaces et les guillemets, il reste `1.3.2+40`.
- `[[ "$current" =~ ^([0-9]+)\.([0-9]+)... ]]` : vérifie le format et découpe les morceaux (1, 3, 2, 40) dans `BASH_REMATCH`.
- `case "$BUMP" in ... esac` : comme un `switch` en Dart, augmente le bon chiffre.
- Si le store a déjà un numéro plus grand que `pubspec.yaml`, on repart du store.
- `$((build+1))` : un calcul.
- `git ls-remote --tags` : vérifie que le tag n'existe pas déjà sur GitHub.
- `>> "$GITHUB_OUTPUT"` : transmet la nouvelle version aux jobs suivants. **Rien n'est encore écrit dans le dépôt.**

**« Préparer les notes de version »**
- Si vous avez saisi des notes, on les prend telles quelles.
- Sinon : `git tag --list 'v*' --sort=-creatordate | head -n1` trouve le dernier tag de version, puis `git log --pretty='- %s' dernier_tag..HEAD` liste les titres des commits depuis, sans les commits de version (`grep -v`), 15 au maximum.
- `${notes:0:500}` coupe à 500 caractères (limite de Google Play).
- Le texte fait plusieurs lignes : on l'encadre d'un délimiteur aléatoire (`notes<<EOF_xxx ... EOF_xxx`), la façon prévue par GitHub pour transmettre un texte multiligne.

### Job `android` : 3 blocs shell

- **« Installer le keystore »** : `base64 --decode` retransforme le secret texte en fichier `.jks` (dans un dossier temporaire de la machine), puis écrit `android/key.properties`, que Gradle lit pour signer.
- **« Build de l'App Bundle »** (ou `shorebird release android` avec les mêmes options si `shorebird: true`) : `flutter build appbundle --build-name=1.3.3 --build-number=41` (+ `--flavor` et `--target` si renseignés). `args=(...)` est une liste d'arguments à laquelle on ajoute les options facultatives avec `args+=(...)`. La version est passée à Flutter directement, sans modifier le fichier. Comme le nom du `.aab` dépend du flavor, `find` le cherche dans le dossier de sortie.
- **« Envoi sur Google Play »** : écrit la clé JSON du compte de service dans un fichier temporaire, puis lance `bundle exec fastlane android deploy` (la recette Android ci-dessus). `bundle exec` = « lance fastlane avec la version du Gemfile ».
- **« Nettoyage »** : `rm -f` efface les fichiers sensibles, même en cas d'échec (`if: always()`). La machine est de toute façon détruite après le job.

### Job `ios` : 2 ou 3 blocs shell

- **« Build Flutter (sans signature) »** : `flutter build ios --no-codesign ...` (+ `--flavor` / `--target`) prépare le projet (pods, version dans `Generated.xcconfig`) sans signer.
- **« Signature + build Xcode + envoi »** : `bundle exec fastlane ios deploy` (sans Shorebird).
- **Avec Shorebird** : `fastlane ios signing`, puis **« Release Shorebird »** lance `shorebird release ios --export-options-plist=...` et retrouve l'IPA avec `find`, puis `fastlane ios upload_ipa`.

### Job `release` : 1 bloc shell

1. Repart du **commit exact qui a été compilé** (pas d'un commit poussé entre-temps).
2. `sed -i` remplace la ligne `version:` de `pubspec.yaml` par la nouvelle.
3. `git commit` + `git tag` : le tag `v1.3.3+41` pointe sur ce qui a réellement été envoyé aux stores. Le tag est poussé en premier.
4. `git push` sur la branche. Si quelqu'un a poussé pendant le build, `git rebase` rejoue le commit de version par-dessus, puis repousse. Si c'est impossible (branche protégée, conflit), le job l'explique clairement : les apps sont déjà envoyées, il reste juste à corriger la version à la main.

`[skip ci]` dans le message de commit empêche ce commit de relancer d'autres workflows.

---

## `scripts/set-shared-secrets.sh` (shell, à lancer sur votre Mac)

Évite de saisir 8 secrets à la main dans chaque dépôt.

- `set -euo pipefail` : s'arrête à la première erreur (filet de sécurité standard).
- Vérifie que `secrets.env` et `gh` existent, et que les fichiers `.p8` et `.json` indiqués sont bien là.
- `set -a; source ./secrets.env; set +a` : charge vos valeurs depuis `secrets.env`.
- `b64()` : transforme un fichier en texte base64 sur une seule ligne (les secrets GitHub sont du texte).
- `for repo in "$@"` : pour chaque dépôt passé en argument, `gh secret set` pose les 8 secrets.

`secrets.env` est ignoré par git (`.gitignore`) : ne le committez jamais.
