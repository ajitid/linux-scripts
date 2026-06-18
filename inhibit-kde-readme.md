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
  sudo iw dev wlan0 set power_save off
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

Note: Wi-Fi power-save changes use `sudo`. Direct terminal runs can prompt for your password. The systemd user service will need passwordless sudo for `/usr/bin/iw dev wlan0 set power_save ...` or it will fail in the background.
