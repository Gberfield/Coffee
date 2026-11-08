# Coffee

A macOS menu bar switch between awake (sleep blocked) and normal (the Mac may sleep). Single-file Swift app built with `swiftc`, no Xcode project. See `README.md` for modes, build and install.

Working rules:
- It is installed on Gabriel's Mac as `~/Applications/Coffee.app`, started at login by the LaunchAgent `com.gberfield.coffee`. Reinstalling (`./install.sh`) restarts it; ask before reinstalling, uninstalling or changing the LaunchAgent.
- `pmset disablesleep` and `/etc/sudoers.d/coffee-disablesleep` are root state and Gabriel's. Never run sudo; don't widen the sudoers rule beyond `pmset -a disablesleep 0|1`.
- Check changes with `./build.sh` and `build/Coffee.app/Contents/MacOS/Coffee --status` / `--render-icons out.png`. Launching the UI or clicking the menu touches Gabriel's screen: ask first.
- Commit only after Gabriel approves the diff and message; ask before creating a remote or pushing.
