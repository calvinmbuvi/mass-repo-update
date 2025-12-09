#!/bin/bash
set -euo pipefail
set -x

# ======================
# Config
# ======================
REPO_LIST="repos.txt"
BRANCH_NAME_MASTER="chore/update-skaffold"
BRANCH_NAME_STAGE="chore/update-skaffold-stage"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_DIR="$SCRIPT_DIR/templates"
TARGET_DIR="deployments/cicd_configs"

echo "===> Starting bulk repo updater"
echo "Repo list: $REPO_LIST"
echo "Branches: master → $BRANCH_NAME_MASTER | stage → $BRANCH_NAME_STAGE"
echo "Template dir: $TEMPLATE_DIR"
echo "Target dir: $TARGET_DIR"
echo

# ======================
# Check dependencies
# ======================
echo "===> Checking dependencies..."
command -v gh >/dev/null
command -v git >/dev/null
echo "Dependencies OK"
echo

# ======================
# Main loop
# ======================
while read -r repo; do
  [[ -z "$repo" ]] && continue

  repo_name=$(basename "$repo" .git)
  echo "=== Processing repo: $repo_name ==="

  # Clean clone each time for fresh context
  [[ -d "$repo_name" ]] && rm -rf "$repo_name"
  git clone "$repo"
  cd "$repo_name"

  # --- MASTER WORKFLOW ---
  echo "Fetching and checking out master..."
  git fetch origin
  git checkout master
  git pull origin master

  echo "Creating branch: $BRANCH_NAME_MASTER"
  git checkout -b "$BRANCH_NAME_MASTER" || git checkout "$BRANCH_NAME_MASTER"

  echo "Copying template..."
  mkdir -p "$TARGET_DIR"
  cp -f "$TEMPLATE_DIR/skaffold.yaml" "$TARGET_DIR/skaffold.yaml"

  echo "Updating metadata.name for $repo_name..."
  sed -i -E "s/^(  name:).*/\1 ${repo_name}/" "$TARGET_DIR/skaffold.yaml" || true
  grep "name:" "$TARGET_DIR/skaffold.yaml" || echo "  name: ${repo_name}" >> "$TARGET_DIR/skaffold.yaml"

  git add "$TARGET_DIR/skaffold.yaml"

  if git diff --cached --quiet; then
    echo "No changes detected in $repo_name"
    cd ..
    continue
  fi

  git commit -m "chore: update skaffold.yaml from template"
  git push origin "$BRANCH_NAME_MASTER"

  # Capture commit hash for cherry-pick
  COMMIT_HASH=$(git rev-parse HEAD)
  echo "Captured commit hash: $COMMIT_HASH"

  echo "Creating PR → master..."
  gh pr create --base master --head "$BRANCH_NAME_MASTER" \
    --title "chore: update skaffold.yaml" \
    --body "This PR updates the skaffold.yaml file from the latest template for ${repo_name}." \
    -r "fourth-generation-capital-ltd/devops" \
    || echo "⚠️ Failed to create PR for master."

  # --- STAGE WORKFLOW ---
  echo "Preparing to cherry-pick onto stage..."
  git fetch origin stage
  git checkout stage
  git pull origin stage

  echo "Creating stage branch: $BRANCH_NAME_STAGE"
  git checkout -b "$BRANCH_NAME_STAGE" || git checkout "$BRANCH_NAME_STAGE"

  echo "Cherry-picking commit $COMMIT_HASH..."
  if ! git cherry-pick "$COMMIT_HASH"; then
    echo "⚠️ Conflict detected. Overwriting with template version."
    cp -f "$TEMPLATE_DIR/skaffold.yaml" "$TARGET_DIR/skaffold.yaml"
    sed -i -E "s/^(  name:).*/\1 ${repo_name}/" "$TARGET_DIR/skaffold.yaml" || true
    git add "$TARGET_DIR/skaffold.yaml"
    git commit -m "chore: update skaffold.yaml from template (conflict resolved)"
  fi

  echo "Pushing stage branch..."
  git push origin "$BRANCH_NAME_STAGE"

  echo "Creating PR → stage..."
  gh pr create --base stage --head "$BRANCH_NAME_STAGE" \
    --title "chore: update skaffold.yaml (cherry-picked from master)" \
    --body "This PR cherry-picks the skaffold.yaml update from master (${COMMIT_HASH}) for ${repo_name}." \
    -r "fourth-generation-capital-ltd/devops" \
    || echo "⚠️ Failed to create PR for stage."

  cd ..
  echo "=== Finished repo: $repo_name ==="
  echo
done < "$REPO_LIST"

echo "===> ✅ All repos processed!"
