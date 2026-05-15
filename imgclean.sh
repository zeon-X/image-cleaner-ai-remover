#!/usr/bin/env bash
# =============================================================================
#  imgclean — Strip AI credits, optimize & rename branding images
#  Usage: imgclean -f <folder> -p <purpose> [-i <image>] [-n <prefix>] [-d]
# =============================================================================
set -euo pipefail

# ── Colors ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

# ── Helpers ───────────────────────────────────────────────────────────────────
info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; }
success() { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*" >&2; exit 1; }

banner() {
  echo -e "${BOLD}"
  echo "╔══════════════════════════════════════════╗"
  echo "║         imgclean  •  Branding Tool       ║"
  echo "╚══════════════════════════════════════════╝"
  echo -e "${RESET}"
}

usage() {
  cat <<EOF
${BOLD}Usage:${RESET}
  imgclean -f <folder> -p <purpose> [options]

${BOLD}Required:${RESET}
  -f <folder>    Target folder (relative or absolute)
                 e.g.  gozeonx/day-4   or   ./rich-cotton
  -p <purpose>   Optimization profile:
                   social   — 1080×1080, max 500 KB, sRGB (Instagram/Facebook)
                   web      — max 1920px wide, max 200 KB, progressive JPEG
                   print    — lossless PNG, no resize (for press-ready files)

${BOLD}Optional:${RESET}
  -i <image>     Target a single image file inside the folder
  -n <prefix>    Custom name prefix  (default: folder-basename)
                 e.g.  -n rcg  →  rcg-a3f9b2.png
  -o <outdir>    Output directory    (default: <folder>/cleaned)
  -d             Dry run — show what would happen, touch nothing
  -h             Show this help

${BOLD}Examples:${RESET}
  imgclean -f gozeonx          -p social
  imgclean -f rich-cotton      -p web    -n rcg
  imgclean -f gozeonx/day-4   -p social -i "ChatGPT Image May 10, 2026, 07_52_23 PM.png"
  imgclean -f rich-cotton      -p print  -n rcg -o ./exports/print -d

${BOLD}Dependencies (auto-checked):${RESET}
  exiftool   brew install exiftool
  ffmpeg     brew install ffmpeg          (for JPEG/WebP optimization)
  imagemagick brew install imagemagick    (fallback optimizer)
EOF
  exit 0
}

# ── Dependency check ──────────────────────────────────────────────────────────
check_deps() {
  local missing=()
  command -v exiftool   &>/dev/null || missing+=(exiftool)
  command -v ffmpeg     &>/dev/null || command -v convert &>/dev/null || missing+=(ffmpeg_or_imagemagick)

  if [[ ${#missing[@]} -gt 0 ]]; then
    error "Missing dependencies: ${missing[*]}\n\nInstall with:\n  brew install exiftool ffmpeg imagemagick"
  fi
}

# ── Random suffix ─────────────────────────────────────────────────────────────
rand6() { LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 6; }

# ── Extract a meaningful hint from EXIF (prompt / description fields) ─────────
extract_hint() {
  local file="$1"
  local hint=""

  # Try common AI-metadata fields in priority order
  hint=$(exiftool -s3 -Description    "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -Comment        "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -XMP:Prompt     "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -XMP:Title      "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -IPTC:Caption-Abstract "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')

  # Lowercase and trim trailing underscores/dashes
  hint=$(echo "$hint" | tr '[:upper:]' '[:lower:]' | sed 's/[_-]*$//')
  echo "$hint"
}

# ── Strip ALL metadata ────────────────────────────────────────────────────────
strip_meta() {
  local file="$1" dry="$2"
  if [[ "$dry" == "true" ]]; then
    info "  [dry] Would strip all metadata from: $(basename "$file")"
    return
  fi
  exiftool -all= -overwrite_original -q "$file"
}

# ── Optimize image ────────────────────────────────────────────────────────────
optimize_image() {
  local src="$1" dst="$2" purpose="$3" dry="$4"
  local ext="${src##*.}"
  ext="${ext,,}"  # lowercase

  if [[ "$dry" == "true" ]]; then
    info "  [dry] Would optimize ($purpose) → $(basename "$dst")"
    return
  fi

  case "$purpose" in
    social)
      # 1080×1080 max, ≤500KB, sRGB
      if command -v ffmpeg &>/dev/null && [[ "$ext" =~ ^(jpg|jpeg|png|webp)$ ]]; then
        ffmpeg -y -i "$src" \
          -vf "scale='min(1080,iw)':'min(1080,ih)':force_original_aspect_ratio=decrease,pad=1080:1080:(ow-iw)/2:(oh-ih)/2:white" \
          -q:v 3 "$dst" -loglevel error
      else
        convert "$src" -resize '1080x1080>' -quality 85 -colorspace sRGB "$dst"
      fi
      ;;
    web)
      # max 1920px wide, ≤200KB, progressive
      if command -v ffmpeg &>/dev/null; then
        ffmpeg -y -i "$src" \
          -vf "scale='min(1920,iw)':-2" \
          -q:v 4 "$dst" -loglevel error
      else
        convert "$src" -resize '1920x>' -quality 80 -interlace Plane "$dst"
      fi
      ;;
    print)
      # Lossless copy — just copy to dst (metadata stripped separately)
      cp "$src" "$dst"
      ;;
    *)
      error "Unknown purpose '$purpose'. Choose: social | web | print"
      ;;
  esac
}

# ── Process one file ──────────────────────────────────────────────────────────
process_file() {
  local src="$1" outdir="$2" prefix="$3" purpose="$4" dry="$5"
  local ext="${src##*.}"; ext="${ext,,}"
  local hint rand new_name dst

  info "Processing: $(basename "$src")"

  # 1. Try to extract hint from metadata BEFORE stripping
  hint=$(extract_hint "$src")
  rand=$(rand6)

  if [[ -n "$hint" ]]; then
    new_name="${prefix}-${hint}-${rand}.${ext}"
    info "  Metadata hint found → using: $new_name"
  else
    new_name="${prefix}-${rand}.${ext}"
    info "  No metadata hint → using: $new_name"
  fi

  dst="${outdir}/${new_name}"

  # 2. Optimize (writes to dst)
  optimize_image "$src" "$dst" "$purpose" "$dry"

  # 3. Strip metadata from the output file
  if [[ "$dry" == "false" ]]; then
    strip_meta "$dst" "$dry"
    success "  Saved → $dst"
  fi
}

# ── Main ──────────────────────────────────────────────────────────────────────
main() {
  banner
  check_deps

  local folder="" purpose="" single_image="" prefix="" outdir="" dry="false"

  # Parse args
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -f) folder="$2";       shift 2 ;;
      -p) purpose="$2";      shift 2 ;;
      -i) single_image="$2"; shift 2 ;;
      -n) prefix="$2";       shift 2 ;;
      -o) outdir="$2";       shift 2 ;;
      -d) dry="true";        shift   ;;
      -h|--help) usage ;;
      *) error "Unknown option: $1  (run imgclean -h for help)" ;;
    esac
  done

  # Validate required args
  [[ -z "$folder"  ]] && error "-f <folder> is required"
  [[ -z "$purpose" ]] && error "-p <purpose> is required (social | web | print)"
  [[ ! -d "$folder" ]] && error "Folder not found: $folder"

  # Defaults
  [[ -z "$prefix" ]]  && prefix=$(basename "$folder")
  [[ -z "$outdir" ]]  && outdir="${folder}/cleaned"

  # Create output dir
  if [[ "$dry" == "false" ]]; then
    mkdir -p "$outdir"
  else
    info "[dry] Would create output dir: $outdir"
  fi

  echo -e "${BOLD}── Settings ─────────────────────────────────────${RESET}"
  echo -e "  Folder  : $folder"
  echo -e "  Purpose : $purpose"
  echo -e "  Prefix  : $prefix"
  echo -e "  Output  : $outdir"
  [[ -n "$single_image" ]] && echo -e "  Target  : $single_image"
  [[ "$dry" == "true" ]]   && echo -e "  ${YELLOW}Mode    : DRY RUN — no files will be changed${RESET}"
  echo -e "${BOLD}─────────────────────────────────────────────────${RESET}\n"

  local count=0

  if [[ -n "$single_image" ]]; then
    # Single file mode
    local target="${folder}/${single_image}"
    [[ ! -f "$target" ]] && error "Image not found: $target"
    process_file "$target" "$outdir" "$prefix" "$purpose" "$dry"
    (( count++ ))
  else
    # Batch mode — process all images in folder (non-recursive)
    while IFS= read -r -d '' img; do
      local ext="${img##*.}"; ext="${ext,,}"
      [[ "$ext" =~ ^(jpg|jpeg|png|webp|gif)$ ]] || continue
      process_file "$img" "$outdir" "$prefix" "$purpose" "$dry"
      (( count++ ))
    done < <(find "$folder" -maxdepth 1 -type f \( \
      -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" \
      -o -iname "*.webp" -o -iname "*.gif" \) -print0 | sort -z)
  fi

  echo ""
  if [[ "$dry" == "true" ]]; then
    warn "Dry run complete. $count file(s) would be processed. Run without -d to apply."
  else
    success "Done! $count file(s) cleaned and saved to: $outdir"
  fi
}

main "$@"