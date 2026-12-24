#!/bin/bash
# Build a deployment kit (tar.gz) for installing/moving ICM to another docker host.
#   ./deployment-kit/make-kit.sh                        config + scripts only (image built on target)
#   ./deployment-kit/make-kit.sh --with-image           + ICM and PostgreSQL images (offline host)
#   ./deployment-kit/make-kit.sh --with-db-dump FILE    + pg_dump (.sql.gz) restored by install.sh on an empty DB
# Output: dist/inspire-icm-kit-<image tag>-YYYYMMDD-HHMMSS.tar.gz (+ .sha256). Never includes .env.
set -euo pipefail
cd "$(dirname "$0")/.."

WITH_IMAGE=0
DUMP=""
while [ $# -gt 0 ]; do
    case "$1" in
        --with-image)   WITH_IMAGE=1 ;;
        --with-db-dump) DUMP="${2:?--with-db-dump needs a .sql.gz file}"; shift ;;
        *) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
    esac
    shift
done

# Images as compose resolves them (.env ICM_IMAGE_TAG wins); dummy values satisfy the :? checks
images() {
    CX_LIC_SERVER=x DB_NAME=x DB_USER=x DB_PASS=x ICM_USER=x ICM_PASS=x \
        docker compose config --images | sort -u
}
ICM_IMAGE=$(images | grep '/inspire/icm:')
TAG=${ICM_IMAGE##*:}

NAME="inspire-icm-kit-$TAG-$(date +%Y%m%d-%H%M%S)"
STAGE="dist/$NAME"
mkdir -p "$STAGE"
trap 'rm -rf "$STAGE"' EXIT

for f in docker-compose.yaml icm-init.sh build-image.sh .env.example README.md; do
    tr -d '\r' < "$f" > "$STAGE/$f"
done
tr -d '\r' < deployment-kit/install.sh > "$STAGE/install.sh"
tr -d '\r' < deployment-kit/DEPLOY.md  > "$STAGE/DEPLOY.md"
chmod 755 "$STAGE"/*.sh
{
    echo "kit=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
    echo "icm_image=$ICM_IMAGE"
} > "$STAGE/VERSION"

if [ "$WITH_IMAGE" = 1 ]; then
    # shellcheck disable=SC2046  # image names contain no spaces
    echo "Saving images: $(images | tr '\n' ' ')"
    # shellcheck disable=SC2046
    docker save $(images) | gzip -1 > "$STAGE/images.tar.gz"
fi

if [ -n "$DUMP" ]; then
    [ -f "$DUMP" ] || { echo "Dump not found: $DUMP" >&2; exit 1; }
    gzip -t "$DUMP" || { echo "Not a valid gzip: $DUMP" >&2; exit 1; }
    cp "$DUMP" "$STAGE/db-dump.sql.gz"
fi

(cd "$STAGE" && find . -maxdepth 1 -type f -printf '%P\0' | sort -z | xargs -0 sha256sum > ../SHA256SUMS.tmp \
    && mv ../SHA256SUMS.tmp SHA256SUMS)
tar -C dist -czf "dist/$NAME.tar.gz" "$NAME"
(cd dist && sha256sum "$NAME.tar.gz" > "$NAME.tar.gz.sha256")
echo "Kit: dist/$NAME.tar.gz ($(du -h "dist/$NAME.tar.gz" | cut -f1))"
[ -n "$DUMP" ] && echo "NOTE: kit contains the ICM database - store/transfer it privately."
exit 0
