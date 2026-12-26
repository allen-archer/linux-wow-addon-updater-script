# WoW Addon Updater

Updates WoW addons from CurseForge via the CFCore API, since Linux addon managers
tend to be unreliable. It will also install and update addons from `.zip` files
present in the same directory as the script.

## Setup

1. Log in to your account (or create a new one) at https://curseforge.com 
2. Go to the curseforge for studios site at https://console.curseforge.com
3. Click on API keys in the sideboard.
4. Click the button to copy the API key to your clipboard.

   ![Copy the API key to clipboard](screenshots/api-key.png)
5. Save it with no trailing content other than the key itself:
   ```
   echo -n "<your key>" > api-key
   ```
6. Copy `config.example` to `config` and set `FLAVOR` (`retail`, `forever`, `classic`, `tbc`, `wrath`, `wrath-titan`, `cata` or `mop`) and `ADDONS_DIR` to your WoW
   `_retail_/Interface/AddOns` or `_forever_/Interface/AddOns` path.
7. Copy `addon-list.example` to `addon-list` and add addons to it, one CurseForge Project ID per line. Find the
   Project ID on the addon's curseforge.com page, right sidebar under "About
   Project". Comments (`#`) are allowed.

   ![Project ID in the addon's sidebar](screenshots/addon-profile-id.png)

## Usage

```
./update.sh
```

For each addon in `addon-list`, this checks the latest file for your configured `FLAVOR` and:
- downloads + installs it if it's new
- prints nothing if you already have the latest
- if the author has disabled third-party API downloads: installs the latest
  zip from `DOWNLOADS_DIR` if you've downloaded it there (and deletes it),
  otherwise prints a link to download it from CurseForge, on every run until
  it's installed

Example output:
```
[Details! Damage Meter] updated
[OPie] manual download: https://www.curseforge.com/wow/addons/opie/download/10225919
[HandyNotes] removed
```
No output means everything is up to date.

Only one run happens at a time: if the background timer (below) is running when
you start `./update.sh`, it waits for that run to finish.

Addons removed from `addon-list` are uninstalled (only folders this script
installed; it records them in `installed.json`).

For each `.zip` file in the same directory as the script:
- installs/updates the addon
- attempts to add its profile ID to the addon-list file if
the profile ID is present in the `.zip` file
- deletes the `.zip` if successfully installed/updated

## Running in the background

A systemd user timer can run the updater every hour and send a desktop
notification when something changes. It runs `notify.sh`, which runs
`update.sh` and turns its output into a notification:

- **Updates and removals** are notified every time they happen.
- **Manual downloads** are notified once per new version, not every hour. If an
  addon gets an even newer version before you install it, you're notified again.
  Set `NOTIFY_MANUAL_EVERY_RUN=true` in `config` to be reminded every run until
  you install it.
- **Nothing changed** means no notification.

The notification is titled "WoW addons", and its body is the lines `update.sh` printed, e.g.:

```
[Details! Damage Meter] updated
[OPie] manual download: https://www.curseforge.com/wow/addons/opie/download/10225919
```

On KDE Plasma the download link is clickable. Click it, download the zip, and
the next run installs it from `DOWNLOADS_DIR`. To install it right away, run
`systemctl --user start wow-addons`.

It's a user timer, so it only runs while you're logged in. Runs missed while
the computer was asleep or off happen as soon as it's back.

### Setup

If the repo isn't at `~/Games/WoW/forever_addon_manager`, edit the path in
`systemd/wow-addons.service` first. Then, from the repo folder:

```
systemctl --user link "$PWD/systemd/wow-addons.service" "$PWD/systemd/wow-addons.timer"
systemctl --user enable --now wow-addons.timer
ln -s "$PWD/wow-addons.desktop" ~/.local/share/applications/
```

The last line is for KDE Plasma, which keeps notifications in its history only
if they come from an app with a desktop entry.

To check that notifications show up from the background:

```
systemd-run --user --wait notify-send "WoW addons" "Test notification"
```

To change how often it runs, edit `OnCalendar=` in `systemd/wow-addons.timer`
(e.g. `*-*-* 0/4:00` for every 4 hours), then run `systemctl --user daemon-reload`.

### Commands

| What | Command |
|------|---------|
| Run it now | `systemctl --user start wow-addons` |
| When it runs next | `systemctl --user list-timers wow-addons.timer` |
| What it did in the last 12 hours (updates, manual downloads, errors) | `./logs.sh` |
| ...or the last N hours | `./logs.sh 48` |
| All logs | `journalctl --user -u wow-addons` |
| Stop running it | `systemctl --user disable --now wow-addons.timer` |
| Remove it completely | stop it as above, then `rm ~/.config/systemd/user/wow-addons.{service,timer} ~/.local/share/applications/wow-addons.desktop` and `systemctl --user daemon-reload` |

Failed runs (e.g. no network right after waking from sleep) don't send a
notification, but anything installed before the failure is still notified. The
next hourly run tries again.

## Files

- `api-key` — your CFCore API key (gitignored, not committed)
- `config` — your local settings, e.g. `ADDONS_DIR` (gitignored, not committed; copy from `config.example`)
- `addon-list` — list of addons to track, by CurseForge Project ID (gitignored, not committed; copy from `addon-list.example`)
- `installed.json` — installed file ID and AddOns folders per addon, for updating and uninstalling (gitignored,
  local state, created automatically on first run; don't create it by hand). Keyed by Project ID:
  ```json
  {
    "19406": { "file": "10225919", "dirs": ["OPie"] },
    "14154": { "file": "9414756", "dirs": ["HandyNotes"] }
  }
  ```
- `update.sh` — the script
- `notify.sh` — runs `update.sh` and sends notifications (used by the timer)
- `logs.sh` — shows the timer's recent runs from the journal
- `notified` — manual-download lines already notified, so they aren't repeated (gitignored, local state)
- `wow-addons.desktop` — hidden desktop entry, so KDE keeps the notifications in its history
- `systemd/` — the user service and timer for running in the background
- `.lock` — keeps two runs from happening at once (gitignored)
