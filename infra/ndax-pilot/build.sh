#!/usr/bin/env bash
set -euo pipefail
# Build only committed inputs, including the installer and Compose definition.
root=$(git rev-parse --show-toplevel)
revision=$(git -C "$root" rev-parse --verify "${1:-HEAD}^{commit}")
output=$(realpath -m "${2:?supply a new output directory}")
mkdir -p "$(dirname "$output")"
mkdir "$output"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git -C "$root" archive "$revision" | tar -xf - -C "$tmp"
app=ndax-local/candles:$revision
db=ndax-local/candles-postgres:$revision
postgres='postgres:16@sha256:e17e86066e5ef83e0952a9347f5c792b7ece00972e2aa787a6986f471b3dd3d5'
docker build --build-arg GIT_SHA="$revision" -f "$tmp/infra/compose/Dockerfile" -t "$app" "$tmp"
docker pull "$postgres"
docker tag "$postgres" "$db"
docker save "$app" "$db" | gzip -1 > "$output/images.tar.gz"
cp "$tmp/infra/ndax-pilot/"{compose.yml,install.sh} "$output/"
printf '%s\n' "$revision" > "$output/revision"
(cd "$output" && sha256sum images.tar.gz compose.yml install.sh revision > SHA256SUMS)
sha256sum "$output/SHA256SUMS"
