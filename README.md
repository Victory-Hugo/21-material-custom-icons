# material-custom-icons

These are custom folder icons for the Material Icon Theme (pkief) in Positron and VS Code. They use the extension's officially supported external SVG mechanism. The extension's source code is not changed, so it can keep updating on its own.

![preview](preview.png)

## How it works
- The SVGs are copied to `<extensions>/material-custom-icons/`. That folder sits next to the official extension, so updating the extension does not touch it.
- `material-icon-theme.folders.associations` in settings.json points to the icons as `"../../material-custom-icons/folder-xxx"`. The path is relative to the extension's `dist` folder, which is why updating the extension does not break it. Leave out `.svg`. The `-open` variant is found automatically.
- `associations.json` maps folder names to icons. If you add a new name or icon, edit this file and run the script again.

## Deploy / update (from WSL2)
```bash
git clone git@github.com:Victory-Hugo/21-material-custom-icons.git
cd 21-material-custom-icons
./install.sh                      # Default Windows user: Administrator
WIN_USER=yourname ./install.sh    # Use a different Windows user
```
Then run `Developer: Reload Window` in Positron. The script can be re-run safely. It backs up settings to `settings.json.bak` and keeps every other setting.

For VS Code:
`EXT_ROOT=/mnt/c/Users/<u>/.vscode/extensions SETTINGS=/mnt/c/Users/<u>/AppData/Roaming/Code/User/settings.json ./install.sh`
