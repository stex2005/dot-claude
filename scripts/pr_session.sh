#!/bin/bash
# Debugger sim session for PRs/branches: detached worktrees + catkin overlay + master/debugger.
#   pr_session.sh setup <name> [--port P] [--base B] [<ref>...]   ref = repo:branch | branch (none: all at <base>)
#   pr_session.sh up|down|status <name>
#   pr_session.sh refresh <name>   rebuild + reboot only if an origin head moved
#   pr_session.sh quit <name>      stop it, remove its worktrees, overlay and logs
#   pr_session.sh check <name>     report what moved on origin, change nothing
#   pr_session.sh list
# Synonyms: start->up, stop->down, info->status, update|upgrade|reboot|sync->refresh,
#   remove|rm|delete|kill|end|teardown->quit, ls|sessions->list, new|create|launch->setup.
# repo = te|common|msgs|debugger (or the full unloading_robot_* name). A bare branch applies to
# every repo that has it on origin (HW_* env vars override the E2/D5 hardware revs). Repos without a ref sit at origin/<base> (default: develop;
# a repo that lacks <base> falls back to develop). Master port = 11400 + (P - 8000).
set -euo pipefail
# Paths: PR_SESSION_WS (catkin workspace with the repos in src/), PR_SESSION_OVERLAYS (overlays, logs).
WS=${PR_SESSION_WS:-$HOME/ros_ws}; SRC=$WS/src; OV=${PR_SESSION_OVERLAYS:-$HOME/ros_overlays}; LOGS=$OV/logs
REPOS=(unloading_robot_msgs unloading_robot_common unloading_robot_task_executor unloading_robot_debugger)
# Own worktree per session too (at <base>): the robot model. Only its description packages are
# built, so rospack resolves them from the session and not from the main checkout.
EXTRA=(kuka_experimental)
KUKA_BUILD=(kr_70_r2100 kr_70_r2100_moveit_config)
HW="mobile_base_major_rev:=${HW_BASE_MAJOR:-E} mobile_base_minor_rev:=${HW_BASE_MINOR:-2} gripper_major_rev:=${HW_GRIPPER_MAJOR:-E} gripper_minor_rev:=${HW_GRIPPER_MINOR:-2} camera_mount_major_rev:=${HW_CAMERA_MAJOR:-E} camera_mount_minor_rev:=${HW_CAMERA_MINOR:-2} conveyor_major_rev:=${HW_CONVEYOR_MAJOR:-D} conveyor_minor_rev:=${HW_CONVEYOR_MINOR:-5}"
KUKA_BLACKLIST="kuka_eki_hw_interface kuka_experimental kuka_kr10_support kuka_kr120_support kuka_kr150_support kuka_kr16_support kuka_kr210_support kuka_kr3_support kuka_kr5_support kuka_kr6_support kuka_lbr_iiwa_support kuka_msgs kuka_kss_hw_interface kuka_resources kuka_rsi_hw_interface kuka_rsi_simulator"

die() { echo "error: $*" >&2; exit 1; }
T0=$SECONDS; say() { printf '[%3ss] %s\n' $((SECONDS - T0)) "$*"; }  # progress, elapsed since start
full_repo() { case $1 in te|task_executor) echo unloading_robot_task_executor;; common) echo unloading_robot_common;;
  msgs) echo unloading_robot_msgs;; debugger|dbg) echo unloading_robot_debugger;; unloading_robot_*) echo "$1";; *) die "unknown repo '$1'";; esac; }
listening() { ss -ltn | grep -qE ":$1 "; }
claimed() { grep -lqsx "$1=$2" $OV/*_ws/session.env 2>/dev/null; }  # port owned by another session's env
load() { E=$OV/$1_ws/session.env; [ -f "$E" ] || die "no session '$1' (run setup)"; source "$E"; }

# Own processes on this session's master. No grep -q: under pipefail its early exit SIGPIPEs tr.
mine() { local p; for p in $(pgrep -u "$(id -u)"); do [ "$p" = "$$" ] && continue
  if tr "\0" "\n" 2>/dev/null < /proc/$p/environ | grep -x "ROS_MASTER_URI=http://localhost:$MASTER" >/dev/null; then echo $p; fi
  done; return 0; }

setup() {
  local name=$1; shift; local port="" base=develop; local -a refs=()
  while [ $# -gt 0 ]; do case $1 in --port) port=$2; shift 2;; --base) base=$2; shift 2;; *) refs+=("$1"); shift;; esac; done
  local O=$OV/${name}_ws WT=$SRC/.worktrees/$name
  [ -z "$port" ] && [ -f $O/session.env ] && port=$(sed -n 's/^PORT=//p' $O/session.env)  # re-setup keeps its port
  if [ -z "$port" ]; then for p in $(seq 8020 8099); do listening $p || claimed PORT $p || { port=$p; break; }; done; fi
  local master=$((11400 + port - 8000))
  [ -f $O/session.env ] && grep -qx "PORT=$port" $O/session.env || { listening $port && die "port $port is in use"; claimed PORT $port && die "port $port belongs to another session"; }
  mkdir -p $WT $O/src $LOGS
  local resolved=""
  declare -A want=()
  for r in "${refs[@]}"; do
    if [[ $r == *:* ]]; then want[$(full_repo "${r%%:*}")]=${r#*:}
    else for repo in "${REPOS[@]}"; do git -C $SRC/$repo ls-remote --exit-code --heads origin "$r" >/dev/null 2>&1 && want[$repo]=$r; done; fi
  done
  [ ${#refs[@]} -eq 0 ] || [ ${#want[@]} -gt 0 ] || die "none of the refs exist on origin"
  say "fetching and checking out worktrees"
  for repo in "${REPOS[@]}" "${EXTRA[@]}"; do
    local ref=${want[$repo]:-$base}
    git -C $SRC/$repo fetch -q origin "$ref" 2>/dev/null || { [ -z "${want[$repo]:-}" ] || die "$repo: no origin/$ref"; echo "  WARNING: $repo has no origin/$ref, using develop" >&2; ref=develop; git -C $SRC/$repo fetch -q origin develop; }
    local sha; sha=$(git -C $SRC/$repo rev-parse FETCH_HEAD)
    if [ -d $WT/$repo ]; then
      [ -z "$(git -C $WT/$repo status --porcelain --untracked-files=no)" ] || die "$WT/$repo has local changes"
      git -C $WT/$repo checkout -q --detach $sha
    else git -C $SRC/$repo worktree add -q --detach $WT/$repo $sha; fi
    ln -sfn $WT/$repo $O/src/$repo
    resolved+="REF_$repo=$ref"$'\n'
    printf '  %-32s %-40s %s\n' $repo "${want[$repo]:+origin/}${want[$repo]:-origin/$ref (base)}" "${sha:0:8}"
  done
  ln -sfn $WS/log $O/log
  [ -d $O/.catkin_tools ] || (cd $O && catkin init >/dev/null && catkin config --extend $WS/devel >/dev/null)
  (cd $O && catkin config --blacklist $KUKA_BLACKLIST >/dev/null)  # older overlays skipped the description too
  say "building overlay $O (log: $LOGS/build_$name.log)"
  (cd $O && catkin build --no-status --summarize "${REPOS[@]}" "${KUKA_BUILD[@]}" > $LOGS/build_$name.log 2>&1) || die "build failed, see $LOGS/build_$name.log"
  say "build done"
  printf 'NAME=%s\nPORT=%s\nMASTER=%s\nBASE=%s\nREFS="%s"\n%s' "$name" "$port" "$master" "$base" "${refs[*]}" "$resolved" > $O/session.env
  say "session '$name' ready: master $master, debugger http://localhost:$port  (start: pr_session.sh up $name)"
}

up() {
  load "$1"; local O=$OV/${NAME}_ws
  [ -n "$(mine)" ] && { echo "already running (master $MASTER)"; return; }
  listening $MASTER && die "master port $MASTER is taken by another process"
  listening $PORT && die "debugger port $PORT is taken by another process"
  # setsid -f forks and returns at once; a backgrounded `cd && nohup ... &` list leaves a subshell
  # holding the caller's stdout until the stack exits, so the call never returned.
  say "starting ROS stack (log: $LOGS/stack_$MASTER.log)"
  # The stack reads hardware from contoro_config, not the *_rev args: give it a per-session copy.
  python3 - /var/lib/contoro/config/config.yaml $O/config.yaml "${HW_BASE_MAJOR:-E}${HW_BASE_MINOR:-2}" "${HW_CAMERA_MAJOR:-E}${HW_CAMERA_MINOR:-2}" "${HW_GRIPPER_MAJOR:-E}${HW_GRIPPER_MINOR:-2}" "${HW_CONVEYOR_MAJOR:-D}${HW_CONVEYOR_MINOR:-5}" "${HW_BOTTOM_LIDAR:-false}" <<'PY'
import sys, yaml
src, dst, base, cam, grip, conv, lidar = sys.argv[1:]
c = yaml.safe_load(open(src)); r = c["hardware"]["revision"]
for k, v in (("mobile_base", base), ("camera_mount", cam), ("gripper", grip), ("conveyor", conv)):
    r[k] = {"major": v[0], "minor": v[1:]}
r["has_bottom_lidar"] = lidar == "true"
yaml.safe_dump(c, open(dst, "w"), sort_keys=False)
PY
  setsid -f bash -c "cd $SRC; source $O/devel/setup.bash; export ROS_MASTER_URI=http://localhost:$MASTER PYTHONUNBUFFERED=1 ROS_WS=$O; exec roslaunch -p $MASTER unloading_robot_debugger debugger_backend.launch use_rviz:=false contoro_config:=$O/config.yaml $HW" > $LOGS/stack_$MASTER.log 2>&1 < /dev/null
  local ok=0
  # Probe in the overlay's env, not the caller's: an unsourced caller has no rosservice module.
  local err=$LOGS/probe_$MASTER.err
  for i in $(seq 1 180); do
    (set +u; source $O/devel/setup.bash; ROS_MASTER_URI=http://localhost:$MASTER timeout 3 rosservice list) 2>$err | grep -q get_swing_to_conveyor_plan_service && { ok=1; break; }
    grep -qE 'Traceback|command not found|No module' $err && { cat $err >&2; die "readiness probe itself fails (rosservice), not the stack"; }
    sleep 1; done
  [ $ok = 1 ] || { tail -20 $LOGS/stack_$MASTER.log >&2; tail -3 $err >&2; die "TE nodes not up after 3 min, see $LOGS/stack_$MASTER.log"; }
  rm -f $err
  say "nodes up (master $MASTER); starting debugger (log: $LOGS/debugger_$PORT.log)"
  setsid -f bash -c "cd $O/src/unloading_robot_debugger; source $O/devel/setup.bash; export ROS_MASTER_URI=http://localhost:$MASTER PYTHONUNBUFFERED=1 PORT=$PORT ROS_WS=$O DEBUGGER_STACK_LOG=$LOGS/stack_$MASTER.log; exec python3 app.py" > $LOGS/debugger_$PORT.log 2>&1 < /dev/null
  for i in $(seq 1 60); do curl -s -o /dev/null -w "%{http_code}" http://localhost:$PORT/ | grep -q 200 && { say "READY: debugger http://localhost:$PORT  (master $MASTER)"; return; }; sleep 1; done
  die "debugger did not answer on $PORT, see $LOGS/debugger_$PORT.log"
}

down() {
  load "$1"; local P; P=$(mine); [ -n "$P" ] && kill -TERM $P 2>/dev/null || true
  for i in $(seq 1 20); do [ -z "$(mine)" ] && break; sleep 1; done
  P=$(mine); [ -n "$P" ] && kill -KILL $P 2>/dev/null || true; sleep 1
  ss -ltn | grep -qE ":($MASTER|$PORT) " && echo "$NAME: still listening on $MASTER/$PORT" || echo "$NAME down"
}

refresh() {
  local dry=0; [ "$1" = --check ] && { dry=1; shift; }
  load "$1"; local stale=0 repo ref head have
  for repo in "${REPOS[@]}" "${EXTRA[@]}"; do
    ref=$(eval echo "\${REF_$repo:-}"); [ -n "$ref" ] || { stale=1; echo "  $repo: no recorded ref"; continue; }
    head=$(git -C $SRC/$repo ls-remote origin "refs/heads/$ref" | cut -c1-40)
    have=$(git -C $OV/${NAME}_ws/src/$repo rev-parse HEAD)
    [ -n "$head" ] || die "$repo: origin/$ref is gone"
    if [ "$head" != "$have" ]; then stale=1; echo "  $repo: ${have:0:8} -> ${head:0:8} (origin/$ref)"; fi
  done
  [ $stale = 1 ] || { echo "$NAME is up to date"; return; }
  [ $dry = 0 ] || { echo "$NAME is behind origin (refresh to rebuild and reboot)"; return; }
  local running=0; [ -n "$(mine)" ] && running=1
  setup "$NAME" --port "$PORT" --base "${BASE:-develop}" $REFS
  load "$NAME"
  if [ $running = 1 ]; then down "$NAME"; up "$NAME"; else echo "$NAME was not running; start with: pr_session.sh up $NAME"; fi
}

quit() {
  load "$1"; [[ $NAME =~ ^[a-z0-9-]+$ ]] || die "unsafe session name '$NAME'"
  local O=$OV/${NAME}_ws WT=$SRC/.worktrees/$NAME repo
  for repo in "${REPOS[@]}" "${EXTRA[@]}"; do
    [ -d $WT/$repo ] || continue
    [ -z "$(git -C $WT/$repo status --porcelain)" ] || die "$WT/$repo has changes or untracked files; nothing removed"
  done
  down "$NAME"
  [ -z "$(mine)" ] || die "processes on master $MASTER survived; nothing removed"
  for repo in "${REPOS[@]}" "${EXTRA[@]}"; do [ -d $WT/$repo ] && git -C $SRC/$repo worktree remove $WT/$repo; done
  rmdir $WT 2>/dev/null || true
  rm -rf -- "$O"
  rm -f -- $LOGS/stack_$MASTER.log $LOGS/stack_$MASTER.restarts.log $LOGS/debugger_$PORT.log $LOGS/build_$NAME.log
  echo "$NAME removed (worktrees, overlay, logs)"
}

status() {
  load "$1"; local s=down; [ -n "$(mine)" ] && s=up
  echo "$NAME: $s  master $MASTER  debugger http://localhost:$PORT  refs: $REFS"
  for repo in "${REPOS[@]}" "${EXTRA[@]}"; do printf '  %-32s %s\n' $repo "$(git -C $OV/${NAME}_ws/src/$repo log --oneline -1 2>/dev/null)"; done
}

cmd=${1:-}
case $cmd in
  start) cmd=up;; stop) cmd=down;; info|show) cmd=status;; update|upgrade|reboot|sync) cmd=refresh;;
  remove|rm|delete|kill|end|teardown) cmd=quit;; ls|sessions) cmd=list;; new|create|launch) cmd=setup;;
esac
[ $# -gt 0 ] && set -- "$cmd" "${@:2}"
case ${1:-} in
  setup) shift; [ $# -ge 1 ] || die "usage: setup <name> [--port P] [--base B] [<ref>...]"; setup "$@";;
  check) [ $# -eq 2 ] || die "usage: check <name>"; refresh --check "$2";;
  up|down|status|refresh|quit) [ $# -eq 2 ] || die "usage: $1 <name>"; $1 "$2";;
  list) for e in $OV/*_ws/session.env; do [ -f "$e" ] && (source "$e"; status "$NAME" | sed -n 1p); done;;
  *) sed -n '2,/^set -euo/p' "$0" | sed '$d'; exit 1;;
esac
