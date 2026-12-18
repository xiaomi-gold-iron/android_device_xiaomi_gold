#!/system/bin/sh
#
# One-shot per-boot Play Integrity fingerprint fetcher for Pixel 10 (frankel_beta).
# Stores the fetched values purely in runtime system properties (no files written).
#

MODEL="Pixel 10"
PRODUCT="frankel_beta"
DEVICE="frankel"
MANUFACTURER="Google"
INITIAL_SDK="36"

log_msg() {
    /system/bin/log -t PIFUpdater -p i "$1"
}

log_err() {
    /system/bin/log -t PIFUpdater -p e "$1"
}

# Strictly once per boot
if [ "$(getprop sys.pif.fetched)" = "1" ]; then
    exit 0
fi

mark_done() {
    setprop sys.pif.fetched 1
}
trap mark_done EXIT

# Wait cleanly for network connectivity with bounded backoff (~86s max)
NET_READY=0
for wait_s in 0 3 5 8 10 15 20 25; do
    if [ "$wait_s" -gt 0 ]; then
        sleep "$wait_s"
    fi
    if curl --connect-timeout 5 --max-time 8 -fsSI https://flash.android.com >/dev/null 2>&1; then
        NET_READY=1
        break
    fi
done

if [ "$NET_READY" -ne 1 ]; then
    log_msg "No internet connectivity after boot wait; keeping built-in Pixel 10 fallback"
    exit 0
fi

# Extract Flash Station API key purely in memory
FLASH_KEY="$(curl --connect-timeout 10 --max-time 20 -fsSL https://flash.android.com 2>/dev/null \
    | grep -o '<body data-client-config=.*' \
    | head -n 1 \
    | cut -d';' -f2 \
    | cut -d'&' -f1)"

if [ -z "$FLASH_KEY" ]; then
    log_err "Failed to extract Flash Station API key; keeping built-in fallback"
    exit 0
fi

# Fetch latest Pixel 10 Canary build block purely in memory
CANARY_BLOCK="$(curl --connect-timeout 10 --max-time 25 -fsSL -H 'Referer: https://flash.android.com' \
    "https://content-flashstation-pa.googleapis.com/v1/builds?product=$PRODUCT&key=$FLASH_KEY" 2>/dev/null \
    | toybox tac \
    | grep -m1 -A13 '"canary": true')"

ID="$(printf '%s\n' "$CANARY_BLOCK" | grep 'releaseCandidateName' | head -n 1 | cut -d'"' -f4)"
INCREMENTAL="$(printf '%s\n' "$CANARY_BLOCK" | grep 'buildId' | head -n 1 | cut -d'"' -f4)"
CANARY_ID="$(printf '%s\n' "$CANARY_BLOCK" | grep '"id"' | head -n 1 \
    | sed -e 's;.*canary-\(.*\)".*;\1;' -e 's;^\(.\{4\}\);\1-;')"

if [ -z "$ID" ] || [ -z "$INCREMENTAL" ]; then
    log_err "Failed to fetch valid Pixel 10 Canary build info; keeping built-in fallback"
    exit 0
fi

FINGERPRINT="google/$PRODUCT/$DEVICE:CANARY/$ID/$INCREMENTAL:user/release-keys"

# Validate format and Android system property max length (<92 chars)
if ! printf '%s' "$FINGERPRINT" | grep -qE '^google/frankel_beta/frankel:CANARY/[A-Za-z0-9._-]+/[0-9]+:user/release-keys$' \
    || [ "${#FINGERPRINT}" -ge 92 ]; then
    log_err "Fetched invalid or oversized fingerprint: $FINGERPRINT"
    exit 0
fi

SECURITY_PATCH=""
if [ -n "$CANARY_ID" ]; then
    SECURITY_PATCH="$(curl --connect-timeout 10 --max-time 20 -fsSL https://source.android.com/docs/security/bulletin/pixel 2>/dev/null \
        | grep "<td>$CANARY_ID" \
        | head -n 1 \
        | sed 's;.*<td>\(.*\)</td>;\1;')"
fi

if ! printf '%s' "$SECURITY_PATCH" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
    if printf '%s' "$CANARY_ID" | grep -qE '^[0-9]{4}-[0-9]{2}$'; then
        SECURITY_PATCH="${CANARY_ID}-05"
    else
        log_err "Failed to determine valid security patch date; keeping built-in fallback"
        exit 0
    fi
fi

OLD_FP="$(getprop sys.pif.fingerprint)"
if [ "$OLD_FP" = "$FINGERPRINT" ] \
    && [ "$(getprop sys.pif.security_patch)" = "$SECURITY_PATCH" ]; then
    log_msg "sys.pif.* already up to date ($ID)"
    exit 0
fi

setprop sys.pif.manufacturer "$MANUFACTURER"
setprop sys.pif.model "$MODEL"
setprop sys.pif.security_patch "$SECURITY_PATCH"
setprop sys.pif.initial_sdk "$INITIAL_SDK"
setprop sys.pif.fingerprint "$FINGERPRINT"

log_msg "Updated sys.pif.* to $MODEL ($ID / $SECURITY_PATCH)"

# Restart target processes so Zygote and ActivityThread pick up the new properties
for pid in $(/system/bin/pidof com.google.android.gms.unstable com.android.vending 2>/dev/null); do
    kill -9 "$pid" 2>/dev/null
done

exit 0
