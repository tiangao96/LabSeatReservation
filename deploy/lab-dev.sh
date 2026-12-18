#!/usr/bin/env bash
# ============================================================================
# lab-dev.sh - server-side compile-and-patch tool for the Lab System
# Edit decompiled sources on the server -> compile with javac -> patch back into the jar -> restart
#
# Usage:
#   ./lab-dev.sh list [keyword]           list editable source files
#   ./lab-dev.sh edit <class or path>     edit a source file in vim (e.g. WorkstationService)
#   ./lab-dev.sh view <class or path>     print a source file
#   ./lab-dev.sh compile <class or path>  compile the class and patch it into the jar (automatic backup)
#   ./lab-dev.sh deploy                   restart the service (after the jar changes)
#   ./lab-dev.sh rollback                 restore the previous jar backup and restart
#   ./lab-dev.sh backups                  list jar backups
#   ./lab-dev.sh status                   service status
#   ./lab-dev.sh logs [lines]             show the most recent log lines
#   ./lab-dev.sh diff                     diff src against the baseline (change list)
#
# Examples:
#   ./lab-dev.sh edit WorkstationService
#   ./lab-dev.sh compile WorkstationService
#   ./lab-dev.sh deploy
# ============================================================================
set -euo pipefail

DEV=/opt/lab-dev
SRC=$DEV/src
BASELINE=$DEV/baseline/BOOT-INF/classes
DEPS=$DEV/deps/BOOT-INF/lib
OUT=$DEV/out
BACKUP_DIR=$DEV/backup
JAR=/root/lab-server/lab-server-0.1.0.jar
DEPLOY=/root/lab-server/lab-deploy.sh

# ---------- Helpers ----------
log()  { echo "[$(date '+%F %T')] $*"; }

find_java() {
  local name="$1"
  if [ -f "$SRC/$name" ]; then echo "$SRC/$name"; return 0; fi
  # Accepts a class name (e.g. WorkstationService) or a package-qualified path
  local f
  f=$(find "$SRC" -name "${name##*/}.java" -o -name "${name##*/}" 2>/dev/null | head -1)
  if [ -n "$f" ]; then echo "$f"; return 0; fi
  return 1
}

cls_of() {
  # /opt/lab-dev/src/com/lab/.../X.java -> com.lab....X
  local f="$1"
  echo "${f#$SRC/}" | sed 's/\.java$//' | tr '/' '.'
}

# ---------- Subcommands ----------
cmd_list() {
  local kw="${1:-}"
  echo "== source files ($SRC)=="
  if [ -n "$kw" ]; then
    find "$SRC" -name '*.java' | grep -i "$kw" | sed "s|$SRC/||"
  else
    find "$SRC" -name '*.java' | sed "s|$SRC/||" | sort
  fi
}

cmd_edit() {
  local f; f=$(find_java "$1") || { echo "not found: $1(try: ./lab-dev.sh list <keyword>)"; exit 1; }
  log "edit: $f"
  vim "$f"
  log "saved. To compile and deploy: ./lab-dev.sh compile $1 && ./lab-dev.sh deploy"
}

cmd_view() {
  local f; f=$(find_java "$1") || { echo "not found: $1"; exit 1; }
  cat -n "$f"
}

cmd_compile() {
  local f; f=$(find_java "$1") || { echo "not found: $1"; exit 1; }
  local cls; cls=$(cls_of "$f")
  local class_file="$OUT/BOOT-INF/classes/${f#$SRC/}"
  class_file="${class_file%.java}.class"

  log "compile: $cls"
  log "  source file: $f"
  mkdir -p "$(dirname "$class_file")"
  if ! javac -encoding UTF-8 \
      -cp "$BASELINE:$DEPS/*" \
      -d "$OUT/BOOT-INF/classes" \
      "$f" 2>&1 | tee /tmp/lab-dev-compile.log; then
    log "❌ compilation failed, see the errors above. The jar is unchanged."
    exit 1
  fi
  [ -f "$class_file" ] || { log "❌ compiled class not found: $class_file"; exit 1; }
  log "✅ compiled successfully: $class_file"

  # Automatic jar backup (once per day)
  local bak="$BACKUP_DIR/lab-server-$(date +%Y%m%d-%H%M%S).jar.bak"
  mkdir -p "$BACKUP_DIR"
  cp "$JAR" "$bak"
  log "backed up jar -> $bak"

  # Patch back into the jar
  ( cd "$OUT" && jar uf "$JAR" "BOOT-INF/classes/${f#$SRC/}" "${class_file#$OUT/}" 2>/dev/null \
    || jar uf "$JAR" -C "$OUT" "${class_file#$OUT/}" )
  log "updated the jar: ${class_file#$OUT/}"
  log "next: ./lab-dev.sh deploy(takes effect after restart)"
}

cmd_deploy() {
  log "restarting the service..."
  "$DEPLOY" restart
  log "done. Verify with ./lab-dev.sh status / logs"
}

cmd_rollback() {
  local latest
  latest=$(ls -t "$BACKUP_DIR"/*.jar.bak 2>/dev/null | head -1) || { echo "no backup to roll back to"; exit 1; }
  log "rolling back to: $latest"
  cp "$latest" "$JAR"
  log "jar restored, restarting..."
  "$DEPLOY" restart
}

cmd_backups() { ls -lt "$BACKUP_DIR"/*.jar.bak 2>/dev/null || echo "no backups yet"; }

cmd_status() { "$DEPLOY" status; }

cmd_logs() {
  local n="${1:-50}"
  tail -n "$n" /root/lab-server/logs/app.log
}

cmd_diff() {
  echo "== change list (src vs jar baseline)=="
  # No baseline sources available; fall back to comparing compiled artefact timestamps
  find "$SRC" -name '*.java' -newer "$JAR" 2>/dev/null | sed "s|$SRC/||" || true
  echo "(source files newer than the jar are listed above; empty means no changes yet)"
}

usage() {
  sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
}

main() {
  case "${1:-}" in
    list)     cmd_list "${2:-}";;
    edit)     cmd_edit "$2";;
    view)     cmd_view "$2";;
    compile)  cmd_compile "$2";;
    deploy)   cmd_deploy;;
    rollback) cmd_rollback;;
    backups)  cmd_backups;;
    status)   cmd_status;;
    logs)     cmd_logs "${2:-50}";;
    diff)     cmd_diff;;
    *)        usage;;
  esac
}

main "$@"
