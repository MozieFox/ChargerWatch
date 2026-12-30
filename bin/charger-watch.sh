#!/usr/bin/env bash
set -u

CONFIG_FILE="${CHARGER_WATCH_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/charger-watch/config}"
POLL_INTERVAL=3
DEBOUNCE_SECONDS=2
MIN_WATTS_OVERRIDE=""
MODEL_NAME_OVERRIDE=""

if [ -r "$CONFIG_FILE" ]; then
    # shellcheck source=/dev/null
    source "$CONFIG_FILE"
fi

get_model_name() {
    if [ -n "${MODEL_NAME_OVERRIDE:-}" ]; then
        printf '%s\n' "$MODEL_NAME_OVERRIDE"
        return 0
    fi

    local vendor="" product=""
    if [ -r /sys/devices/virtual/dmi/id/product_name ]; then
        product=$(tr -d '\0' < /sys/devices/virtual/dmi/id/product_name | xargs)
    fi
    if [ -r /sys/devices/virtual/dmi/id/sys_vendor ]; then
        vendor=$(tr -d '\0' < /sys/devices/virtual/dmi/id/sys_vendor \
            | sed -E 's/,? (Inc\.|Corp\.|Corporation|Ltd\.)$//' | xargs)
    fi

    if [ -n "$vendor" ] && [ -n "$product" ]; then
        printf '%s %s\n' "$vendor" "$product"
    elif [ -n "$product" ]; then
        printf '%s\n' "$product"
    else
        printf '%s\n' "computer"
    fi
}

get_min_watts() {
    if [ -n "${MIN_WATTS_OVERRIDE:-}" ]; then
        printf '%s\n' "$MIN_WATTS_OVERRIDE"
        return 0
    fi

    local product=""
    if [ -r /sys/devices/virtual/dmi/id/product_name ]; then
        product=$(tr -d '\0' < /sys/devices/virtual/dmi/id/product_name | xargs)
    fi

    case "$product" in
        *"Precision 5750"*|*"Precision 5760"*|*"Precision 5770"*|*"Precision 5780"*|*"Precision 5790"*|\
        *"XPS 17 9700"*|*"XPS 17 9710"*|*"XPS 17 9720"*|*"XPS 17 9730"*|\
        *"Precision 5550"*|*"Precision 5560"*|*"Precision 5570"*|\
        *"XPS 15 9500"*|*"XPS 15 9510"*|*"XPS 15 9520"*|*"XPS 15 9530"*)
            printf '%s\n' "130"
            ;;
        *)
            printf '%s\n' "130"
            ;;
    esac
}

read_port_watts() {
    local port="$1"
    local p_now="" v_max="" c_max=""

    if [ -r "$port/power_now" ]; then
        p_now=$(cat "$port/power_now" 2>/dev/null)
        if [ -n "$p_now" ] && [ "$p_now" -gt 0 ] 2>/dev/null; then
            printf '%s\n' "$(( (p_now + 500000) / 1000000 ))"
            return 0
        fi
    fi

    v_max=$(cat "$port/voltage_max" 2>/dev/null)
    c_max=$(cat "$port/current_max" 2>/dev/null)
    if [ -n "$v_max" ] && [ -n "$c_max" ] && [ "$v_max" -gt 0 ] 2>/dev/null && [ "$c_max" -gt 0 ] 2>/dev/null; then
        local mw=$(( (v_max / 1000) * (c_max / 1000) ))
        printf '%s\n' "$(( (mw + 500000) / 1000000 ))"
        return 0
    fi

    printf '%s\n' "0"
}

MODEL=$(get_model_name)
MIN_WATTS=$(get_min_watts)

declare -A LAST_PORT_STATE

while true; do
    shopt -s nullglob
    ports=(/sys/class/power_supply/ucsi-source-psy-*)
    shopt -u nullglob

    seen_ports=""
    for port in "${ports[@]}"; do
        [ -d "$port" ] || continue
        name=$(basename "$port")
        seen_ports="$seen_ports $name "

        online=$(cat "$port/online" 2>/dev/null)
        if [ "$online" = "1" ]; then
            watts=$(read_port_watts "$port")
            state="plugged_${watts}"
            prev="${LAST_PORT_STATE[$name]:-unplugged}"

            if [ "$state" != "$prev" ] && [ "$watts" -gt 0 ] && [ "$watts" -lt "$MIN_WATTS" ]; then
                sleep "$DEBOUNCE_SECONDS"
                online=$(cat "$port/online" 2>/dev/null)
                if [ "$online" = "1" ]; then
                    watts=$(read_port_watts "$port")
                    state="plugged_${watts}"
                    if [ "$watts" -gt 0 ] && [ "$watts" -lt "$MIN_WATTS" ]; then
                        notify-send --app-name="Charger Watch" -u critical -i ac-adapter-symbolic \
                            "Undersized adapter" \
                            "Your ${MODEL} requires a ${MIN_WATTS}W adapter. Performance may throttle."
                    fi
                fi
            fi
            LAST_PORT_STATE["$name"]="$state"
        else
            LAST_PORT_STATE["$name"]="unplugged"
        fi
    done

    for name in "${!LAST_PORT_STATE[@]}"; do
        case " $seen_ports " in
            *" $name "*) ;;
            *) unset "LAST_PORT_STATE[$name]" ;;
        esac
    done

    sleep "$POLL_INTERVAL"
done
