#!/system/bin/sh
#
# One-shot per-boot Play Integrity fingerprint fetcher for Pixel 7 (panther_beta).
# Stores the fetched values purely in runtime system properties (no files written).
#

MODEL="Pixel 7"
PRODUCT="panther_beta"
DEVICE="panther"
MANUFACTURER="Google"
INITIAL_SDK="33"

log_msg() {
    /system/bin/log -t PIFUpdater -p i "$1"
}

log_err() {
    /system/bin/log -t PIFUpdater -p e "$1"
}

has_module_payload() {
    mod_dir="$1"
    if [ -f "$mod_dir/post-fs-data.sh" ] || [ -f "$mod_dir/service.sh" ] || [ -d "$mod_dir/system" ]; then
        return 0
    fi
    for so in "$mod_dir"/zygisk/*.so; do
        [ -e "$so" ] && return 0
    done
    return 1
}

has_external_pif() {
    for mod_dir in /data/adb/modules/*; do
        [ -d "$mod_dir" ] || continue
        [ ! -f "$mod_dir/disable" ] && [ ! -f "$mod_dir/remove" ] || continue
        has_module_payload "$mod_dir" || continue

        mod_name="${mod_dir##*/}"
        mod_lower="$(printf '%s' "$mod_name" | tr 'A-Z' 'a-z')"
        case "$mod_lower" in
            *pif*|*playintegrity*|*play_integrity*)
                echo "$mod_name"
                return 0
                ;;
        esac

        for cfg in "$mod_dir/pif.prop" "$mod_dir/pif.json" "$mod_dir/custom.pif.prop" "$mod_dir/custom.pif.json"; do
            if [ -f "$cfg" ]; then
                echo "$mod_name"
                return 0
            fi
        done

        if [ -f "$mod_dir/module.prop" ] \
            && grep -qiE '^(id|name)=.*(pif|play.?integrity)' "$mod_dir/module.prop" 2>/dev/null; then
            echo "$mod_name"
            return 0
        fi
    done

    return 1
}

if [ "${1:-}" = "--check-external" ]; then
    EXT="$(has_external_pif || true)"
    if [ -n "$EXT" ]; then
        setprop sys.pif.external 1
        setprop sys.pif.fetched 1
        log_msg "External module ($EXT) active; disabling built-in PIF"
    fi
    exit 0
fi

EXT="$(has_external_pif || true)"
if [ -n "$EXT" ]; then
    setprop sys.pif.external 1
    setprop sys.pif.fetched 1
    log_msg "External module ($EXT) active; disabling built-in PIF"
    exit 0
fi

# Always fetch fresh fingerprint on boot; only mark fetched once we succeed
if [ "$(getprop sys.pif.fetched)" = "1" ] && [ -n "$(getprop sys.pif.fingerprint)" ]; then
    exit 0
fi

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
    log_msg "No internet connectivity after boot wait; keeping built-in Pixel 7 fallback"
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

# Fetch latest Pixel 7 Canary build block purely in memory
CANARY_BLOCK="$(curl --connect-timeout 10 --max-time 25 -fsSL -H 'Referer: https://flash.android.com' \
    "https://content-flashstation-pa.googleapis.com/v1/builds?product=$PRODUCT&key=$FLASH_KEY" 2>/dev/null \
    | toybox tac \
    | grep -m1 -A13 '"canary": true')"

ID="$(printf '%s\n' "$CANARY_BLOCK" | grep 'releaseCandidateName' | head -n 1 | cut -d'"' -f4)"
INCREMENTAL="$(printf '%s\n' "$CANARY_BLOCK" | grep 'buildId' | head -n 1 | cut -d'"' -f4)"
CANARY_ID="$(printf '%s\n' "$CANARY_BLOCK" | grep '"id"' | head -n 1 \
    | sed -e 's;.*canary-\(.*\)".*;\1;' -e 's;^\(.\{4\}\);\1-;')"

if [ -z "$ID" ] || [ -z "$INCREMENTAL" ]; then
    log_err "Failed to fetch valid Pixel 7 Canary build info; keeping built-in fallback"
    exit 0
fi

FINGERPRINT="google/$PRODUCT/$DEVICE:CANARY/$ID/$INCREMENTAL:user/release-keys"

# Validate format and Android system property max length (<92 chars)
if ! printf '%s' "$FINGERPRINT" | grep -qE '^google/panther_beta/panther:CANARY/[A-Za-z0-9._-]+/[0-9]+:user/release-keys$' \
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
    setprop sys.pif.fetched 1
    log_msg "sys.pif.* already up to date ($ID)"
    exit 0
fi

setprop sys.pif.manufacturer "$MANUFACTURER"
setprop sys.pif.model "$MODEL"
setprop sys.pif.security_patch "$SECURITY_PATCH"
setprop sys.pif.initial_sdk "$INITIAL_SDK"
setprop sys.pif.fingerprint "$FINGERPRINT"
setprop sys.pif.fetched 1

log_msg "Updated sys.pif.* to $MODEL ($ID / $SECURITY_PATCH)"

# Restart target processes so Zygote and ActivityThread pick up the new properties
for pid in $(/system/bin/pidof com.google.android.gms.unstable com.android.vending 2>/dev/null); do
    kill -9 "$pid" 2>/dev/null
done

exit 0
