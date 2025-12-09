#!/bin/bash
set -euo pipefail

REPO_LIST="repos.txt"
OUTPUT_FILE="pr-tracker.csv"

echo "Generating PR tracker from $REPO_LIST ..."
echo "Service,PRs Link,Merge Status" > "$OUTPUT_FILE"

while read -r repo; do
  # Skip empty or comment lines
  [[ -z "$repo" || "$repo" =~ ^# ]] && continue

  repo_name=$(basename "$repo" .git)
  pr_url="https://github.com/fourth-generation-capital-ltd/${repo_name}/pulls"

  echo "${repo_name},${pr_url},Pending" >> "$OUTPUT_FILE"
done < "$REPO_LIST"

echo "✅ Done! Tracker saved to $OUTPUT_FILE"
echo
echo "Sample:"
head -n 5 "$OUTPUT_FILE"
