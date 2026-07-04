#!/usr/bin/env bash
set -Eeuo pipefail

# Keep KDE Plasma awake, temporarily make lid-close do nothing, and disable
# Wi-Fi power save.
# Intended to be run as a long-lived process, e.g. from a systemd user service.
# On SIGTERM/SIGINT/EXIT it deletes the LidAction overrides, enables Wi-Fi
# power save, and stops the kde-inhibit child process.

POWERDEVIL_RC="${POWERDEVIL_RC:-$HOME/.config/powerdevilrc}"
WIFI_INTERFACE="${WIFI_INTERFACE:-wlan0}"
PROFILES=(AC Battery LowBattery)
GROUP=SuspendAndShutdown
KEY=LidAction
NO_ACTION=0
inhibit_pid=""
cleaned_up=0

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

running_interactively() {
  [[ -t 0 && -t 2 ]]
}

set_wifi_power_save() {
  if running_interactively; then
    sudo /usr/bin/iw dev "$WIFI_INTERFACE" set power_save "$1"
  else
    sudo -n /usr/bin/iw dev "$WIFI_INTERFACE" set power_save "$1"
  fi
}

disable_wifi_power_save() {
  set_wifi_power_save off
}

restore_wifi_power_save() {
  set_wifi_power_save on
}

set_lid_action_to_none() {
  mkdir -p "$(dirname "$POWERDEVIL_RC")"

  for profile in "${PROFILES[@]}"; do
    kwriteconfig6 \
      --file "$POWERDEVIL_RC" \
      --group "$profile" \
      --group "$GROUP" \
      --key "$KEY" \
      --notify \
      "$NO_ACTION"
  done

  reload_powerdevil
}

restore_lid_action() {
  for profile in "${PROFILES[@]}"; do
    kwriteconfig6 \
      --file "$POWERDEVIL_RC" \
      --group "$profile" \
      --group "$GROUP" \
      --key "$KEY" \
      --delete \
      --notify \
      ""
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
    pkill -TERM -P "$inhibit_pid" 2>/dev/null || true
    kill "$inhibit_pid" 2>/dev/null || true
    wait "$inhibit_pid" 2>/dev/null || true
  fi

  restore_lid_action || log "Failed to restore KDE lid-close action."
  restore_wifi_power_save || log "Failed to restore Wi-Fi power-save state."
  log "KDE sleep inhibition stopped; lid-close action reset and Wi-Fi power save enabled."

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
