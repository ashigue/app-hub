# Checklist des secrets et mise en place

Tous les secrets se posent **dans le dépôt de votre app** (jamais dans le hub). Le hub ne contient ni secret, ni identifiant d'app.

## Étape 0 : choisir comment appeler le hub

- **Le plus simple** : appelez directement `ashigue/app-hub/.github/workflows/release.yml@v1` (c'est ce que fait le modèle `templates/.github/workflows/release.yml`).
- **Pour garder la main sur les mises à jour** : forkez le dépôt, posez votre propre tag `v1` et remplacez `ashigue/app-hub` par `VOTRE_COMPTE/app-hub` dans le workflow appelant. Si votre fork est privé : **Settings → Actions → General → Access** → « Accessible from repositories owned by the user VOTRE_COMPTE ».
- Pour un maximum de sécurité, épinglez un commit précis (`@<sha>`) plutôt qu'un tag.

---

## Étape 1 : Apple (commun à toutes les apps)

### 1a. Clé API App Store Connect — 3 secrets

- [ ] App Store Connect → **Utilisateurs et accès → Intégrations → App Store Connect API** → Clés d'équipe → **Générer** (rôle **App Manager**).
- [ ] Télécharger le fichier `AuthKey_XXXXXX.p8` (**téléchargeable une seule fois**, rangez-le bien).
- [ ] Noter le **Key ID** et l'**Issuer ID** (affiché en haut de la page).

| Secret | Valeur |
|---|---|
| `ASC_KEY_ID` | Key ID (ex. `ABC123XYZ`) |
| `ASC_ISSUER_ID` | Issuer ID (UUID) |
| `ASC_KEY_P8_BASE64` | `base64 -i AuthKey_XXXXXX.p8 \| tr -d '\n'` |

### 1b. Team ID — 1 secret

- [ ] developer.apple.com → **Account → Membership details** → Team ID.

| Secret | Valeur |
|---|---|
| `APPLE_TEAM_ID` | ex. `AB12CD34EF` |

### 1c. match (certificats + profils partagés) — 3 secrets

match range le certificat de distribution et les profils dans un **dépôt Git privé chiffré**, réutilisé par toutes les apps.

- [ ] Créer un dépôt GitHub **privé vide**, ex. `VOTRE_COMPTE/certificates`.
- [ ] Choisir une **phrase de passe match** (elle chiffre le dépôt, gardez-la dans un gestionnaire de mots de passe).
- [ ] Créer un **token GitHub fine-grained** avec accès *Contents: Read* au seul dépôt `certificates`.
- [ ] Sur votre Mac, installer fastlane une fois (`brew install fastlane`), puis, depuis n'importe quel dossier (une fois par app, pour créer son profil) :
  ```bash
  fastlane match appstore \
    --app_identifier com.example.monapp \
    --git_url https://github.com/VOTRE_COMPTE/certificates.git
  ```
  La première fois, match crée le certificat de distribution ; ensuite il ne crée que le profil de l'app.
  ⚠️ Apple limite le nombre de certificats de distribution. Si vous en avez déjà un que vous voulez garder, utilisez `fastlane match import` à la place.

| Secret | Valeur |
|---|---|
| `MATCH_GIT_URL` | `https://github.com/VOTRE_COMPTE/certificates.git` |
| `MATCH_PASSWORD` | la phrase de passe match |
| `MATCH_GIT_BASIC_AUTHORIZATION` | `printf 'VOTRE_COMPTE:TOKEN' \| base64` |

---

## Étape 2 : Google Play

### 2a. Compte de service (commun à toutes les apps) — 1 secret

- [ ] Google Cloud Console → créer (ou choisir) un projet → activer **Google Play Android Developer API**.
- [ ] **IAM → Comptes de service → Créer** → puis **Clés → Ajouter une clé → JSON** (fichier téléchargé).
- [ ] Play Console → **Utilisateurs et autorisations → Inviter un utilisateur** → l'e-mail du compte de service → donner l'accès aux apps (au minimum « Publier des versions » sur les pistes de test et de production).
- [ ] Les droits peuvent mettre jusqu'à 24 h à être actifs.
- [ ] Le hub lit aussi le dernier numéro de build sur chaque piste : le compte de service doit pouvoir **voir les informations de l'app** (inclus dans les droits de publication).

| Secret | Valeur |
|---|---|
| `PLAY_SERVICE_ACCOUNT_JSON` | contenu complet du fichier JSON |

### 2b. Keystore d'envoi (par app) — 4 secrets

Si l'app est déjà sur Play, **réutilisez le keystore existant** (la clé d'importation / upload key). Sinon, créez-en un :
```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

- [ ] Intégrer `signing-snippet.gradle.kts` dans `android/app/build.gradle.kts`.
- [ ] Ajouter `android/key.properties` et `*.jks` au `.gitignore`.

| Secret | Valeur |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -i upload-keystore.jks \| tr -d '\n'` |
| `ANDROID_KEYSTORE_PASSWORD` | mot de passe du keystore |
| `ANDROID_KEY_ALIAS` | ex. `upload` |
| `ANDROID_KEY_PASSWORD` | mot de passe de la clé |

- [ ] **App jamais publiée sur Play** : le tout premier AAB doit être envoyé à la main dans la Play Console, et `android-release-status: draft` tant que la fiche n'est pas validée.

---

## Étape 2 bis : Shorebird (seulement si l'app utilise le code push) — 1 secret

Si vos apps utilisent [Shorebird](https://shorebird.dev), la version envoyée aux stores doit être créée par `shorebird release`, sinon vos futurs patchs ne pourront pas la cibler. Avec `shorebird: true`, le hub s'en charge.

- [ ] Console Shorebird → **Account → API Keys → Create API Key** (ou un compte de service, plus robuste pour un CI partagé). La clé n'est affichée qu'une fois.
- [ ] Dans le workflow appelant : `shorebird: true` et `flutter-version:` égale à la version de Flutter que vous utilisez avec Shorebird.

| Secret | Valeur |
|---|---|
| `SHOREBIRD_TOKEN` | la clé API Shorebird |

Les anciens jetons `shorebird login:ci` ne fonctionnent plus depuis le 1er octobre 2026.

---

## Étape 3 : ajouter les secrets

**Le plus rapide (8 secrets communs, toutes les apps d'un coup)** : remplissez `secrets.env` comme indiqué en tête de `scripts/set-shared-secrets.sh`, puis :
```bash
./set-shared-secrets.sh VOTRE_COMPTE/app1 VOTRE_COMPTE/app2 VOTRE_COMPTE/app3
```

**Les 4 secrets Android par app** :
```bash
gh secret set ANDROID_KEYSTORE_BASE64 --repo VOTRE_COMPTE/app1 --body "$(base64 -i upload-keystore.jks | tr -d '\n')"
gh secret set ANDROID_KEYSTORE_PASSWORD --repo VOTRE_COMPTE/app1
gh secret set ANDROID_KEY_ALIAS --repo VOTRE_COMPTE/app1 --body upload
gh secret set ANDROID_KEY_PASSWORD --repo VOTRE_COMPTE/app1
```
(sans `--body`, `gh` demande la valeur sans l'afficher)

**À la main** : dépôt de l'app → **Settings → Secrets and variables → Actions → New repository secret**.

---

## Étape 4 : brancher une app

- [ ] Copier `templates/.github/workflows/release.yml` dans l'app (même chemin) et adapter `ios-bundle-id` et `android-package-name`. C'est le seul fichier à ajouter (plus la signature Android).
- [ ] Vérifier que `pubspec.yaml` a bien une ligne `version: x.y.z+n`.
- [ ] Le hub repart automatiquement du plus grand numéro de build déjà présent sur les stores (`sync-build-number`, activé par défaut).
- [ ] Si la branche principale est protégée : autoriser `github-actions[bot]` à pousser, sinon l'étape commit + tag échouera (les apps seront quand même envoyées).
- [ ] **Si un envoi échoue** : rien n'est committé. Relancez avec le même type de version. Si une plateforme a réussi et l'autre échoué, relancez **seulement celle qui a échoué** (`platforms`) pour ne pas publier deux fois. Le numéro de build repartira de toute façon au-dessus de ce que les stores ont déjà reçu.
- [ ] Premier essai conseillé : `platforms: android`, piste `internal` ; puis `ios` vers `testflight`.

## Limites connues

- iOS avec extension (widget, notification service) : créez son profil avec match (`--app_identifier com.example.monapp,com.example.monapp.widget`) et déclarez-la dans `ios-extensions`.
- Les métadonnées et captures des stores ne sont pas envoyées : seuls les binaires partent.
- Apple exige Xcode 26 / SDK iOS 26 depuis le 28 avril 2026 : le hub utilise le runner `macos-26` avec la dernière Xcode stable.
