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
- reports "up to date" if you already have the latest
- if the author has disabled third-party API downloads: installs the latest
  zip from `DOWNLOADS_DIR` if you've downloaded it there (and deletes it),
  otherwise reports "update available" with a link to the CurseForge page
  on every run until it's installed

Addons removed from `addon-list` are uninstalled (only folders this script
installed; it records them in `installed.json`).

For each `.zip` file in the same directory as the script:
- installs/updates the addon
- attempts to add its profile ID to the addon-list file if
the profile ID is present in the `.zip` file
- deletes the `.zip` if successfully installed/updated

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
