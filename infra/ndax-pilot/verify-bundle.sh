#!/usr/bin/env bash
set -euo pipefail
cd "${1:?bundle directory required}"
digest=${2:?trusted build digest required}
revision=${3:?expected revision required}
[[ "$digest" =~ ^[0-9a-f]{64}$ && "$revision" =~ ^[0-9a-f]{40}$ ]]
expected=(SHA256SUMS compose.yml images.tar.gz install.sh revision)
shopt -s dotglob nullglob
files=(*)
[[ "${#files[@]}" == "${#expected[@]}" ]]
for file in "${expected[@]}"; do
  [[ -f "$file" && ! -L "$file" ]]
done
printf '%s  SHA256SUMS\n' "$digest" | sha256sum --check --status
# Recompute the manifest over the exact four release files, in build.sh order.
sha256sum images.tar.gz compose.yml install.sh revision | cmp - SHA256SUMS
printf '%s\n' "$revision" | cmp - revision
