#!/bin/bash
# shellcheck disable=SC2015  # ok/warn/fail always return 0, so "A && ok || fail" is a safe if/else
# Install / upgrade ICM (PostgreSQL + icm-init + ICM) from an extracted deployment kit. Run on the docker host.
#   ./install.sh            preflight, prepare .env, load images, restore DB dump (empty DB only), start, verify
#   ./install.sh --check    preflight checks only (changes nothing)
# Idempotent: safe to re-run. If ICM is running, the DB is dumped to backup/ before recreating. Never prints .env values.
set -euo pipefail
cd "$(dirname "$0")"

CHECK_ONLY=0
for a in "$@"; do
    case "$a" in
        --check) CHECK_ONLY=1 ;;
        *) sed -n '3,6p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
    esac
done

ok()   { echo "  [ok]   $*"; }
warn() { echo "  [warn] $*"; }
fail() { echo "  [FAIL] $*"; FAILED=1; }
envval() { sed -n "s/^$1=[\"']\{0,1\}\([^\"']*\).*/\1/p" .env 2>/dev/null | tail -1 || true; }
FAILED=0
ENV_OK=0

echo "== Preflight"
[ -f SHA256SUMS ] && { sha256sum --quiet -c SHA256SUMS 2>/dev/null && ok "kit checksums" || fail "kit checksums mismatch (corrupt transfer?)"; }
command -v docker >/dev/null && ok "docker $(docker version -f '{{.Server.Version}}' 2>/dev/null)" || fail "docker not installed / no access (add user to docker group)"
docker compose version >/dev/null 2>&1 && ok "docker compose v2" || fail "docker compose v2 plugin missing"
docker network inspect quadientnet >/dev/null 2>&1 && ok "network quadientnet (License Manager)" \
    || fail "network quadientnet missing - install/start the License Manager (quadient-17-lm-0f73b823) first"

if [ ! -f .env ]; then
    if [ "$CHECK_ONLY" = 0 ]; then
        cp .env.example .env
        chmod 600 .env
        fail ".env created from .env.example - fill CX_LIC_SERVER, DB_*, ICM_USER, ICM_PASS then re-run"
    else
        fail ".env missing - run ./install.sh once to create it from .env.example, then fill it"
    fi
else
    chmod 600 .env
    ENV_OK=1
    for k in CX_LIC_SERVER DB_NAME DB_USER DB_PASS ICM_USER ICM_PASS; do
        [ -n "$(envval $k)" ] && ok "$k set" || { fail "$k empty in .env"; ENV_OK=0; }
    done
    [ "$(envval ICM_USER)" = "admin" ] && warn "ICM_USER=admin cannot get its password from .env (ICM creates admin/pass itself) - prefer another name"
fi

RUNNING=$(docker ps -q -f "name=^inspire-icm$" 2>/dev/null || true)
HTTP_PORT=$(envval ICM_HTTP_PORT); HTTP_PORT=${HTTP_PORT:-8091}
if [ -z "$RUNNING" ] && command -v ss >/dev/null; then
    for p in 30353 "$HTTP_PORT"; do
        ss -ltnH "sport = :$p" | grep -q . && fail "port $p already in use (another ICM running?)" || true
    done
    [ "$FAILED" = 0 ] && ok "ports 30353 $HTTP_PORT free"
fi

if [ "$ENV_OK" = 1 ]; then
    if docker compose config -q 2>/dev/null; then
        ok "docker-compose.yaml valid"
        for img in $(docker compose config --images | sort -u); do
            if docker image inspect "$img" >/dev/null 2>&1; then
                ok "image $img"
            elif [ -f images.tar.gz ]; then
                ok "image $img (will be loaded from images.tar.gz)"
            elif [[ "$img" == */inspire/icm:* ]]; then
                fail "image $img missing - build it: ./build-image.sh <InstallerPackage-*-Linux64.zip> --accept-eula"
            else
                warn "image $img not present (will be pulled)"
            fi
        done
    else
        fail "docker compose config failed: $(docker compose config -q 2>&1 | head -1)"
    fi
fi

[ -f db-dump.sql.gz ] && ok "db-dump.sql.gz present (restored only into an empty DB)"
if [ -n "$RUNNING" ]; then
    ok "inspire-icm running - will back up DB and recreate"
    CUR_IMG=$(docker inspect -f '{{.Image}}' inspire-icm 2>/dev/null || true)
    NEW_IMG=$([ "$ENV_OK" = 1 ] && docker compose config --images 2>/dev/null | grep '/inspire/icm:' | head -1 || true)
    ver() { docker image inspect -f '{{index .Config.Labels "com.quadient.version"}}-{{index .Config.Labels "com.quadient.revision"}}' "$1" 2>/dev/null || echo "?"; }
    if [ -n "$NEW_IMG" ] && docker image inspect "$NEW_IMG" >/dev/null 2>&1 && [ "$(ver "$CUR_IMG")" != "$(ver "$NEW_IMG")" ]; then
        warn "ICM version change $(ver "$CUR_IMG") -> $(ver "$NEW_IMG"): ICM upgrades the DB storage on start and it cannot be rolled back (keep the backup); pin ICM_IMAGE_TAG in .env to stay"
    fi
fi

if [ "$FAILED" != 0 ]; then echo "Preflight failed - fix the items above and re-run."; exit 1; fi
[ "$CHECK_ONLY" = 1 ] && { echo "Preflight OK (check only)."; exit 0; }

DB_USER=$(envval DB_USER)
DB_NAME=$(envval DB_NAME)
psql_db() { docker exec -i postgres-db psql -q -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME" "$@"; }

echo "== Install"
if [ -f images.tar.gz ]; then
    echo "Loading images.tar.gz"
    gunzip -c images.tar.gz | docker load
fi

if [ -n "$RUNNING" ]; then
    mkdir -p backup && chmod 700 backup
    f="backup/icm-before-install-$(date +%Y%m%d-%H%M%S).sql.gz"
    docker exec postgres-db pg_dump -U "$DB_USER" -d "$DB_NAME" </dev/null | gzip > "$f"
    chmod 600 "$f"
    echo "DB backup: $f"
fi

docker compose up -d postgres-db
for _ in $(seq 1 30); do
    [ "$(docker inspect -f '{{.State.Health.Status}}' postgres-db 2>/dev/null)" = healthy ] && break
    sleep 2
done
[ "$(docker inspect -f '{{.State.Health.Status}}' postgres-db)" = healthy ] || { echo "postgres-db not healthy"; exit 1; }

if [ -f db-dump.sql.gz ]; then
    if [ "$(psql_db -Atc "SELECT to_regclass('public.vcs') IS NOT NULL" </dev/null)" = t ]; then
        echo "DB already contains table vcs - db-dump.sql.gz NOT restored"
    else
        echo "Restoring db-dump.sql.gz into empty DB"
        gunzip -c db-dump.sql.gz | psql_db
    fi
fi

docker compose up -d
echo "Waiting for inspire-icm to become healthy (max 5 min)"
status=""
for _ in $(seq 1 60); do
    status=$(docker inspect -f '{{.State.Health.Status}}' inspire-icm 2>/dev/null || true)
    [ "$status" = healthy ] && break
    sleep 5
done

echo "== Verify"
docker compose logs icm-init 2>/dev/null | grep 'icm-init:' | tail -3 | sed 's/^/  /'
if [ "$status" = healthy ]; then
    ok "inspire-icm healthy"
else
    fail "inspire-icm not healthy (status: ${status:-none}) - see: docker compose logs icm-init inspire-icm"
fi
code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$HTTP_PORT/isready" || true)
[ "$code" = 200 ] && ok "/isready 200 on 127.0.0.1:$HTTP_PORT" || warn "/isready on 127.0.0.1:$HTTP_PORT returned ${code:-no answer} (ICM_HTTP_BIND not 127.0.0.1/0.0.0.0?)"
docker compose logs inspire-icm 2>/dev/null | grep -qi 'Insecure default password' \
    && warn "ICM still has admin/pass - disable or change admin in ICM Administrator (README: User ของ ICM)" || true
[ "$FAILED" = 0 ] || exit 1
touch .installed
echo "Done."
