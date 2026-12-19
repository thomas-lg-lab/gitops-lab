#!/bin/sh
# Every app of apps/ runs an image built from its repository's main by the organisation's image workflow, on a
# GitHub-hosted runner: its build provenance attestation says so, and nothing else could have signed one.
# A workflow edited on another branch of an app repository can push a tag to GHCR, edge included, but its image's
# attestation names that branch, or there is none: this check refuses it before Renovate merges the digest here.
# Needs the network and an authenticated gh (GH_TOKEN in CI); scripts/check.sh stays offline.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
OWNER=thomas-lg-lab
SIGNER="$OWNER/.github/.github/workflows/container-image.yml"

failed=0
for overlay in apps/*/kustomization.yaml; do
    [ -f "$overlay" ] || continue
    app="$(basename "$(dirname "$overlay")")"
    name="$(sed -n 's/^ *newName: *//p' "$overlay")"
    digest="$(sed -n -e 's/^ *newTag: *[^@]*@//p' -e 's/^ *digest: *//p' "$overlay")"
    if [ "$name" != "ghcr.io/$OWNER/$app" ] || ! printf '%s\n' "$digest" | grep -Eq '^sha256:[a-f0-9]{64}$'; then
        echo "$app: no ghcr.io/$OWNER/$app image pinned by digest in $overlay" >&2
        failed=1
        continue
    fi
    if gh attestation verify "oci://$name@$digest" --repo "$OWNER/$app" --source-ref refs/heads/main \
        --signer-workflow "$SIGNER" --deny-self-hosted-runners > /dev/null; then
        echo "$app: $digest built from main by $SIGNER"
    else
        echo "$app: $digest has no provenance attestation from main by $SIGNER" >&2
        failed=1
    fi
done
exit "$failed"
