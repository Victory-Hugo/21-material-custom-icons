# material-custom-icons

Custom folder icons for **Material Icon Theme** (pkief), aimed at bioinformatics and research projects. They work in Positron, VS Code, Cursor, Windsurf, VSCodium, Trae and similar editors.
The icons use the extension's officially supported "external SVG" mechanism: **the extension is not forked and its files are not changed**. The extension keeps updating on its own, and the custom icons work alongside the built-in ones.

![preview](preview.png)

| Icon | Folder names (case does not matter) |
|---|---|
| table | excel, table, tables, spreadsheet, spreadsheets |
| manuscript | manuscript, manuscripts |
| supplementary | supplementary |
| reference | reference, references |
| fasta | fa, fasta |
| fastq | fq, fastq |
| bam | bam |
| vcf | vcf |
| tree | tree, trees |
| gene | gene, genes |

## Install (no need to download the repo first)

Before you start: install **Material Icon Theme** from your editor's extension marketplace and select it as the file icon theme.

### Windows (PowerShell)
```powershell
irm https://raw.githubusercontent.com/Victory-Hugo/21-material-custom-icons/main/install.ps1 -OutFile $env:TEMP\mci.ps1; powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\mci.ps1
```
If you downloaded the repo ZIP, unzip it and double-click `install.cmd`.

### WSL2 / Linux
```bash
curl -fsSL https://raw.githubusercontent.com/Victory-Hugo/21-material-custom-icons/main/install.sh | bash
```
In WSL2, the script finds both the Windows editors (`/mnt/c/Users/...`) and any editors installed on the Linux side. It needs `python3` and `curl` (or `wget`).

After it finishes, press `Ctrl+Shift+P` in the editor and run **Developer: Reload Window**.

## What the scripts do
1. **Search:** look in the known editor folders, plus every `~/.xxx/extensions` folder, for `pkief.material-icon-theme-*`, and print what they find (version, icon location, settings file).
2. **Choose and confirm:** if more than one editor is found, you pick by number (`1,3`, `a` for all). Nothing is changed until you confirm.
3. **Get the icons:** use the local repo if the script is running from one, otherwise download the archive for the requested branch or tag from GitHub (with retries).
4. **Install:** copy the SVGs to `<extensions>/material-custom-icons/`, next to the official extension, so updating the extension does not affect them.
5. **Merge settings:** change only the value of `material-icon-theme.folders.associations`. Comments, formatting and all other settings stay exactly as they were. Your own associations are kept. The file is backed up to `settings.json.bak-<timestamp>` first, and checked again after writing. If that check fails, the backup is restored. If settings.json has a syntax error, the script refuses to touch it.

The scripts can be re-run safely. To update, run the same command again.

### Options
| | Windows (`install.ps1`) | WSL/Linux (`install.sh`) |
|---|---|---|
| Install without prompts, to every editor found | `-Yes` | `-y` |
| Use a local icon source | `-Source <dir>` | `-s <dir>` |
| Choose a branch or tag | `-Ref v1.0` | `-r v1.0` |
| Editor in a non-standard location | `-ExtensionsDir <dir> -SettingsPath <file>` | `-e <dir> -c <file>` |

To pass options to the one-line Linux command: `curl -fsSL .../install.sh | bash -s -- -y`

## Path rule (for maintainers)
The theme turns each value into `<extension>/dist/./../icons/folder-<value>.svg`. The first `../` of the value joins onto that prefix and becomes the folder name `folder-..`, so it does not move up a level. The next three `..` move past `folder-..`, `icons` and the extension folder. So the value must be `../../../../material-custom-icons/folder-xxx` (no `.svg`; the `-open` version is found automatically).

## Adding icons or folder names
1. Put `folder-xxx.svg` and `folder-xxx-open.svg` in `icons/`.
2. Add `"folder-name": "folder-xxx"` to `associations.json` (lowercase is enough).
3. Commit and push, then run the install command again on each machine.
