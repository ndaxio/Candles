# NDAX web pilot

The NDAX workflow builds Linux amd64 API, worker, and web services from the selected fork commit. Its bundle includes digest-pinned PostgreSQL 16. The build needs public Node, Debian, npm and PostgreSQL dependencies. The installer only loads the two bundled images. Updates use the same installer and persistent Docker volumes. One pilot per Linux Docker host is supported.

Run **NDAX web pilot** in the fork's Actions tab. For subsequent releases, provide the previous successful run ID to verify an upgrade from the deployed release. Without a previous run the job verifies a clean install of the parent commit and an upgrade to the selected commit. The verification runner disables Docker registry access before either install. Only a passing job produces the artifact named `ndax-web-pilot`.

Download that artifact from the approved NDAX run and extract it on a dedicated Linux amd64 host with Docker Engine, Compose v2 with `--wait`, Bash, OpenSSL, flock and GNU coreutils. Compare the SHA-256 of `SHA256SUMS` to the value in the NDAX build log, then verify the files **before** running the installer.

```bash
sha256sum SHA256SUMS
sha256sum -c SHA256SUMS
bash install.sh /var/lib/ndax-web-pilot
```

Use a writable state directory and keep the same path for each upgrade. Back up that directory and the PostgreSQL and application volumes before upgrading. An unsuccessful upgrade may already have applied migrations. Restore the matching backups and previous bundle if recovery is needed.

To obtain the initial private account link, run this on the pilot host from the installed bundle:

```bash
NDAX_REVISION=$(cat revision) docker compose -p ndax-web-pilot --env-file /var/lib/ndax-web-pilot/secrets.env -f compose.yml exec -T api node dist/cli/first-account-link.js
```

Open the link on the host or forward port 5173 over SSH and open it locally. The pilot uses a loopback origin and closed registration. Configure a model through the web interface. Bot computers and the in-app deployment updater are unavailable. Runtime calls to a configured model or connector still require network access.
