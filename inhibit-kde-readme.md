Done.

Added:

- `~/ghq/github.com/ajitid/inhibit-script/inhibit-kde.sh`
- `~/ghq/github.com/ajitid/inhibit-script/inhibit-kde.service`

What it does:

- Runs your existing KDE inhibit command:
  ```bash
  kde-inhibit --power --screenSaver sleep infinity
  ```
- Temporarily sets Plasma 6 lid-close action to “do nothing” by writing:
  ```ini
  LidAction=0
  ```
  under `AC`, `Battery`, and `LowBattery` in `~/.config/powerdevilrc`.
- Disables Wi-Fi power save on `wlan0`:
  ```bash
  sudo -n /usr/bin/iw dev wlan0 set power_save off
  ```
- On stop/SIGTERM/Ctrl-C/exit, restores previous `LidAction` values and previous Wi-Fi power-save state.

I verified:

- Existing fish function uses the same `kde-inhibit` command.
- KDE Plasma 6 uses `~/.config/powerdevilrc`; KDE Discuss confirms `LidAction=0` means “no action”.
- Script syntax passes.
- Test run with `timeout` correctly restored the previous lid setting.

To use as a systemd user service:

```bash
mkdir -p ~/.config/systemd/user
ln -sf ~/ghq/github.com/ajitid/inhibit-script/inhibit-kde.service ~/.config/systemd/user/inhibit-kde.service
systemctl --user daemon-reload
systemctl --user start inhibit-kde.service
```

Stop it with:

```bash
systemctl --user stop inhibit-kde.service
```

Note: Wi-Fi power-save changes use `sudo`.

- When run directly in a terminal, the script uses normal `sudo`, so it can prompt for your password.
- When run from systemd, the script detects systemd via `INVOCATION_ID`/`JOURNAL_STREAM` and uses `sudo -n`, so it will fail immediately instead of hanging on a password prompt if the narrow passwordless sudo rule below is missing.

## Narrow passwordless sudo for Wi-Fi power save

Create a dedicated sudoers file with `visudo`:

```bash
sudo visudo -f /etc/sudoers.d/inhibit-kde-wifi
```

Add exactly this:

```sudoers
ajit ALL=(root) NOPASSWD: /usr/bin/iw dev wlan0 set power_save off, /usr/bin/iw dev wlan0 set power_save on
```

This does **not** make sudo passwordless generally. It only allows these two exact commands without a password:

```bash
sudo /usr/bin/iw dev wlan0 set power_save off
sudo /usr/bin/iw dev wlan0 set power_save on
```

Everything else should still ask for your sudo password.

Verify the rule:

```bash
sudo -n /usr/bin/iw dev wlan0 set power_save off
sudo -n /usr/bin/iw dev wlan0 set power_save on
```

If those commands complete without a password prompt, the systemd user service can use the script too.
