# Laptop fixes: small repairs for a Linux desktop

Two small tools from my Fedora KDE laptop. Each one started with something that failed **in silence**, and each one has a test that
needs no real hardware, account or service.

> **Built with Claude Code**, an AI coding assistant that wrote much of the code under my direction.

| Tool | The silent problem | What it does now |
|---|---|---|
| [`drive-watchdog`](drive-watchdog) | The permission of a cloud folder expired. The folder did not show an error, it was simply **empty** | Tells me once, with a *Reconnect* button. If only the connection broke, it repairs it without asking |
| [`power-lock`](power-lock) | The screen should lock by itself on battery, but not at my desk. The first version looked every 10 seconds, and did nothing at all when KDE was slow to start | Waits for the event of the plug, and tries again until KDE has really answered |

## drive-watchdog

[rclone](https://rclone.org) shows a cloud drive as a normal folder. Three different failures look the same from outside: nothing in the folder.

```mermaid
flowchart LR
  T["Every half hour"] --> P{"Permission<br/>valid?"}
  P -- expired --> N["One notification<br/>with a button"]
  P -- no internet --> Z["Do nothing"]
  P -- yes --> M{"Folder<br/>mounted?"}
  M -- yes --> OK["Done"]
  M -- stopped by hand --> Z
  M -- no --> R["Mount again"]
```

- **It does not nag:** one notification in 12 hours at most.
- **It respects a decision:** a service that I stopped by hand stays stopped.
- **The service gives up on purpose.** With an expired permission, restarting every 5 seconds forever helps nobody. After five tries systemd
  stops, and the watchdog takes over.
- **After a crash** the dead mount is removed first; otherwise the folder stays locked ("Transport endpoint is not connected").

```bash
rclone config                                         # create a remote called "drive"
mkdir -p ~/Cloud ~/.local/bin ~/.config/systemd/user
cp drive-watchdog/drive-watchdog.sh ~/.local/bin/
cp drive-watchdog/*.service drive-watchdog/*.timer ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now rclone-drive.service drive-watchdog.timer
```

## power-lock

On the laptop I use, the lock came up to 10 seconds after the plug was pulled. Waiting for the event instead of asking again and again brought
that to 0.15 seconds (measured with a simulated plug), and the processor is no longer woken up for nothing. **If the state of the plug cannot be read, the screen locks:** when in doubt, the
safe side.

```bash
mkdir -p ~/.local/bin ~/.config/systemd/user
cp power-lock/power-lock.sh ~/.local/bin/ && cp power-lock/power-lock.service ~/.config/systemd/user/
systemctl --user daemon-reload && systemctl --user enable --now power-lock.service
journalctl --user -u power-lock                       # every change is written down
```

## Tests

```bash
bash drive-watchdog/test/run.sh                       # 9 situations: fake rclone, fake systemd, fake notifications
dbus-run-session bash power-lock/test/run.sh          # 7 situations: fake plug, fake KDE (needs PyGObject and gdbus)
```

What the tests cannot show: a real expired permission and a real plug being pulled. The originals run on my laptop; these are
English, generalised versions.

## What I learned

- **Silence is not success.** An empty folder and a healthy folder with nothing in it look the same. A tool has to say when it cannot see.
- **"Sent" is not "applied".** The setting was written, KDE had not started yet, nobody noticed. Now the script counts it as done only after an answer.
- **Know when to stop trying,** and who takes over after that.

## En français

Deux petits outils pour un ordinateur portable sous Fedora KDE. Le premier surveille un dossier cloud monté avec rclone : quand l'autorisation expire,
le dossier paraît simplement vide ; l'outil prévient une seule fois, avec un bouton pour se reconnecter, et répare lui-même une connexion coupée. Le second
verrouille l'écran automatiquement sur batterie, mais pas sur secteur. Les deux se testent sans matériel ni compte réels.

## License

[MIT](LICENSE)
