#!/bin/bash
# One-shot ICM initialisation (service icm-init in docker-compose.yaml).
# Creates the ICM administrator ICM_USER with the password in /run/secrets/icm_pass
# using ICM's documented -insertadminname/-insertadminpassword (ICM inserts the
# user and exits). Idempotent: "already exists" counts as success, and a marker
# file in quadient-data skips the run next time, so `docker compose up` never
# starts a second ICM next to a running one (the license allows only one).
set -u

marker="${DESIGNER_DATA}/icm/.icm-init-${DB_NAME}-${ICM_USER}"
pass_file=/run/secrets/icm_pass

if [ -e "$marker" ]; then
    echo "icm-init: already initialised (${marker}), skipping"
    exit 0
fi
if [ ! -r "$pass_file" ]; then
    echo "icm-init: ${pass_file} is not readable (set ICM_PASS in .env)" >&2
    exit 1
fi

pass=$(tr -d '\r\n' < "$pass_file")
case "${ICM_USER}${pass}" in
    *[[:space:]]*)
        echo "icm-init: ICM_USER/ICM_PASS must not contain spaces" >&2
        exit 1
        ;;
esac
if [ "$ICM_USER" = "admin" ]; then
    echo "icm-init: WARNING ICM_USER=admin already exists in ICM; its password cannot be set here." >&2
    echo "icm-init:          use another name, or change the admin password in ICM Administrator." >&2
fi

params=$(mktemp)
log=$(mktemp)
trap 'rm -f "$params" "$log"' EXIT
printf -- '-insertadminname %s -insertadminpassword %s\n' "$ICM_USER" "$pass" > "$params"
unset pass

# init.sh reads SECURED_PARAMS_FILE and stores the parameters encrypted in InspireICM.config
SECURED_PARAMS_FILE="$params" /init.sh InspireICM 2>&1 | tee "$log"

if grep -q "${ICM_USER} inserted\." "$log"; then
    result="created"
elif grep -q "User '${ICM_USER}' already exists" "$log"; then
    result="already exists"
else
    echo "icm-init: failed to create user '${ICM_USER}' (see log above, e.g. password policy)" >&2
    exit 1
fi

mkdir -p "$(dirname "$marker")"
date -u '+%Y-%m-%dT%H:%M:%SZ' > "$marker"
echo "icm-init: user '${ICM_USER}' ${result}"
