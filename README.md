# Coffee

A menu bar switch for whether the Mac may sleep.

| Icon | Mode | What it does |
| --- | --- | --- |
| cup | Awake | Holds a `PreventUserIdleSystemSleep` assertion (what `caffeinate -i` does). No root needed; released when the app quits. Closing the lid still sleeps the Mac. |
| steaming cup | Awake + lid closed | Also sets `pmset -a disablesleep 1`, so the Mac stays up with the lid shut and on battery. Persists after the app quits and across reboots. |
| zzz | Normal | No assertion, `disablesleep 0`: the Mac sleeps as usual. |

The live `pmset` value wins: if `disablesleep` is changed in a terminal, the icon follows within 5 seconds. Quitting while lid-closed no-sleep is on asks whether to turn it off first.

## Build and install

```sh
./build.sh              # -> build/Coffee.app
./install.sh            # ~/Applications/Coffee.app + LaunchAgent com.gberfield.coffee (starts at login)
./install.sh --uninstall
```

Changing `disablesleep` needs root. Without a sudoers rule, each change shows the macOS admin password prompt. To skip it, run once:

```sh
sudo ./install-sudoers.sh   # allows only `pmset -a disablesleep 0|1`
```

Checks without the UI: `Coffee --status` (live value, sudoers rule, symbols) and `Coffee --render-icons out.png`.
