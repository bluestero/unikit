# Plumbing shared by install.sh and uninstall.sh. Sourced, not executed.
#
# Expects: repo, mode (ask|yes|dry), details (0|1)
# Every helper checks the current state first and does nothing when it's
# already right, so running install/uninstall twice gives the same result.

ts=$(date +%Y%m%d-%H%M%S)
# shellcheck source=migrate.sh
. "$repo/lib/migrate.sh"; unikit_migrate   # the work-toolkit folders, once
log_dir="$HOME/.local/state/unikit"
log_file="$log_dir/setup.log"
mkdir -p "$log_dir"

# Colours and boxes come from lib/ui.sh, the same look as every toolkit command.
# The installer writes to stdout, so colour follows stdout (not stderr like the tools).
# shellcheck source=ui.sh
. "$repo/lib/ui.sh"
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then ui_color; else ui_no_color; fi
B=$C_BOLD D=$C_DIM G=$C_GREEN Y=$C_YELLOW Rd=$C_RED C=$C_CYAN R=$C_RESET
# (ok / warn below replace lib/ui.sh's: installer lines are indented and logged)

logf() { printf '%s\n' "$*" >>"$log_file"; }
say()  { printf '%s\n' "$*"; printf '%s\n' "$*" | sed 's/\x1b\[[0-9;]*m//g' >>"$log_file"; }
ok()   { say "${ok_pad-      }${G}✓${R} $*"; relogin_check "$*"; }
# kept <why> [line]: an uninstall leaving something on purpose; uninstall's summary shows "kept · <why>"
kept() { KEPT=$1; ok "${2:-$1}"; }
skip() { say "${ok_pad-      }${D}– skipped${R}${1:+ ($1)}"; }
warn() { say "      ${Y}!${R} $*"; relogin_check "$*"; }
# A part that says to log out (a GNOME extension, a new group, the login shell): install.sh's
# last box says it again, where it can't be missed.
relogin_check() { [[ $1 == *"log out"* ]] && ! dry && RELOGIN=1; return 0; }
fail() { say "      ${Rd}✗${R} $*"; }
dry()  { [[ "$mode" == dry ]]; }
yes_by() { if [[ ${express:-0} == 1 ]]; then echo express; else echo --yes; fi; }   # what answered for you

# cached <file> <command...>: the command's first line of output, kept until <file> changes
# (its size or time): a program's --version runs once, not on every tk install / doctor.
cached() {
  local f k hit out c="${XDG_CACHE_HOME:-$HOME/.cache}/unikit/cached"
  f=$(readlink -f "$1") && k=$(stat -c '%s %Y' "$f" 2>/dev/null || stat -f '%z %m' "$f" 2>/dev/null) ||
    { "${@:2}" | head -1; return; }
  k="$f $k ${*:2}"
  if hit=$(grep -m1 -F "$k"$'\t' "$c" 2>/dev/null); then printf '%s\n' "${hit#*$'\t'}"; return; fi
  out=$("${@:2}" | head -1)
  mkdir -p "${c%/*}"
  { awk -v f="$f " 'index($0, f) != 1' "$c" 2>/dev/null; printf '%s\t%s\n' "$k" "$out"; } >"$c.$$" && mv "$c.$$" "$c"
  printf '%s\n' "$out"
}

# run_lock "<what this run is>": one install / uninstall at a time (two terminals, several
# sessions). A second run waits for the first and says which it is. The lock is a file naming
# the run's pid, not an open file: what a part starts in the background never holds it.
run_lock() {
  run_lock_file="$log_dir/run.lock"
  local pid what said=0
  until ( set -o noclobber; printf '%s\t%s\n' "$$" "$1" >"$run_lock_file" ) 2>/dev/null; do
    IFS=$'\t' read -r pid what <"$run_lock_file" 2>/dev/null
    if [[ -n $pid ]] && ps -o args= -p "$pid" 2>/dev/null | grep -q 'install\.sh'; then
      (( said++ )) || say "${D}Waiting for the other unikit run to finish: $what (pid $pid) · ctrl-c stops this one${R}"
      sleep 1
    else rm -f "$run_lock_file"; fi   # left by a run that's gone
  done
  trap run_end EXIT
}

# A run cut short (ctrl-c, a part that exits, the terminal closed) says what it did and what it
# didn't, on screen and in the log, so the next run picks up from there: every part checks
# its state first, so running it again finishes what was half done. No file is left half
# written (put_out below; its temp file goes too). install.sh and uninstall.sh:
#   run_start "<how to run a part again>" <parts...>   once the lock is held
#   run_part <id>                                       before each part
#   run_finished                                        after the last; nothing more is said
RUN_TODO=() RUN_DONE=() RUN_AT="" RUN_AGAIN="" PUT_TMP=""
run_start() {
  RUN_AGAIN=$1; shift; RUN_TODO=("$@") RUN_DONE=() RUN_AT=""
  trap run_end EXIT; trap 'exit 130' INT; trap 'exit 143' TERM; trap 'exit 129' HUP
}
run_part() { [[ -n $RUN_AT ]] && RUN_DONE+=("$RUN_AT"); RUN_AT=$1; }
run_finished() { RUN_TODO=() RUN_AT=""; }
run_end() {
  local rc=$? id left=() pad="      "
  [[ -n $PUT_TMP ]] && rm -f "$PUT_TMP"
  [[ -n ${run_lock_file:-} ]] && rm -f "$run_lock_file"
  (( ${#RUN_TODO[@]} )) || return "$rc"
  for id in "${RUN_TODO[@]}"; do [[ " ${RUN_DONE[*]} " == *" $id "* ]] || left+=("$id"); done
  trap - INT TERM HUP
  say ""
  say "${Y}!${R} ${B}Stopped${R} $( ((rc == 130)) && echo "(ctrl-c)" || echo "(exit $rc)")${RUN_AT:+ in the middle of ${B}$RUN_AT${R}}."
  say "${pad}${D}done:${R}     ${RUN_DONE[*]:-nothing}"
  say "${pad}${D}not done:${R} ${left[*]}${RUN_AT:+ ${D}($RUN_AT may be half done: what it finished stays)${R}}"
  say "${pad}${D}carry on:${R} $RUN_AGAIN ${left[*]}"
  return "$rc"
}

# ask "<question>" [default y|n] → 0 = go ahead. Express (alt-enter in the tabs) takes the
# default; --yes says yes to all.
ask() {
  local q="$1" def="${2:-y}" reply hint rc
  case "$mode" in
    dry) say "  ${C}?${R} $q ${D}(dry run: not asked)${R}"; return 1 ;;
    yes)
      if [[ ${express:-0} == 1 ]]; then
        say "  ${C}?${R} $q ${D}$([[ $def == y ]] && echo yes || echo no) (express)${R}"; [[ $def == y ]]; return
      fi
      say "  ${C}?${R} $q ${D}yes (--yes)${R}"; return 0 ;;
  esac
  if [[ -n "${GUM:-}" ]]; then
    "$GUM" confirm "$(printf '%s' "$q" | sed 's/\x1b\[[0-9;]*m//g')" \
      --default="$([[ "$def" == y ]] && echo true || echo false)" --no-show-help </dev/tty >/dev/tty
    rc=$?
    (( rc == 130 )) && { (( ${#RUN_TODO[@]} )) || { say ""; say "Stopped. What's done so far stays; run it again to carry on."; }; exit 130; }   # in a run: run_end says more
    say "  ${C}?${R} $q ${D}$( (( rc )) && echo no || echo yes)${R}"
    return "$rc"
  fi
  if [[ "$def" == y ]]; then hint="[Y/n, default: yes]"; else hint="[y/N, default: no]"; fi
  read -r -p "  ${C}?${R} $q ${D}$hint${R} " reply </dev/tty
  logf "  ? $q -> ${reply:-default ($def)}"
  reply="${reply:-$def}"
  [[ "$reply" =~ ^[Yy] ]]
}

# choose "<question>" <option>... → prints the one picked. The first is the default (also on
# esc); a dry run and --yes take it without asking. A small picker, like ask's.
choose() {
  local q="$1" r i; shift
  case "$mode" in
    dry) say "  ${C}?${R} $q ${D}$1 (dry run: not asked)${R}" >&2; printf '%s' "$1"; return ;;
    yes) say "  ${C}?${R} $q ${D}$1 ($(yes_by))${R}" >&2; printf '%s' "$1"; return ;;
  esac
  if [[ -n "${GUM:-}" ]]; then
    r=$("$GUM" choose --header="$(printf '%s' "$q" | sed 's/\x1b\[[0-9;]*m//g')" "$@" </dev/tty 2>/dev/tty)
  elif command -v fzf >/dev/null && [[ -e /dev/tty ]]; then
    r=$(printf '%s\n' "$@" | ui_fzf "${UI_CONFIRM_LABEL:-choose}" --height=~60% --info=hidden --no-separator --no-input \
      --color="$UI_ASK_COLORS" --header="$(fold -s -w $(( $(ui_cols) - 10 )) <<<"$q" | sed "s/^/${B}/; s/\$/${R}/")")
  else
    i=1; for r in "$@"; do say "    $i) $r" >&2; i=$((i + 1)); done
    read -r -p "  ${C}?${R} $q [1-$#, default: 1] " r </dev/tty
    [[ $r =~ ^[0-9]+$ ]] && (( r >= 1 && r <= $# )) && r=${!r} || r=$1
  fi
  r=${r:-$1}
  say "  ${C}?${R} $q ${D}$r${R}" >&2
  printf '%s' "$r"
}

# ask_text "<question>" "<prefill>" → ANSWER (1 = cancelled). --yes and dry runs
# take the prefill without asking.
ask_text() {
  local q="$1" def="$2"
  ANSWER=$def
  case "$mode" in
    dry) say "  ${C}?${R} $q ${D}$def (dry run: not asked)${R}"; return 0 ;;
    yes) say "  ${C}?${R} $q ${D}$def ($(yes_by))${R}"; return 0 ;;
  esac
  ANSWER=$(ui_ask "$q" "$def") || return 1
  say "  ${C}?${R} $q ${D}${ANSWER}${R}"
}

# ---------------------------------------------------------------- gum ---
# gum (github.com/charmbracelet/gum) gives the checklist and the questions a
# nicer look. It's optional: without it the built-in plain versions are used.
# --plain (or UNIKIT_PLAIN=1) never uses it.

GUM_VERSION=2.0.2
GUM=""

# use_gum: sets GUM to a gum that's new enough (has --label-delimiter). 0 = found.
use_gum() {
  local g
  GUM=""
  [[ "${UNIKIT_PLAIN:-0}" == 1 || ! -t 0 || ! -t 1 ]] && return 1
  for g in "$(type -P gum 2>/dev/null)" "$HOME/.local/bin/gum"; do
    [[ -n "$g" && -x "$g" ]] || continue
    "$g" choose --help 2>&1 | grep -q -- '--label-delimiter' && { GUM=$g; return 0; }
  done
  return 1
}

# install_gum: download the gum release for this machine into ~/.local/bin
# (no sudo), after checking it against the release's checksums.txt.
install_gum() {
  local arch f url tmp sum bin
  case "$(uname -m)" in
    x86_64|amd64)  arch=x86_64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) warn "no gum download for $(uname -m)"; return 1 ;;
  esac
  type -P curl >/dev/null || { warn "curl is needed to download gum"; return 1; }
  f="gum_${GUM_VERSION}_Linux_${arch}.tar.gz"
  url="https://github.com/charmbracelet/gum/releases/download/v$GUM_VERSION"
  tmp=$(mktemp -d)
  if ! curl -fsSL --retry 2 -o "$tmp/$f" "$url/$f" 2>>"$log_file" ||
     ! curl -fsSL --retry 2 -o "$tmp/checksums.txt" "$url/checksums.txt" 2>>"$log_file"; then
    warn "couldn't download gum (offline?)"; rm -rf "$tmp"; return 1
  fi
  sum=$(awk -v f="$f" '$2 == f { print $1 }' "$tmp/checksums.txt")
  if [[ -z "$sum" || "$(sha256sum "$tmp/$f" | cut -d' ' -f1)" != "$sum" ]]; then
    warn "gum download didn't match its checksum, so it wasn't installed"; rm -rf "$tmp"; return 1
  fi
  tar xzf "$tmp/$f" -C "$tmp" 2>>"$log_file"
  bin=$(find "$tmp" -type f -name gum | head -1)
  [[ -n "$bin" ]] || { warn "no gum binary in the download"; rm -rf "$tmp"; return 1; }
  mkdir -p "$HOME/.local/bin"
  put_copy -m 755 "$bin" "$HOME/.local/bin/gum"
  rm -rf "$tmp"
  logf "gum $GUM_VERSION installed to ~/.local/bin/gum"
}

# ---------------------------------------------------------------- fzf ---
# Every picker uses fzf. Ubuntu's is old (0.44): no position counter, no
# Mine / All tabs in k-theme. fetch_fzf puts the release below in ~/.local/bin (no
# sudo, checked against its checksums file), ahead of apt's on PATH.
FZF_VERSION=0.74.5
FZF_MIN=0.60   # the position counter and k-theme's tabs need
fetch_fzf() {
  local arch f url tmp sum
  case "$(uname -m)" in
    x86_64|amd64)  arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) warn "no fzf download for $(uname -m)"; return 1 ;;
  esac
  f="fzf-${FZF_VERSION}-linux_${arch}.tar.gz"
  url="https://github.com/junegunn/fzf/releases/download/v$FZF_VERSION"
  tmp=$(mktemp -d)
  if ! curl -fsSL --retry 2 -o "$tmp/$f" "$url/$f" 2>>"$log_file" ||
     ! curl -fsSL --retry 2 -o "$tmp/sums" "$url/fzf_${FZF_VERSION}_checksums.txt" 2>>"$log_file"; then
    warn "couldn't download fzf (offline?)"; rm -rf "$tmp"; return 1
  fi
  sum=$(awk -v f="$f" '$2 == f { print $1 }' "$tmp/sums")
  if [[ -z "$sum" || "$(sha256sum "$tmp/$f" | cut -d' ' -f1)" != "$sum" ]]; then
    warn "fzf download didn't match its checksum, so it wasn't installed"; rm -rf "$tmp"; return 1
  fi
  tar xzf "$tmp/$f" -C "$tmp" fzf 2>>"$log_file" || { warn "no fzf in the download"; rm -rf "$tmp"; return 1; }
  mkdir -p "$HOME/.local/bin"
  put_copy -m 755 "$tmp/fzf" "$HOME/.local/bin/fzf"
  rm -rf "$tmp"
  logf "fzf $FZF_VERSION installed to ~/.local/bin/fzf"
  unset _UI_FZF_VER
}

# ------------------------------------------------- latest downloads ---
# The programs layers' tools run on (okta-aws-cli, kubectl, direnv, starship, ...) come as
# the newest release for this CPU, into ~/.local/bin (no sudo).
# dl_arch: amd64 | arm64 (nothing on other CPUs)
dl_arch() { case "$(uname -m)" in x86_64|amd64) echo amd64 ;; aarch64|arm64) echo arm64 ;; esac; }
# gh_latest <owner/repo> <asset name, {v} = version>: sets GH_VER GH_URL GH_SHA
# from the newest GitHub release (GH_SHA = GitHub's sha256 of the asset). 1 = offline / no such asset.
gh_latest() {
  local out
  GH_VER="" GH_URL="" GH_SHA=""
  out=$(curl -fsS -m 10 "https://api.github.com/repos/$1/releases/latest" 2>>"$log_file" |
    python3 -Ic '
import json, sys
r = json.load(sys.stdin); v = r["tag_name"].lstrip("v"); want = sys.argv[1].replace("{v}", v)
for a in r["assets"]:
    if a["name"] == want and a.get("digest", "").startswith("sha256:"):
        print(v, a["browser_download_url"], a["digest"][7:])
' "$2" 2>>"$log_file") || return 1
  read -r GH_VER GH_URL GH_SHA <<<"$out"
  [[ -n $GH_URL ]]
}
# fetch_checked <url> <sha256> <file>: downloads it, keeps it only when the sha256 matches
fetch_checked() {
  curl -fsSL --retry 2 -o "$3" "$1" 2>>"$log_file" || { warn "couldn't download ${1##*/} (offline?)"; return 1; }
  [[ "$(sha256sum "$3" | cut -d' ' -f1)" == "$2" ]] && return 0
  warn "${1##*/} didn't match its checksum, so it wasn't installed"; rm -f "$3"; return 1
}

# --------------------------------------------------------------- files ---
# put_out <file> <command...>: the command's output becomes <file> all at once, and only when
# the command succeeds: written beside it under a temp name, then renamed over it (a rename in
# one folder can't be cut in half; a cut-short run leaves the old file or the new one). A link
# (a dotfiles repo's ~/.bashrc) stays a link: the file it points at is replaced. Mode kept.
put_out() {
  local f=$1; shift
  [[ -L $f ]] && f=$(readlink -f -- "$f")
  PUT_TMP="$f.unikit-$$"
  if "$@" >"$PUT_TMP" && { [[ ! -e $f ]] || chmod --reference="$f" -- "$PUT_TMP"; } &&
     mv -f -- "$PUT_TMP" "$f"; then PUT_TMP=""; return 0; fi
  rm -f -- "$PUT_TMP"; PUT_TMP=""; return 1
}
# put_copy [-m <mode>] <from> <to>: cp -p (or install -m <mode>), all at once like put_out
put_copy() {
  local m="" f; [[ $1 == -m ]] && { m=$2; shift 2; }
  f=$2; [[ -L $f ]] && f=$(readlink -f -- "$f")
  PUT_TMP="$f.unikit-$$"
  if { if [[ -n $m ]]; then install -m "$m" -- "$1" "$PUT_TMP"; else cp -p -- "$1" "$PUT_TMP"; fi; } &&
     mv -f -- "$PUT_TMP" "$f"; then PUT_TMP=""; return 0; fi
  rm -f -- "$PUT_TMP"; PUT_TMP=""; return 1
}

# ------------------------------------------------------------ originals ---
# What you had before the toolkit, kept once and never overwritten, so uninstall
# can put your own setup back (not kitty's or Ubuntu's defaults):
#   originals/files/<path>   a file the first time install.sh changed it
#   originals/settings       key=value: a setting before install.sh first changed it
# Only install.sh adds to it (setup_phase=install); uninstall.sh only reads it.
orig_dir="$log_dir/originals"
orig_path() { local p=${1/#$HOME\//}; printf '%s/files/%s' "$orig_dir" "${p//\//%}"; }
keep_original() {
  [[ "${setup_phase:-}" == install && -f "$1" && ! -L "$1" ]] || return 0
  local o; o=$(orig_path "$1")
  [[ -e "$o" ]] && return 0
  mkdir -p "${o%/*}" && put_copy "$1" "$o" && logf "original kept: $1 -> $o"
}
# original_of <file>: your copy from before the toolkit; else the oldest backup (older installs)
original_of() {
  local o; o=$(orig_path "$1")
  if [[ -f "$o" ]]; then printf '%s' "$o"; else ls -1tr "$1".bak-* 2>/dev/null | head -1; fi
}
remember_setting() {   # remember_setting <key> <value>: only the first time
  [[ "${setup_phase:-}" == install ]] || return 0
  mkdir -p "$orig_dir"
  grep -q "^$1=" "$orig_dir/settings" 2>/dev/null || printf '%s=%s\n' "$1" "$2" >>"$orig_dir/settings"
}
recall_setting() { sed -n "s/^$1=//p" "$orig_dir/settings" 2>/dev/null | head -1; }
forget_setting() { [[ -f "$orig_dir/settings" ]] && sed -i "/^$1=/d" "$orig_dir/settings"; return 0; }

# backup <file>: copy a real file (not a link) to <file>.bak-<time>. Prints the name.
backup() {
  [[ -f "$1" && ! -L "$1" ]] || return 0
  keep_original "$1"
  put_copy "$1" "$1.bak-$ts" && printf '%s' "$1.bak-$ts"
}

# latest_backup <file>: newest <file>.bak-* (empty if none)
latest_backup() {
  local f newest=""
  for f in "$1".bak-*; do
    [[ -f "$f" ]] || continue
    [[ -z "$newest" || "$f" -nt "$newest" ]] && newest=$f
  done
  printf '%s' "$newest"
}

# points_at <link> <target>: is <link> a symlink to <target> (there or not)?
points_at() { [[ -L "$1" && "$(readlink -m "$1")" == "$(readlink -m "$2")" ]]; }
# linked <link> <target>: is <link> a symlink to <target>, and is <target> there?
linked() { points_at "$1" "$2" && [[ -e "$1" ]]; }

# Every link the installer makes is recorded with the part that made it ("part TAB link TAB
# target" per line), so uk update can tell when one is left pointing nowhere.
links_file="$log_dir/links"
_link_note() { grep -vF $'\t'"$1"$'\t' "$links_file" 2>/dev/null; printf '%s\t%s\t%s\n' "${TK_PART:-}" "$1" "$2"; }
link_note() {
  put_out "$links_file" _link_note "$@"
}
# link_records: that record, plus the "link" lines of setup.log (installs from before the
# record; the part is the one whose heading came last)
link_records() {
  awk '/^=== / { p = "" }
    /^link .* -> / { print p "\t" $2 "\t" $4; next }
    /^[^ ].*  [a-z0-9-]+ · / { s = $0; sub(/ · .*/, "", s); n = split(s, a, " "); p = a[n] }' "$log_file" 2>/dev/null
  cat "$links_file" 2>/dev/null
  return 0
}
# leftover_links: "part TAB link TAB target" for each link the installer made that still points
# where it did, at something that is gone (renamed, moved or removed since)
leftover_links() {
  local p l t
  link_records | while IFS=$'\t' read -r p l t; do
    [[ -L $l && ! -e $l && "$(readlink "$l")" == "$t" ]] && printf '%s\t%s\t%s\n' "$p" "$l" "$t"
  done | awk -F '\t' '!seen[$2]++'
}

# link_file <link> <target>: point <link> at <target>, backing up a real file first.
link_file() {
  local link="$1" target="$2" b=""
  linked "$link" "$target" && return 0
  mkdir -p "$(dirname "$link")"
  [[ -f "$link" && ! -L "$link" ]] && b=$(backup "$link")
  ln -sfn "$target" "$link" || return 1
  logf "link $link -> $target${b:+ (backup: $b)}"
  link_note "$link" "$target"
  ok "linked${b:+ (old file kept as ${b/#$HOME/\~})}"
}

# unlink_file <link> <target>: remove <link> if it points at <target>, and put
# back the newest backup if there is one.
unlink_file() {
  local link="$1" target="$2" b
  points_at "$link" "$target" || return 0
  rm -f "$link"
  b=$(latest_backup "$link")
  if [[ -n "$b" ]]; then mv "$b" "$link"; ok "removed, put back ${b/#$HOME/\~}"
  elif b=$(orig_path "$link") && [[ -f "$b" ]]; then put_copy "$b" "$link"; ok "removed, put back your original"
  else ok "removed"; fi
}

# ------------------------------------------------- managed rc blocks ---
# A block looks like:
#   # >>> work toolkit >>>
#   ...
#   # <<< work toolkit <<<

BLOCK_START="# >>> work toolkit >>>"
BLOCK_END="# <<< work toolkit <<<"

# has_block <file> <body>: the block exists with exactly this body
has_block() {
  [[ -f "$1" ]] || return 1
  [[ "$(awk -v s="$BLOCK_START" -v e="$BLOCK_END" '$0==s{f=1;next} $0==e{f=0} f' "$1")" == "$2" ]]
}

# set_block <file> <body>: add the block, or replace its body. Keeps the rest.
set_block() {
  local file="$1" body="$2" tmp b=""
  has_block "$file" "$body" && return 0
  tmp=$(mktemp)
  if [[ -f "$file" ]] && grep -qxF "$BLOCK_START" "$file"; then
    body="$body" awk -v s="$BLOCK_START" -v e="$BLOCK_END" '
      $0==s { print; print ENVIRON["body"]; skip=1; next }
      $0==e { skip=0 }
      !skip' "$file" >"$tmp"
  else
    { [[ -s "$file" ]] && { cat "$file"; echo; }
      printf '%s\n%s\n%s\n' "$BLOCK_START" "$body" "$BLOCK_END"; } >"$tmp"
  fi
  [[ -f "$file" ]] && b=$(backup "$file")
  put_out "$file" cat "$tmp"; rm -f "$tmp"
  logf "block set in $file${b:+ (backup: $b)}"
}

# drop_block <file>: remove the block. Deletes the file if nothing else is left.
drop_block() {
  local file="$1" tmp
  [[ -f "$file" ]] && grep -qxF "$BLOCK_START" "$file" || return 0
  backup "$file" >/dev/null
  tmp=$(mktemp)
  awk -v s="$BLOCK_START" -v e="$BLOCK_END" '$0==s{skip=1;next} $0==e{skip=0;next} !skip' "$file" |
    cat -s >"$tmp"
  if grep -qvE '^[[:space:]]*(#.*)?$' "$tmp"; then put_out "$file" cat "$tmp"
  else rm -f "$file"; fi
  rm -f "$tmp"
  logf "block removed from $file"
}

# ---------------------------------------------------------------- apt ---

pkg_installed() { [[ "$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null)" == "install ok installed" ]]; }

# missing_pkgs <pkg...>: prints the ones not installed
missing_pkgs() { local p; for p in "$@"; do pkg_installed "$p" || printf '%s ' "$p"; done; }

as_root() { if [[ $EUID -eq 0 ]]; then "$@"; else sudo "$@"; fi; }

# apt_install <pkg...>: installs only what's missing
apt_install() {
  local missing; missing=$(missing_pkgs "$@")
  [[ -z "$missing" ]] && return 0
  say "      installing: $missing${D}(sudo may ask for your password)${R}"
  # shellcheck disable=SC2086
  as_root apt-get install -y $missing >>"$log_file" 2>&1 || {
    as_root apt-get update >>"$log_file" 2>&1
    as_root apt-get install -y $missing >>"$log_file" 2>&1
  }
}

# ---------------------------------------------------------- checklist ---
# checklist "<title>" "<label>"... → sets CHECKLIST (array of chosen indexes).
# Labels are "name<TAB>description"; a label "## Group" is a heading (not
# selectable). ↑/↓ or j/k move, tab toggles, a toggles all, enter confirms,
# q cancels. CHECKLIST_ON="0 2" pre-ticks those indexes. Uses gum when GUM is set.

checklist() {
  local title="$1"; shift
  local -a items=("$@") on=()
  local n=${#items[@]} cur=-1 i key rest all
  CHECKLIST=()
  (( n )) || return 1
  for (( i = 0; i < n; i++ )); do on[i]=0; done
  for i in ${CHECKLIST_ON:-}; do on[i]=1; done

  if [[ -n "${GUM:-}" ]]; then
    _cl_gum "$title" && return 0
    return 1
  fi

  _cl_head() { [[ "${items[$1]}" == "## "* ]]; }
  for (( i = 0; i < n; i++ )); do _cl_head "$i" || { cur=$i; break; }; done
  (( cur >= 0 )) || return 1
  # move <step>: to the next selectable row in that direction
  _cl_move() { local j=$cur; while :; do (( j = (j + $1 + n) % n )); _cl_head "$j" || break; done; cur=$j; }

  # Each row is cut to the terminal width: a wrapped line would throw off the redraw.
  _cl_draw() {
    local i mark ptr name desc room cols
    cols=$(tput cols 2>/dev/null || echo 80)
    for (( i = 0; i < n; i++ )); do
      if _cl_head "$i"; then printf '\r\e[K  %s\n' "$B${items[i]#\#\# }$R"; continue; fi
      if (( on[i] )); then mark="${G}[✓]${R}"; else mark="[ ]"; fi
      if (( i == cur )); then ptr="${C}▶${R}"; else ptr=" "; fi
      name=${items[i]%%$'\t'*}; desc=""
      [[ "${items[i]}" == *$'\t'* ]] && desc=${items[i]#*$'\t'}
      room=$(( cols - 24 ))
      (( room < 0 )) && room=0
      (( ${#desc} > room )) && desc="${desc:0:$(( room > 1 ? room - 1 : 0 ))}…"
      printf '\r\e[K  %s %s %-15s %s\n' "$ptr" "$mark" "${name:0:15}" "$D$desc$R"
    done
    local hint="↑ ↓  move    tab  select    a  all    enter  confirm    q  cancel"
    (( ${#hint} > cols - 3 )) && hint="↑↓ move · tab select · a all · enter ok · q cancel"
    printf '\r\e[K  %s%s%s' "$D" "${hint:0:$(( cols > 3 ? cols - 3 : 0 ))}" "$R"
  }

  printf '%s\n' "$title" >/dev/tty
  printf '\e[?25l' >/dev/tty
  trap 'printf "\e[?25h" >/dev/tty' RETURN
  _cl_draw >/dev/tty
  while true; do
    IFS= read -rsn1 key </dev/tty
    if [[ "$key" == $'\e' ]]; then IFS= read -rsn2 -t 0.05 rest </dev/tty; key+="$rest"; fi
    case "$key" in
      $'\e[A'|k) _cl_move -1 ;;
      $'\e[B'|j) _cl_move 1 ;;
      $'\t') (( on[cur] = !on[cur] )) ;;
      a) all=1; for (( i = 0; i < n; i++ )); do _cl_head "$i" || (( on[i] )) || all=0; done
         for (( i = 0; i < n; i++ )); do _cl_head "$i" || on[i]=$(( !all )); done ;;
      '') break ;;
      q|$'\e') printf '\n' >/dev/tty; return 1 ;;
    esac
    printf '\r\e[%dA' "$n" >/dev/tty
    _cl_draw >/dev/tty
  done
  printf '\n' >/dev/tty
  for (( i = 0; i < n; i++ )); do _cl_head "$i" || (( ! on[i] )) || CHECKLIST+=("$i"); done
  return 0
}

# _cl_gum: the same list in `gum choose`. Uses checklist's items/on/n.
# 0 = picked, 1 = cancelled. Pre-ticked rows are passed by their label (gum splits
# --selected on commas, so a comma in a label is shown as ‚).
# Rows under the first heading get a ★ (gum has no headings).
_cl_gum() {
  local title="$1" i name desc star="" first="" label out
  local -a opts=() sel=()
  for (( i = 0; i < n; i++ )); do
    if [[ "${items[i]}" == "## "* ]]; then
      if [[ -z "$first" ]]; then first=${items[i]#\#\# }; star="★"; else star=" "; fi
      continue
    fi
    name=${items[i]%%$'\t'*}; desc=""
    [[ "${items[i]}" == *$'\t'* ]] && desc=${items[i]#*$'\t'}
    label=$(printf '%s%-15s %s' "${star:+$star }" "$name" "$desc"); label=${label//,/‚}
    opts+=("$label"$'\x1f'"$i")
    (( on[i] )) && sel+=("$label")
  done
  local selarg=()
  (( ${#sel[@]} )) && selarg=(--selected="$(IFS=,; printf '%s' "${sel[*]}")")
  [[ -n "$first" ]] && title+="    ${D}★ = $first${R}"
  # gum's own key hints are too dim to read on some backgrounds and can't be
  # restyled, so they're off and the header carries them, styled like the pickers' (ui_keys).
  title="$B$title$R"$'\n'"$(ui_keys 'x: select · ↑↓: move · ctrl+a: all · enter: confirm · esc: cancel')"
  # gum's --height counts item rows only; the header lines come on top. Never taller than
  # the window (header + list + a spare line), or the header scrolls off the top.
  local h=$(( ${#opts[@]} + 3 )) term_rows head_lines room
  term_rows=$(stty size </dev/tty 2>/dev/null | cut -d' ' -f1)
  head_lines=$(( $(grep -c '' <<<"$title") ))
  if [[ $term_rows =~ ^[0-9]+$ ]]; then
    room=$(( term_rows - head_lines - 2 ))
    (( room < 3 )) && room=3
    (( h > room )) && h=$room
  fi
  out=$(printf '%s\n' "${opts[@]}" | "$GUM" choose --no-limit --no-show-help "${selarg[@]}" \
          --cursor="▶ " --cursor-prefix="[ ] " --unselected-prefix="[ ] " --selected-prefix="[✓] " \
          --cursor.foreground=6 --selected.foreground=2 --header.foreground="" \
          --label-delimiter=$'\x1f' --header="$title" --height="$h" 2>/dev/tty) || return 1
  [[ -n "$out" ]] && mapfile -t CHECKLIST < <(sort -n <<<"$out")
  return 0
}
