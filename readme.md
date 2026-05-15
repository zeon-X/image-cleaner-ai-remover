# macOS Setup & Usage

This guide is for macOS users.

If you are on Linux or Windows, use equivalent package manager and install paths for your system.

## 1. Install dependencies (one-time)

```bash
brew install exiftool ffmpeg imagemagick
```

## 2. Install the script

```bash
mv imgclean.sh /usr/local/bin/imgclean
chmod +x /usr/local/bin/imgclean
```

## 3. Run from your Images (Branding) folder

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

### Dry run first (see what would happen, no changes)

```bash
imgclean -f gozeonx -p social -d
```

## What it does per file

| Step | Action                                                                                                      |
| ---- | ----------------------------------------------------------------------------------------------------------- |
| 1    | Reads EXIF/XMP metadata. If a prompt/description exists, extracts a slug from it.                           |
| 2    | Optimizes based on `-p`: `social` (1080x1080, <=500KB), `web` (<=1920px, <=200KB), `print` (lossless copy). |
| 3    | Strips all metadata from the output.                                                                        |
| 4    | Renames as `prefix-hint-random6.ext` or `prefix-random6.ext` if no hint is found.                           |
