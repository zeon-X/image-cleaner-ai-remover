# macOS Setup & Usage

This guide is for macOS users.

If you are on Linux or Windows, use equivalent package manager and install paths for your system.

## 1. Install dependencies (one-time)

```bash
brew install exiftool ffmpeg imagemagick
```

## 2. Install the script

Recommended (keeps your local `imgclean.sh` file):

```bash
sudo install -m 755 imgclean.sh /usr/local/bin/imgclean
```

Copy alternative:

```bash
sudo cp imgclean.sh /usr/local/bin/imgclean
sudo chmod +x /usr/local/bin/imgclean
```

Move option (removes the original file from current folder):

```bash
mv imgclean.sh /usr/local/bin/imgclean
chmod +x /usr/local/bin/imgclean
```

If you get a permission error like this:

```bash
mv: fastcopy: open() failed (to): /usr/local/bin/imgclean: Permission denied
```

use `sudo`:

```bash
sudo mv imgclean.sh /usr/local/bin/imgclean
```

## 3. Run from your Images (Branding) folder

### Quick flag reference

| Flag           | Description                                                           |
| -------------- | --------------------------------------------------------------------- |
| `-f <folder>`  | Required. Target folder (relative or absolute).                       |
| `-p <purpose>` | Required label: `social`, `web`, `print` (used for labeling/logging). |
| `-i <image>`   | Process one image inside the folder.                                  |
| `-n <prefix>`  | Custom output filename prefix (default: folder name).                 |
| `-o <outdir>`  | Custom output directory (default: `<folder>/cleaned`).                |
| `-O`           | Enable optimization (compress file size, no resize).                  |
| `-R <WxH>`     | Resize (must be used with `-O`), for example `-R 1080x1080`.          |
| `-d`           | Dry run only (preview, no changes).                                   |
| `-h`           | Show help.                                                            |

### Batch: all images in a folder

```bash
imgclean -f gozeonx -p social
imgclean -f rich-cotton -p web -n rcg
```

### Single image

```bash
imgclean -f rich-cotton -p social -i "ChatGPT Image May 15, 2026, 02_40_37 PM.png"
```

### Custom prefix + custom output dir

```bash
imgclean -f gozeonx -p social -n gzx -o ./exports/social
```

### Optimize only (no resize)

```bash
imgclean -f rich-cotton -p social -O
```

### Optimize + resize

```bash
imgclean -f rich-cotton -p social -O -R 1080x1080
```

### Dry run first (see what would happen, no changes)

```bash
imgclean -f gozeonx -p social -d
```

## What it does per file

| Step | Action                                                                                                             |
| ---- | ------------------------------------------------------------------------------------------------------------------ |
| 1    | Reads EXIF/XMP metadata. If a prompt/description exists, extracts a slug from it.                                  |
| 2    | Creates a renamed output copy. If `-O` is used, applies optimization; if `-R` is also set, resizes to that target. |
| 3    | Strips all metadata from the output.                                                                               |
| 4    | Renames as `prefix-hint-random6.ext` or `prefix-random6.ext` if no hint is found.                                  |

## Troubleshooting

### 1) Permission denied while installing to `/usr/local/bin`

This path usually needs admin permissions. Use `sudo install ...` (recommended) or `sudo cp ...` / `sudo mv ...`.

### 2) `${ext,,}: bad substitution`

This happens when the script runs with an older Bash (macOS system Bash is often 3.2), because `${var,,}` needs Bash 4+.

Note: current `imgclean.sh` in this repo no longer uses `${var,,}`. This error usually means your installed `/usr/local/bin/imgclean` is an older copy.

Reinstall from the latest script:

```bash
sudo install -m 755 imgclean.sh /usr/local/bin/imgclean
```

Install modern Bash:

```bash
brew install bash
```

Then run `imgclean` with Homebrew Bash explicitly:

```bash
/opt/homebrew/bin/bash /usr/local/bin/imgclean -f rich-cotton -p social -d
```

Intel Mac path (if needed):

```bash
/usr/local/bin/bash /usr/local/bin/imgclean -f rich-cotton -p social -d
```

### Example run and error output

```bash
md.shefatzeon@Xeons-Laptop Branding % tree
.
├── gozeonx
│   ├── ChatGPT Image May 10, 2026, 07_52_23 PM.png
│   ├── ChatGPT Image May 10, 2026, 08_24_46 PM.png

md.shefatzeon@Xeons-Laptop Branding % imgclean -f rich-cotton -p social -d

╔══════════════════════════════════════════╗
║         imgclean  •  Branding Tool       ║
╚══════════════════════════════════════════╝

[INFO]  [dry] Would create output dir: rich-cotton/cleaned
── Settings ─────────────────────────────────────
	Folder  : rich-cotton
	Purpose : social
	Prefix  : rich-cotton
	Output  : rich-cotton/cleaned
	Mode    : DRY RUN — no files will be changed
─────────────────────────────────────────────────

/usr/local/bin/imgclean: line 237: ${ext,,}: bad substitution
```
