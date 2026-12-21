#!/usr/bin/env bash
# Pose les secrets COMMUNS à toutes les apps (Apple + Google Play) sur chaque dépôt listé.
# Un compte GitHub personnel n'a pas de secrets d'organisation : ce script évite de les saisir N fois.
#
# Usage :
#   1) gh auth login
#   2) remplissez secrets.env (voir plus bas), NE LE COMMITTEZ PAS
#   3) ./set-shared-secrets.sh VOTRE_COMPTE/app1 VOTRE_COMPTE/app2 ...
#
# Contenu attendu de secrets.env (dans le dossier courant) :
#   ASC_KEY_ID=ABC123XYZ
#   ASC_ISSUER_ID=69a6de7e-....
#   ASC_KEY_P8_PATH=$HOME/keys/AuthKey_ABC123XYZ.p8
#   APPLE_TEAM_ID=AB12CD34EF
#   MATCH_GIT_URL=https://github.com/VOTRE_COMPTE/certificates.git
#   MATCH_PASSWORD=...
#   MATCH_GITHUB_USER=VOTRE_COMPTE
#   MATCH_GITHUB_TOKEN=github_pat_...      # PAT avec accès lecture au dépôt certificates
#   PLAY_JSON_PATH=$HOME/keys/play-service-account.json
set -euo pipefail

[ $# -ge 1 ] || { echo "Usage : $0 owner/repo [owner/repo ...]"; exit 1; }
[ -f ./secrets.env ] || { echo "secrets.env introuvable dans le dossier courant"; exit 1; }
command -v gh >/dev/null || { echo "Installez GitHub CLI : brew install gh"; exit 1; }
set -a; source ./secrets.env; set +a
for f in "$ASC_KEY_P8_PATH" "$PLAY_JSON_PATH"; do
  [ -f "$f" ] || { echo "Fichier introuvable : $f"; exit 1; }
done

b64() { base64 < "$1" | tr -d '\n'; }

ASC_KEY_P8_BASE64=$(b64 "$ASC_KEY_P8_PATH")
MATCH_GIT_BASIC_AUTHORIZATION=$(printf '%s:%s' "$MATCH_GITHUB_USER" "$MATCH_GITHUB_TOKEN" | base64 | tr -d '\n')

for repo in "$@"; do
  echo "==> $repo"
  gh secret set ASC_KEY_ID --repo "$repo" --body "$ASC_KEY_ID"
  gh secret set ASC_ISSUER_ID --repo "$repo" --body "$ASC_ISSUER_ID"
  gh secret set ASC_KEY_P8_BASE64 --repo "$repo" --body "$ASC_KEY_P8_BASE64"
  gh secret set APPLE_TEAM_ID --repo "$repo" --body "$APPLE_TEAM_ID"
  gh secret set MATCH_GIT_URL --repo "$repo" --body "$MATCH_GIT_URL"
  gh secret set MATCH_PASSWORD --repo "$repo" --body "$MATCH_PASSWORD"
  gh secret set MATCH_GIT_BASIC_AUTHORIZATION --repo "$repo" --body "$MATCH_GIT_BASIC_AUTHORIZATION"
  gh secret set PLAY_SERVICE_ACCOUNT_JSON --repo "$repo" < "$PLAY_JSON_PATH"
done
echo "OK. Reste à poser, app par app, les 4 secrets ANDROID_* (keystore)."
