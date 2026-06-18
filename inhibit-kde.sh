#!/usr/bin/env bash
set -Eeuo pipefail

# Keep KDE Plasma awake, temporarily make lid-close do nothing, and disable
# Wi-Fi power save.
# Intended to be run as a long-lived process, e.g. from a systemd user service.
# On SIGTERM/SIGINT/EXIT it restores the previous LidAction values, restores
# Wi-Fi power save, and stops the kde-inhibit child process.

POWERDEVIL_RC="${POWERDEVIL_RC:-$HOME/.config/powerdevilrc}"
WIFI_INTERFACE="${WIFI_INTERFACE:-wlan0}"
PROFILES=(AC Battery LowBattery)
GROUP=SuspendAndShutdown
KEY=LidAction
NO_ACTION=0
SENTINEL="__inhibit_kde_unset__"

inhibit_pid=""
cleaned_up=0
wifi_power_save_was=""
wifi_power_save_touched=0

declare -A old_values=()
declare -A had_values=()
touched_profiles=()

log() {
  printf '%s\n' "$*" >&2
}

reload_powerdevil() {
  qdbus6 org.kde.Solid.PowerManagement \
    /org/kde/Solid/PowerManagement \
    org.kde.Solid.PowerManagement.reparseConfiguration >/dev/null

  qdbus6 org.kde.Solid.PowerManagement \
    /org/kde/Solid/PowerManagement \
    org.kde.Solid.PowerManagement.refreshStatus >/dev/null
}

get_wifi_power_save() {
  iw dev "$WIFI_INTERFACE" get power_save | awk -F': ' '/Power save:/ {print $2}'
}

running_under_systemd() {
  [[ -n "${INVOCATION_ID:-}" || -n "${JOURNAL_STREAM:-}" ]]
}

set_wifi_power_save() {
  if running_under_systemd; then
    sudo -n /usr/bin/iw dev "$WIFI_INTERFACE" set power_save "$1"
  else
    sudo /usr/bin/iw dev "$WIFI_INTERFACE" set power_save "$1"
  fi
}

disable_wifi_power_save() {
  wifi_power_save_was=$(get_wifi_power_save)
  set_wifi_power_save off
  wifi_power_save_touched=1
}

restore_wifi_power_save() {
  if [[ "$wifi_power_save_touched" == 1 ]]; then
    set_wifi_power_save "$wifi_power_save_was"
  fi
}

set_lid_action_to_none() {
  mkdir -p "$(dirname "$POWERDEVIL_RC")"

  for profile in "${PROFILES[@]}"; do
    old_value=$(kreadconfig6 \
      --file "$POWERDEVIL_RC" \
      --group "$profile" \
      --group "$GROUP" \
      --key "$KEY" \
      --default "$SENTINEL")

    if [[ "$old_value" == "$SENTINEL" ]]; then
      had_values[$profile]=0
      old_values[$profile]=""
    else
      had_values[$profile]=1
      old_values[$profile]="$old_value"
    fi

    kwriteconfig6 \
      --file "$POWERDEVIL_RC" \
      --group "$profile" \
      --group "$GROUP" \
      --key "$KEY" \
      --notify \
      "$NO_ACTION"

    touched_profiles+=("$profile")
  done

  reload_powerdevil
}

restore_lid_action() {
  for profile in "${touched_profiles[@]}"; do
    if [[ "${had_values[$profile]:-0}" == 1 ]]; then
      kwriteconfig6 \
        --file "$POWERDEVIL_RC" \
        --group "$profile" \
        --group "$GROUP" \
        --key "$KEY" \
        --notify \
        "${old_values[$profile]}"
    else
      kwriteconfig6 \
        --file "$POWERDEVIL_RC" \
        --group "$profile" \
        --group "$GROUP" \
        --key "$KEY" \
        --delete \
        --notify \
        ""
    fi
  done

  reload_powerdevil
}

cleanup() {
  local status=$?

  if [[ "$cleaned_up" == 1 ]]; then
    exit "$status"
  fi
  cleaned_up=1

  trap - EXIT INT TERM

  if [[ -n "$inhibit_pid" ]] && kill -0 "$inhibit_pid" 2>/dev/null; then
    kill "$inhibit_pid" 2>/dev/null || true
    wait "$inhibit_pid" 2>/dev/null || true
  fi

  restore_lid_action
  restore_wifi_power_save
  log "KDE sleep inhibition stopped; lid-close action and Wi-Fi power-save state restored."

  exit "$status"
}

trap cleanup EXIT INT TERM

disable_wifi_power_save
log "Wi-Fi power save disabled for $WIFI_INTERFACE."

set_lid_action_to_none
log "KDE lid-close action set to 'do nothing'."

log "Keeping this machine awake — started at $(date)"
kde-inhibit --power --screenSaver sleep infinity &
inhibit_pid=$!

wait "$inhibit_pid"
