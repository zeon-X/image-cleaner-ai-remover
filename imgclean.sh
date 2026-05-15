#!/usr/bin/env bash
# =============================================================================
#  imgclean — Strip AI credits, rename & optionally optimize branding images
#  Usage: imgclean -f <folder> -p <purpose> [options]
# =============================================================================
set -uo pipefail

# ── Colors ────────────────────────────────────────────────────────────────────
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
                 e.g.  gozeonx   or   rich-cotton
  -p <purpose>   Label for the output (used in logs only)
                   social | web | print

${BOLD}Optional:${RESET}
  -i <image>     Target a single image file inside the folder
  -n <prefix>    Custom name prefix  (default: folder-basename)
                 e.g.  -n rcg  →  rcg-a3f9b2.png
  -o <outdir>    Output directory    (default: <folder>/cleaned)
  -O             Optimize images (compress file size, no resize)
  -R <WxH>       Resize images  e.g. -R 1080x1080  (requires -O)
  -d             Dry run — show what would happen, touch nothing
  -h             Show this help

${BOLD}Examples:${RESET}
  # Strip metadata + rename only (no image changes) — DEFAULT
  imgclean -f rich-cotton -p social

  # Strip + rename + compress (no resize)
  imgclean -f rich-cotton -p social -O

  # Strip + rename + compress + resize to 1080x1080
  imgclean -f rich-cotton -p social -O -R 1080x1080

  # Single image
  imgclean -f rich-cotton -p social -i "ChatGPT Image May 15, 2026, 02_40_37 PM.png"

  # Custom prefix + dry run
  imgclean -f gozeonx -p social -n gzx -d

${BOLD}Dependencies (auto-checked):${RESET}
  exiftool    brew install exiftool
  ffmpeg      brew install ffmpeg        (needed for -O)
  imagemagick brew install imagemagick   (fallback for -O)
EOF
  exit 0
}

# ── Dependency check ──────────────────────────────────────────────────────────
check_deps() {
  local missing=()
  command -v exiftool &>/dev/null || missing+=(exiftool)

  if [[ ${#missing[@]} -gt 0 ]]; then
    error "Missing dependencies: ${missing[*]}\n\nInstall with:\n  brew install exiftool"
  fi
}

check_optimize_deps() {
  if ! command -v ffmpeg &>/dev/null && ! command -v convert &>/dev/null; then
    error "-O requires ffmpeg or imagemagick.\n\nInstall with:\n  brew install ffmpeg"
  fi
}

# ── Random suffix ─────────────────────────────────────────────────────────────
rand6() { LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 6; }

# ── Extract a meaningful hint from EXIF ───────────────────────────────────────
extract_hint() {
  local file="$1"
  local hint=""

  hint=$(exiftool -s3 -Description           "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -Comment               "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -XMP:Prompt            "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -XMP:Title             "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')
  [[ -z "$hint" ]] && \
  hint=$(exiftool -s3 -IPTC:Caption-Abstract "$file" 2>/dev/null | head -c 40 | tr -s ' ' '_' | tr -dc 'a-zA-Z0-9_-')

  hint=$(echo "$hint" | tr '[:upper:]' '[:lower:]' | sed 's/[_-]*$//')
  echo "$hint"
}

# ── Strip ALL metadata ────────────────────────────────────────────────────────
strip_meta() {
  local file="$1" dry="$2"
  if [[ "$dry" == "true" ]]; then
    info "  [dry] Would strip all metadata"
    return
  fi
  exiftool -all= -overwrite_original -q "$file"
}

# ── Optimize image (compress; resize only if -R given) ────────────────────────
optimize_image() {
  local src="$1" dst="$2" resize="$3" dry="$4"

  if [[ "$dry" == "true" ]]; then
    if [[ -n "$resize" ]]; then
      info "  [dry] Would optimize + resize to $resize → $(basename "$dst")"
    else
      info "  [dry] Would optimize (compress only) → $(basename "$dst")"
    fi
    return
  fi

  if command -v ffmpeg &>/dev/null; then
    if [[ -n "$resize" ]]; then
      local w h
      w=$(echo "$resize" | cut -dx -f1)
      h=$(echo "$resize" | cut -dx -f2)
      ffmpeg -y -i "$src" \
        -vf "scale=${w}:${h}:force_original_aspect_ratio=decrease" \
        -q:v 3 "$dst" -loglevel error
    else
      ffmpeg -y -i "$src" -q:v 3 "$dst" -loglevel error
    fi
  else
    if [[ -n "$resize" ]]; then
      convert "$src" -resize "${resize}>" -quality 85 "$dst"
    else
      convert "$src" -quality 85 "$dst"
    fi
  fi
}

# ── Process one file ──────────────────────────────────────────────────────────
process_file() {
  local src="$1" outdir="$2" prefix="$3" optimize="$4" resize="$5" dry="$6"
  local ext
  ext=$(echo "${src##*.}" | tr '[:upper:]' '[:lower:]')
  local hint rand new_name dst

  info "Processing: $(basename "$src")"

  # 1. Extract hint from metadata BEFORE any changes
  hint=$(extract_hint "$src")
  rand=$(rand6)

  if [[ -n "$hint" ]]; then
    new_name="${prefix}-${hint}-${rand}.${ext}"
    info "  Metadata hint → $new_name"
  else
    new_name="${prefix}-${rand}.${ext}"
    info "  No metadata hint → $new_name"
  fi

  dst="${outdir}/${new_name}"

  if [[ "$dry" == "true" ]]; then
    if [[ "$optimize" == "true" ]]; then
      optimize_image "$src" "$dst" "$resize" "$dry"
    else
      info "  [dry] Would copy as-is → $(basename "$dst")"
    fi
    strip_meta "$dst" "$dry"
    return
  fi

  # 2. Copy or optimize to dst (originals are never touched)
  if [[ "$optimize" == "true" ]]; then
    optimize_image "$src" "$dst" "$resize" "$dry"
  else
    cp "$src" "$dst"
  fi

  # 3. Strip all metadata from the output copy
  strip_meta "$dst" "$dry"
  success "  Saved → $dst"
}

# ── Main ──────────────────────────────────────────────────────────────────────
main() {
  banner
  check_deps

  local folder="" purpose="" single_image="" prefix="" outdir=""
  local optimize="false" resize="" dry="false"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -f) folder="$2";       shift 2 ;;
      -p) purpose="$2";      shift 2 ;;
      -i) single_image="$2"; shift 2 ;;
      -n) prefix="$2";       shift 2 ;;
      -o) outdir="$2";       shift 2 ;;
      -O) optimize="true";   shift   ;;
      -R) resize="$2";       shift 2 ;;
      -d) dry="true";        shift   ;;
      -h|--help) usage ;;
      *) error "Unknown option: $1  (run imgclean -h for help)" ;;
    esac
  done

  [[ -z "$folder"  ]] && error "-f <folder> is required"
  [[ -z "$purpose" ]] && error "-p <purpose> is required"
  [[ ! -d "$folder" ]] && error "Folder not found: $folder"
  [[ -n "$resize" && "$optimize" != "true" ]] && error "-R requires -O flag"

  [[ "$optimize" == "true" ]] && check_optimize_deps

  [[ -z "$prefix" ]] && prefix=$(basename "$folder")
  [[ -z "$outdir" ]] && outdir="${folder}/cleaned"

  if [[ "$dry" == "false" ]]; then
    mkdir -p "$outdir"
  else
    info "[dry] Would create output dir: $outdir"
  fi

  echo -e "${BOLD}── Settings ─────────────────────────────────────${RESET}"
  echo -e "  Folder   : $folder"
  echo -e "  Purpose  : $purpose"
  echo -e "  Prefix   : $prefix"
  echo -e "  Output   : $outdir"
  echo -e "  Optimize : $optimize"
  [[ -n "$resize"       ]] && echo -e "  Resize   : $resize"
  [[ -n "$single_image" ]] && echo -e "  Target   : $single_image"
  [[ "$dry" == "true"   ]] && echo -e "  ${YELLOW}Mode     : DRY RUN — no files will be changed${RESET}"
  echo -e "${BOLD}─────────────────────────────────────────────────${RESET}\n"

  local count=0

  if [[ -n "$single_image" ]]; then
    local target="${folder}/${single_image}"
    [[ ! -f "$target" ]] && error "Image not found: $target"
    process_file "$target" "$outdir" "$prefix" "$optimize" "$resize" "$dry"
    (( count++ ))
  else
    while IFS= read -r -d '' img; do
      process_file "$img" "$outdir" "$prefix" "$optimize" "$resize" "$dry"
      (( count++ ))
    done < <(find "$folder" -maxdepth 1 -type f \( \
      -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" \
      -o -iname "*.webp" -o -iname "*.gif" \) -print0 | sort -z)
  fi

  echo ""
  if [[ "$dry" == "true" ]]; then
    warn "Dry run complete. $count file(s) would be processed. Run without -d to apply."
  else
    success "Done! $count file(s) processed → $outdir"
  fi
}

main "$@"
