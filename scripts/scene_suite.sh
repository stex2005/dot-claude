#!/bin/bash
# Regression scene suite: critical scenes as <case>.pkl + <case>.json, untrimmed source in originals/.
#   scene_suite.sh name <src.pkl> <box> <code> --session S [--closeup|--multipick]   print the case name for a box
#   scene_suite.sh add <src.pkl> <case> [--remove ID,ID..] [--session S] [--force] [--set key=value]...
#   scene_suite.sh rename <case> <new>        rename a case (pkl, json, original)
#   scene_suite.sh load <case> --session S    copy a case into a session's debugger uploads
#   scene_suite.sh list                        one line per case
#   scene_suite.sh check                       every case has pkl, json and original; shas match
#   scene_suite.sh index                       rewrite README.md from the case files
# <case> = <flag>_<shelf>_<column>[_<size>]_<code>, the real-box e2e naming (tests/_extract_real_boxes.py
# categorize) plus the scan's code: e.g. regular_bottom_left_narrow_cmwsc. Lowercase, no dashes.
# --remove trims through a running /pr-sim session's debugger (Exclude, then update-scene), so the kept
# boxes keep their ids. --set adds fields to the json: phase, symptom, robot, container, scan_id, sw,
# recorded, boxes, grasp, expect, notes, log (a list field takes comma-separated values: boxes, removed).
set -euo pipefail
SUITE=${SCENE_SUITE:-$HOME/Data/scenes}; OV=${PR_SESSION_OVERLAYS:-$HOME/ros_overlays}
WS=${PR_SESSION_WS:-$HOME/ros_ws}
# The S3 set these cases will join (asset_manager layout: <repo>/tests/<suite>/<file>).
S3_PREFIX=s3://contoro-unloading-robot/unloading_robot_task_executor/tests/regression_scenes
NAME_RE='^(regular|closeup|autorecovery|multipick)_(top|mid|bottom|floor)_(left|center|right)(_[a-z0-9]+)+$'
NAME_HELP='<flag>_<shelf>_<column>[_<size>]_<code> (lowercase, no dashes), e.g. regular_bottom_left_narrow_cmwsc'
LIST_FIELDS=" boxes removed "

die() { echo "error: $*" >&2; exit 1; }
sha() { sha256sum "$1" | cut -d' ' -f1; }
session() { # sets PORT and UPLOADS for session $1
  local E=$OV/$1_ws/session.env; [ -f "$E" ] || die "no session '$1' (start one with /pr-sim)"
  PORT=$(sed -n 's/^PORT=//p' "$E"); UPLOADS=$WS/src/.worktrees/$1/unloading_robot_debugger/uploads
  [ -d "$UPLOADS" ] || die "session '$1' has no debugger uploads at $UPLOADS"
  curl -sf "localhost:$PORT/api/scenes" >/dev/null || die "session '$1' debugger is not up on $PORT (/pr-sim up $1)"
}
api() { curl -sf -X "$1" "localhost:$PORT/api/$2" -H 'Content-Type: application/json' ${3:+-d "$3"}; }
box_ids() { api GET "scene/$1" | jq -c '[.boxes[].id] | sort'; }

add() {
  local src=$1 case=$2; shift 2; local remove="" sess="" force=0; local -a sets=()
  while [ $# -gt 0 ]; do case $1 in
    --remove) remove=$2; shift 2;; --session) sess=$2; shift 2;; --force) force=1; shift;;
    --set) sets+=("$2"); shift 2;; *) die "unknown option $1";; esac; done
  [ -f "$src" ] || die "no file $src"
  [[ $case =~ $NAME_RE ]] || die "case name '$case' does not match $NAME_HELP"
  mkdir -p "$SUITE/originals"
  [ $force = 1 ] || [ ! -e "$SUITE/$case.json" ] || die "case $case exists (--force to replace)"
  # Re-trim from the case's own original: keep its source and metadata, --set overrides.
  local orig=$SUITE/originals/$case.pkl prev="{}" srcpath; srcpath=$(readlink -f "$src")
  local retrim=0; [ "$srcpath" = "$(readlink -f "$orig" 2>/dev/null)" ] && retrim=1
  if [ $retrim = 1 ] && [ -f "$SUITE/$case.json" ]; then
    prev=$(cat "$SUITE/$case.json"); srcpath=$(jq -r .source.path <<<"$prev")
  fi
  local removed="[]"
  if [ -n "$remove" ]; then
    [ -n "$sess" ] || die "--remove needs --session <name> (a running /pr-sim session)"
    session "$sess"; local f=$case.pkl ids; ids=$(jq -cn --arg s "$remove" '$s | split(",") | map(tonumber)')
    cp -f "$src" "$UPLOADS/$f"
    local before; before=$(box_ids "$f")
    jq -e --argjson b "$before" 'all(.[]; . as $i | $b | index($i))' <<<"$ids" >/dev/null \
      || { rm -f "$UPLOADS/$f" "$UPLOADS/.local/$f"; die "--remove $remove: not every id is in the scene"; }
    api DELETE "excluded-boxes/$f" >/dev/null
    api POST "exclude-boxes/$f" "{\"box_ids\":$ids}" >/dev/null
    api POST "update-scene/$f" >/dev/null
    api DELETE "excluded-boxes/$f" >/dev/null
    local after; after=$(box_ids "$f")
    # Ids must survive: after == before minus the removed ones.
    jq -en --argjson b "$before" --argjson a "$after" --argjson r "$ids" '($b - $r) == $a' >/dev/null \
      || { rm -f "$UPLOADS/$f" "$UPLOADS/.local/$f"; die "trim changed box ids (before $before, after $after)"; }
    mv -f "$UPLOADS/$f" "$SUITE/$f"; rm -f "$UPLOADS/.local/$f"; removed=$ids
  else
    cp -f "$src" "$SUITE/$case.pkl"
  fi
  [ $retrim = 1 ] || cp -f "$src" "$orig"  # only once the case itself is written
  local json; json=$(jq --arg case "$case" --arg src "$srcpath" --arg osha "$(sha "$orig")" \
    --arg sha "$(sha "$SUITE/$case.pkl")" --argjson removed "$removed" --arg added "$(date +%F)" \
    '. + {case:$case, source:{path:$src, sha256:$osha}, sha256:$sha, removed:$removed, added:(.added // $added)}' <<<"$prev")
  for kv in "${sets[@]}"; do
    local k=${kv%%=*} v=${kv#*=}
    [[ $LIST_FIELDS == *" $k "* ]] \
      && json=$(jq --arg k "$k" --arg v "$v" '.[$k] = ($v | split(",") | map(tonumber? // .))' <<<"$json") \
      || json=$(jq --arg k "$k" --arg v "$v" '.[$k] = $v' <<<"$json")
  done
  printf '%s\n' "$json" >"$SUITE/$case.json"
  echo "added $case ($(jq -r '.removed | length' <<<"$json") boxes removed)"
  index >/dev/null
}

# The real-box e2e categorize() rules, on the box centre in world and size [depth, height, width].
name() {
  local src=$1 box=$2 code=$3; shift 3; local sess="" closeup=0 multi=0
  while [ $# -gt 0 ]; do case $1 in --session) sess=$2; shift 2;; --closeup) closeup=1; shift;; --multipick) multi=1; shift;; *) die "unknown option $1";; esac; done
  [ -n "$sess" ] || die "name needs --session <name>"; [ -f "$src" ] || die "no file $src"
  [[ $code =~ ^[a-z0-9]+$ ]] || die "code '$code': lowercase letters and digits only"
  session "$sess"; local f=_name_$$.pkl; cp -f "$src" "$UPLOADS/$f"
  local out; out=$(api GET "scene/$f" | jq -r --argjson b "$box" --argjson cu "$closeup" --argjson mp "$multi" --arg code "$code" '
    (.boxes[] | select(.id == $b)) as $x | $x.center_position as $c | ($x.size) as [$d, $h, $w] |
    (if $x.auto_recovery then "autorecovery" elif $mp == 1 then "multipick" elif $cu == 1 then "closeup" else "regular" end) as $flag |
    (if $x.auto_recovery then "floor" elif $c.z > 1.85 then "top" elif $c.z > 0.55 then "mid" else "bottom" end) as $shelf |
    (if $c.x < -0.40 then "left" elif $c.x > 0.40 then "right" else "center" end) as $col |
    (if $h < 0.20 then "flat" elif $h > 0.50 then "tall" elif $w < 0.30 then "narrow" elif $w > 0.48 then "wide"
     elif $d > 0.70 then "long" else "cube" end) as $size |
    "\($flag)_\($shelf)_\($col)_\($size)_\($code)"') || true
  rm -f "$UPLOADS/$f" "$UPLOADS/.local/$f"
  [ -n "$out" ] || die "box $box not in $src"; echo "$out"
}

rename() {
  local old=$1 new=$2
  [ -f "$SUITE/$old.json" ] || die "no case $old"; [ ! -e "$SUITE/$new.json" ] || die "case $new exists"
  [[ $new =~ $NAME_RE ]] || die "case name '$new' does not match $NAME_HELP"
  mv "$SUITE/$old.pkl" "$SUITE/$new.pkl"; mv "$SUITE/originals/$old.pkl" "$SUITE/originals/$new.pkl"
  jq --arg n "$new" '.case = $n' "$SUITE/$old.json" >"$SUITE/$new.json" && rm "$SUITE/$old.json"
  echo "renamed $old -> $new"; index >/dev/null
}

load() {
  local case=$1; shift; local sess=""
  while [ $# -gt 0 ]; do case $1 in --session) sess=$2; shift 2;; *) die "unknown option $1";; esac; done
  [ -n "$sess" ] || die "load needs --session <name>"
  [ -f "$SUITE/$case.pkl" ] || die "no case $case"
  session "$sess"; cp -f "$SUITE/$case.pkl" "$UPLOADS/"; echo "loaded $case.pkl into session $sess (http://localhost:$PORT)"
}

cases() { ls "$SUITE"/*.json 2>/dev/null | sort; }

list() {
  local j; for j in $(cases); do
    jq -r '[.case, (.boxes // [] | map(tostring) | join("+")), (.expect // "-")] | join("  |  ")' "$j"; done
}

check() {
  local bad=0 j c
  for j in $(cases); do c=$(jq -r .case "$j")
    [ -f "$SUITE/$c.pkl" ] || { echo "$c: missing $c.pkl"; bad=1; continue; }
    [ -f "$SUITE/originals/$c.pkl" ] || { echo "$c: missing originals/$c.pkl"; bad=1; }
    [ "$(sha "$SUITE/$c.pkl")" = "$(jq -r .sha256 "$j")" ] || { echo "$c: $c.pkl changed since it was added"; bad=1; }
    [ ! -f "$SUITE/originals/$c.pkl" ] || [ "$(sha "$SUITE/originals/$c.pkl")" = "$(jq -r .source.sha256 "$j")" ] \
      || { echo "$c: original changed since it was added"; bad=1; }
    [[ $c =~ $NAME_RE ]] || { echo "$c: name does not match the pattern"; bad=1; }
  done
  local p; for p in "$SUITE"/*.pkl; do [ -e "$p" ] || continue
    [ -f "${p%.pkl}.json" ] || { echo "$(basename "$p"): no json"; bad=1; }; done
  [ $bad = 0 ] && echo "ok: $(cases | wc -l) cases"; return $bad
}

index() {
  { echo "# Regression scenes"
    echo
    echo "Critical scenes for the planner regression suite. Each case is \`<case>.pkl\` (trimmed scene, box ids"
    echo "unchanged), \`<case>.json\` (what it checks and where it came from) and \`originals/<case>.pkl\` (untrimmed)."
    echo "Generated by \`~/.claude/scripts/scene_suite.sh index\`; edit the json, not this file. Names follow the"
    echo "real-box e2e set (\`<flag>_<shelf>_<column>_<size>\`) plus the scan code; the set goes to \`$S3_PREFIX/\`."
    echo
    echo "| Case | Phase | Boxes | Expect | Source |"
    echo "|---|---|---|---|---|"
    local j; for j in $(cases); do
      jq -r '"| \(.case) | \(.phase // "") | \(.boxes // [] | map(tostring) | join("+")) | \(.expect // "") | \([.robot, .container, (if .scan_id then "scan \(.scan_id)" else null end)] | map(select(.)) | join(", ")) |"' "$j"
    done; } >"$SUITE/README.md"
  echo "wrote $SUITE/README.md"
}

cmd=${1:-}; [ $# -gt 0 ] && shift
case $cmd in
  name) [ $# -ge 3 ] || die "usage: name <src.pkl> <box> <code> --session S [--closeup|--multipick]"; name "$@";;
  add) [ $# -ge 2 ] || die "usage: add <src.pkl> <case> [options]"; add "$@";;
  rename|mv) [ $# -eq 2 ] || die "usage: rename <case> <new>"; rename "$@";;
  load) [ $# -ge 1 ] || die "usage: load <case> --session S"; load "$@";;
  list|ls) list;; check) check;; index) index;;
  *) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2;;
esac
