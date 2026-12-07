#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
sha256sum -c SHA256SUMS
revision=$(cat revision)
[[ "$revision" =~ ^[0-9a-f]{40}$ ]]
state=$(realpath -m "${1:?supply the same absolute state directory for every install or upgrade}")
mkdir -p "$state"
exec 9>"$state/install.lock"
flock -n 9 || { echo 'Another pilot install is running' >&2; exit 1; }
if [[ ! -e "$state/secrets.env" ]]; then
  existing=$(docker volume ls -q --filter label=com.docker.compose.project=ndax-web-pilot)
  if [[ -n "$existing" ]]; then
    echo 'Pilot volumes already exist. Restore the original secrets.env before continuing.' >&2
    exit 1
  fi
  secrets=$(mktemp "$state/.secrets.XXXXXX")
  trap 'rm -f "$secrets"' EXIT
  for key in POSTGRES_PASSWORD POSTGRES_APP_PASSWORD BETTER_AUTH_SECRET ENCRYPTION_KEY SCREEN_PROXY_SECRET; do
    value=$(openssl rand -hex 32)
    printf '%s=%s\n' "$key" "$value"
  done > "$secrets"
  mv "$secrets" "$state/secrets.env"
fi
docker load -i images.tar.gz
export NDAX_REVISION="$revision"
for name in candles candles-postgres; do
  docker image inspect "ndax-local/$name:$revision" >/dev/null
done
# Use only our generated settings and explicit Compose file.
unset POSTGRES_PASSWORD POSTGRES_APP_PASSWORD BETTER_AUTH_SECRET ENCRYPTION_KEY SCREEN_PROXY_SECRET
docker compose -p ndax-web-pilot --env-file "$state/secrets.env" -f compose.yml up -d --no-build --pull never --wait --wait-timeout 300
printf '%s\n' "$revision" > "$state/.revision.pending"
mv "$state/.revision.pending" "$state/installed-revision"
