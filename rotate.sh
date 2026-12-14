#!/usr/bin/env bash
# rotate.sh - deploy the Chungus addons, tag verified builds, restore.
#
#   ./rotate.sh deploy ["commit message"]   commit source, back up live, copy source over
#   ./rotate.sh mark [tag] [--push]         tag the commit that was just deployed as verified
#   ./rotate.sh restore [archive]           restore the pre-deploy live addons
#   ./rotate.sh status                      source vs live, versions, last deploy
#   ./rotate.sh list                        backups and working tags
#
# ./Addons is the source of truth. The game's AddOns folder is a deployment
# target. Backups/ is not versioned and holds the pre-deploy live tarballs;
# tags are the long-term record of builds that were verified in game.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$REPO/Addons"
BACKUPS="$REPO/Backups"
STATE="$BACKUPS/last_deploy"
STAMP="$(date +%d%m%Y_%H%M%S)"
DATE_TAG="$(date +%F_%H%M)"

# Deployment target (not versioned). Set WOW_ADDONS_DIR, or create
# .deploy.local next to this script:  WOW_ADDONS_DIR="/path/to/.../Interface/AddOns"
if [[ -z "${WOW_ADDONS_DIR:-}" && -f "$REPO/.deploy.local" ]]; then
  # shellcheck disable=SC1091
  source "$REPO/.deploy.local"
fi
LIVE="${WOW_ADDONS_DIR:-}"

say() { printf '==> %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[[ -d "$SRC" ]] || die "missing source dir: $SRC"
mkdir -p "$BACKUPS"

source_addons() {
  local out=() path
  shopt -s nullglob
  for path in "$SRC"/Chungus*; do
    [[ -d "$path" ]] && out+=("$(basename "$path")")
  done
  shopt -u nullglob
  ((${#out[@]})) && printf '%s\n' "${out[@]}"
}

live_addons() {
  local out=() path
  [[ -n "$LIVE" && -d "$LIVE" ]] || return 0
  shopt -s nullglob
  for path in "$LIVE"/Chungus*; do
    [[ -d "$path" ]] && out+=("$(basename "$path")")
  done
  shopt -u nullglob
  ((${#out[@]})) && printf '%s\n' "${out[@]}"
}

toc_version() {
  local addon=$1 f
  shopt -s nullglob
  for f in "$SRC/$addon"/*.toc; do
    awk -F': ' '/^## Version:/ { print $2; exit }' "$f"
  done
  shopt -u nullglob
}

load_state() {
  STATE_COMMIT="" STATE_TIME="" STATE_ARCHIVE="" STATE_ADDONS=""
  [[ -f "$STATE" ]] || return 1
  local key value
  while IFS='=' read -r key value; do
    case "$key" in
      commit)  STATE_COMMIT=$value ;;
      time)    STATE_TIME=$value ;;
      archive) STATE_ARCHIVE=$value ;;
      addons)  STATE_ADDONS=$value ;;
    esac
  done < "$STATE"
  [[ -n "$STATE_COMMIT" ]]
}

record_state() {
  local commit=$1 archive=$2 addon_list=$3
  {
    printf 'commit=%s\n' "$commit"
    printf 'time=%s\n' "$STAMP"
    printf 'archive=%s\n' "$archive"
    printf 'addons=%s\n' "$addon_list"
  } > "$STATE"
}

backup_live() {
  local tag=$1
  need_live
  local -a addons=()
  mapfile -t addons < <(live_addons)
  if ((${#addons[@]} == 0)); then
    say "no live Chungus* addons to back up"
    return 0
  fi
  local archive="$BACKUPS/Chungus_${tag}_${STAMP}.tar.gz"
  say "backing up live: ${addons[*]}"
  tar -czf "$archive" -C "$LIVE" "${addons[@]}"
  tar -tzf "$archive" >/dev/null || die "backup is not readable: $archive"
  say "backup written: ${archive#"$REPO"/}"
  printf '%s\n' "$archive"
}

need_live() {
  [[ -n "$LIVE" ]] || die "WOW_ADDONS_DIR is not set (export it or put WOW_ADDONS_DIR=... in .deploy.local)"
  [[ -d "$LIVE" ]] || die "missing live AddOns dir: $LIVE"
}

deploy() {
  need_live
  cd "$REPO"
  git add -A
  if git diff --cached --quiet; then
    say "no source changes to commit"
  else
    local message=${1:-"deploy: $STAMP"}
    git commit -q -m "$message"
    say "committed: $message"
  fi
  local commit
  commit=$(git rev-parse --short HEAD)

  local -a src_now=() live_now=() new_addons=()
  mapfile -t src_now < <(source_addons)
  mapfile -t live_now < <(live_addons)
  ((${#src_now[@]})) || die "no Chungus* addons in $SRC"

  local name found existing
  for name in "${src_now[@]}"; do
    found=0
    for existing in "${live_now[@]}"; do
      if [[ $existing == "$name" ]]; then found=1; break; fi
    done
    ((found)) || new_addons+=("$name")
  done

  local archive=""
  if ((${#live_now[@]})); then
    archive=$(backup_live backup)
  else
    say "first install: no live addons to back up"
  fi

  if ((${#live_now[@]})); then
    say "removing live: ${live_now[*]}"
    for name in "${live_now[@]}"; do
      rm -rf -- "${LIVE:?}/$name"
    done
  fi

  say "deploying: $SRC -> $LIVE"
  for name in "${src_now[@]}"; do
    cp -a "$SRC/$name" "$LIVE/"
  done

  record_state "$commit" "$archive" "${src_now[*]}"

  say "deployed commit $commit"
  if ((${#new_addons[@]})); then
    say "new addon folder(s): ${new_addons[*]}"
    say "a full client restart is needed before a new folder can load (not just /reload)"
  else
    say "/reload (or restart) to load the deployed files"
  fi
  say "test in game; if it works: ./rotate.sh mark"
  say "if it breaks:            ./rotate.sh restore"
}

mark() {
  cd "$REPO"
  load_state || die "no deploy recorded; run ./rotate.sh deploy first"
  local tag=${1:-"working/$DATE_TAG"}
  local push=0
  [[ ${2:-} == --push ]] && push=1
  if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    die "tag already exists: $tag"
  fi
  git tag -a "$tag" "$STATE_COMMIT" -m "Verified working in game ($STATE_TIME)"
  say "tagged $tag -> $STATE_COMMIT"
  if ((push)); then
    git push origin "$tag"
  else
    say "to publish: git push origin $tag"
  fi
}

restore() {
  need_live
  local archive=${1:-}
  if [[ -z "$archive" ]]; then
    if load_state && [[ -n "$STATE_ARCHIVE" && -f "$STATE_ARCHIVE" ]]; then
      archive=$STATE_ARCHIVE
    else
      archive=$(ls -1t "$BACKUPS"/Chungus_*.tar.gz 2>/dev/null | sed -n '1p' || true)
    fi
  fi
  [[ -n "$archive" && -f "$archive" ]] || die "no backup found (looked in ${BACKUPS#"$REPO"/})"
  tar -tzf "$archive" >/dev/null || die "backup is not readable: $archive"

  say "restoring: ${archive#"$REPO"/}"
  local -a live_now=()
  mapfile -t live_now < <(live_addons)
  if ((${#live_now[@]})); then
    local pre="$BACKUPS/Chungus_pre_restore_${STAMP}.tar.gz"
    tar -czf "$pre" -C "$LIVE" "${live_now[@]}"
    say "current live saved: ${pre#"$REPO"/}"
  fi

  local name
  for name in "${live_now[@]}"; do
    rm -rf -- "${LIVE:?}/$name"
  done
  tar -xzf "$archive" -C "$LIVE"

  local -a restored=()
  mapfile -t restored < <(tar -tzf "$archive" | awk -F/ 'NF > 1 { print $1 }' | sort -u)
  local changed=0
  for name in "${restored[@]}"; do
    [[ -d "$LIVE/$name" ]] || changed=1
  done
  for name in "${live_now[@]}"; do
    [[ -d "$LIVE/$name" ]] || changed=1
  done
  if ((changed)); then
    say "the set of addon folders changed; a full client restart is safest"
  else
    say "restored; /reload (or restart the client)"
  fi
  say "the rolled-back deploy is still in git history: git log"
}

status() {
  cd "$REPO"
  say "repo: $(git rev-parse --abbrev-ref HEAD) @ $(git rev-parse --short HEAD)"
  if [[ -n "$(git status --porcelain)" ]]; then
    say "working tree: dirty"
  else
    say "working tree: clean"
  fi

  local -a src_now=() live_now=()
  mapfile -t src_now < <(source_addons)
  mapfile -t live_now < <(live_addons)
  local name version
  for name in "${src_now[@]}"; do
    version=$(toc_version "$name")
    if [[ -d "$LIVE/$name" ]]; then
      if diff -rq "$SRC/$name" "$LIVE/$name" >/dev/null 2>&1; then
        say "$name: v${version:-?}, live in sync"
      else
        say "$name: v${version:-?}, live DIFFERS"
      fi
    else
      say "$name: v${version:-?}, not deployed"
    fi
  done
  for name in "${live_now[@]}"; do
    [[ -d "$SRC/$name" ]] || say "$name: live-only, not in repo"
  done

  if load_state; then
    say "last deploy: $STATE_COMMIT at $STATE_TIME"
    if [[ -n "$STATE_ARCHIVE" ]]; then
      say "pre-deploy backup: ${STATE_ARCHIVE#"$REPO"/}"
    fi
  else
    say "last deploy: none recorded"
  fi
}

list_all() {
  say "backups (newest first):"
  { ls -1t "$BACKUPS"/*.tar.gz 2>/dev/null || true; } | while read -r f; do
    printf '  %-7s %s\n' "$(du -h "$f" | cut -f1)" "$(basename "$f")"
  done
  say "working tags:"
  git -C "$REPO" tag -n1 --sort=-creatordate | sed -n '1,20p'
}

case "${1:-}" in
  deploy)
    shift
    deploy "${1:-}"
    ;;
  mark)
    shift
    mark "${1:-}" "${2:-}"
    ;;
  restore)
    shift
    restore "${1:-}"
    ;;
  status)
    status
    ;;
  list)
    list_all
    ;;
  *)
    cat <<'EOF'
usage: ./rotate.sh <command> [args]

  deploy ["commit message"]   commit source, back up live, deploy Addons/
  mark [tag] [--push]         tag the deployed commit as verified working
  restore [archive]           restore the pre-deploy live addons (or an archive)
  status                      source vs live, versions, last deploy
  list                        backups and working tags

Examples:
  ./rotate.sh deploy "feat: bigger quest log"
  # /reload, test in game
  ./rotate.sh mark working/2026-12-14
  ./rotate.sh restore         # if the build is broken
EOF
    exit 1
    ;;
esac
