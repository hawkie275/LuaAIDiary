#!/usr/bin/env bash
# No Docker daemon operations: exercise publication/recovery hold boundaries.
set -Eeuo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
source "$ROOT/scripts/infra-update.sh"
STATE=$(mktemp -d)
trap 'rm -rf "$STATE"' EXIT
calls=$STATE/calls
touch "$calls"
docker() {
    printf '%s\n' "$*" >> "$calls"
    case "$*" in
        'image inspect luaaidiary-update:fixture-web --format {{.Id}}') echo "${actual:-sha256:old}";;
        'image rm luaaidiary-update:fixture-web') [[ ${remove_fail:-no} == no ]];;
        *) echo "Unexpected Docker command: $*" >&2; return 1;;
    esac
}
journal() {
    jq -n --arg phase "$1" '{phase:$phase,temporary_image_tags:{"luaaidiary-update:fixture-web":"sha256:old"}}' > "$STATE/transaction.json"
    : > "$calls"
}
for state in prepared stopping offline restored validated switching recovering publishing publishing-recovery; do
    journal "$state"
    release_image_holds
    [[ ! -s $calls ]]
done
echo 'PASS incomplete/failed update and recovery retain holds, including publication failure'
journal complete
release_image_holds
grep -qx 'image rm luaaidiary-update:fixture-web' "$calls"
[[ $(wc -l < "$calls") == 2 ]]
echo 'PASS completion removes only the temporary tag, never an image ID or active reference'
journal complete
actual=sha256:changed
release_image_holds
! grep -q '^image rm' "$calls"
unset actual
echo 'PASS changed tag left untouched'
journal complete
remove_fail=yes
release_image_holds 2> "$STATE/warning"
grep -q 'manual review required' "$STATE/warning"
unset remove_fail
echo 'PASS cleanup failure warns without invalidating successful publication'
printf '{"phase":"complete"}\n' > "$STATE/transaction.json"
: > "$calls"
release_image_holds
[[ ! -s $calls ]]
echo 'PASS legacy journals do not remove existing retained tags'
# Execute the real recovery control flow with side effects stubbed.
journal switching
jq '. + {transaction:"fixture",backup:$backup,old:{db:{Image:"sha256:pg",Mounts:[{Destination:"/var/lib/postgresql",Name:"old-pg"}],Config:{Env:["PGDATA=/var/lib/postgresql/old"]}},valkey:{Image:"sha256:vk",Mounts:[{Destination:"/data",Name:"old-vk"}]},web:{Image:"sha256:old"}}}' \
    --arg backup "$STATE" "$STATE/transaction.json" > "$STATE/recovery-fixture"
mv "$STATE/recovery-fixture" "$STATE/transaction.json"
printf '{}\n' > "$STATE/config-identity.json"
compose() {
    if [[ $1 == config ]]; then echo '{}'; return; fi
    [[ $(jq -r .phase "$STATE/transaction.json") != complete ]]
    [[ ! -s $calls ]]
    if [[ ${recovery_fail:-no} == yes && $* == *web ]]; then return 1; fi
}
service() { echo null; }
pin_compose() { :; }
docker() {
    if [[ $1 == inspect ]]; then return 1; fi
    printf '%s\n' "$*" >> "$calls"
    if [[ $1 == image && $2 == inspect ]]; then echo sha256:old; fi
}
COMPOSE=()
cp "$STATE/transaction.json" "$STATE/before-recovery"
set +e
( set -e; recovery_fail=yes; recover )
status=$?
set -e
[[ $status != 0 ]]
[[ $(jq -r .phase "$STATE/transaction.json") == publishing-recovery && ! -s $calls ]]
cp "$STATE/before-recovery" "$STATE/transaction.json"
recover
[[ $(jq -r .phase "$STATE/transaction.json") == complete ]]
grep -qx 'image rm luaaidiary-update:fixture-web' "$calls"
[[ $(jq -r .WEB_IMAGE "$STATE/active.json") == sha256:old ]]
echo 'PASS real recovery flow releases holds only on success and restores old image pins'
