# A picker described, not built: a command says what its rows and keys are, pick_run makes the
# list (layout, sorting, key hints, ticks, hidden rows, slow work in the background, results in
# the footer). Sourced after lib/ui.sh.
#
#   pick_title="acme · servers"
#   pick_columns="NAME|REGION|STATE"
#   pick_keys="enter: connect · ctrl-r: restart"   # what each key does, in words
#   pick_rows()   { acme_list; }           # a line per row, its cells split by TAB
#   pick_enter()  { acme_connect "$1"; }   # the list closes, then this runs in the terminal
#   pick_ctrl_r() { acme_restart "$@"; }   # the list stays open: runs in the background, the last
#                                          # line it prints (ok, warn, die) is the footer's result
#   pick_run "$@"                          # at the end: the picker, or `ls` for the table
#
# Optional:
#   pick_id=2       the column that names a row, what the keys are given (default 1; colours and
#                   a ● in front are left out). Two rows can't have the same.
#   pick_tick=yes   rows can be ticked; the keys get every ticked row, or the one under the cursor
#   pick_hide=yes   shown / hidden tabs, ctrl-x moves rows (kept in ~/.config/<command>/hidden)
#   pick_here="ctrl-x"   keys that act on the row in use (its first cell starts with ui_mark_here's
#                   ●), wherever the cursor is; with no row in use they aren't shown and do nothing
# Keys the list has itself can't be in pick_keys (_pick_own_keys): pick_run stops and says so.
# `uk layer check` finds that and the other mistakes in a description (pick_check).
#
# A command with subcommands of its own hands over two words: ""|__pick) pick_run "$cmd" "$@"
# and has pick_ls [right-side label] for its ls. The keys call the command again
# (<command> __pick ...), so what's above pick_run runs on every key: keep it fast.
# The list's folder, $PICK: on, id, keys.*, above (ui_tick_key's), ids, here, counts, tab, busy.

PICK_SELF=$(readlink -f "$0")

pick_run() {
  case ${1:-} in
    "") _pick_open ;;
    ls|list) pick_ls ;;
    __pick) shift; [[ -z ${NO_COLOR:-} ]] && ui_color; _pick_key "$@" ;;
    *) die "unknown command '$1' · ${0##*/}: the picker · ${0##*/} ls: the table" ;;
  esac
}

# Every row in a box; plain when piped.
pick_ls() {   # [right-side label]
  [[ -t 1 ]] || ui_no_color
  local t; t=$(_pick_table) || return 1
  cut -f1 <<<"$t" | ui_table "$pick_title" "${1:-}"
}

_pick_nouns() { printf '%s' "${pick_title#* · }"; }   # "acme · servers" -> servers
_pick_hidden() { printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/${PICK_SELF##*/}/hidden"; }

# The title row, then the rows: cells split by \x1f, the row's id after a TAB. In the list, only
# the open tab's rows, with their boxes; it notes their ids and how many each tab has.
_pick_table() {
  local rows tab=""; rows=$(pick_rows) || return 1
  [[ -n $rows || -n ${PICK:-} ]] || { warn "No $(_pick_nouns) available."; return 1; }
  [[ -n ${PICK:-} && -n ${pick_hide:-} ]] && tab=$(<"$PICK/tab")
  printf '%s\n' "$rows" | LC_ALL=C awk -F '\t' -v cols="$pick_columns" -v idc="${pick_id:-1}" -v d="${PICK:-}" \
      -v tick="${pick_tick:-}" -v tab="$tab" -v hf="$(_pick_hidden)" -v nouns="$(_pick_nouns)" \
      -v b="$C_BOLD" -v r="$C_RESET" -v on="$C_GREEN[✓]$C_RESET " '
    BEGIN {
      if (d != "" && tick != "") { box = "[ ] "; while ((getline l < (d "/on")) > 0) T[l] = 1 }
      if (tab != "") while ((getline l < hf) > 0) H[l] = 1
      gsub(/\|/, r "\037" b, cols); print (box == "" ? "" : "    ") b cols r "\t"
      if (d != "") { printf "" > (d "/ids"); printf "" > (d "/here") }
    }
    $0 == "" { next }
    {
      id = $idc; gsub(/\033\[[0-9;]*m/, "", id); sub(/^ *(● *)?/, "", id); sub(/ +$/, "", id)
      c = $1; gsub(/\033\[[0-9;]*m/, "", c); if (d != "" && c ~ /^ *●/) print id > (d "/here")
      if (tab != "") { hid = id in H; n[hid]++; if (hid != (tab == "hidden")) next }
      gsub(/\t/, "\037"); print (box == "" ? "" : id in T ? on : box) $0 "\t" id; shown++
      if (d != "") print id > (d "/ids")
    }
    END {
      if (d != "" && !shown) print (tab == "hidden" ? "Nothing hidden: ctrl-x on the shown tab hides a row" : "No " nouns " to show") "\t"
      if (tab != "") print n[0] + 0, n[1] + 0 > (d "/counts")
    }'
}

_pick_is_here() { [[ " ${pick_here:-} " == *" $1 "* ]]; }   # key: acts on the row in use?

# The key hints, "%n" where the number of ticked rows goes.
_pick_hints() {   # some: with rows ticked
  local k out="" t=""; local -a keys
  [[ ${1:-} == some ]] && t=" %n ticked"
  mapfile -t keys <<<"${pick_keys// · /$'\n'}"
  for k in "${keys[@]}"; do
    [[ -n $k ]] || continue
    if _pick_is_here "${k%%:*}"; then [[ -s $PICK/here ]] && out+="$k · "; else out+="$k$t · "; fi
  done
  [[ -n ${pick_hide:-} ]] && out+="$(ui_hidden_key "$(<"$PICK/tab")" ${t:+%n}) · ←→: shown / hidden · "
  [[ -n ${pick_tick:-} ]] && out+="tab: tick · shift-tab: tick a range · ctrl-a: all / none · "
  printf '%s' "${out}alt-s/alt-←→: sort by column · esc: cancel"
}
# Kept in $PICK, where tab reads them (ui_tick_key), with the tabs that go above.
_pick_header() {
  local shown hidden
  ui_put "$PICK/keys.none" "$(_pick_hints)"; ui_put "$PICK/keys.some" "$(_pick_hints some)"
  [[ -n ${pick_hide:-} ]] || return 0
  read -r shown hidden <"$PICK/counts"
  ui_put "$PICK/above" "$(ui_hidden_tabs "$(<"$PICK/tab")" "$shown" "$hidden")"
}

# (ctrl-i is tab in a terminal, ctrl-m enter, ctrl-h ctrl-backspace)
_pick_own_keys() {
  printf ' esc ctrl-i ctrl-m ctrl-h alt-bs ctrl-up ctrl-down alt-s alt-left alt-right alt-shift-left alt-shift-right '
  [[ -n ${pick_tick:-} ]] && printf 'tab shift-tab ctrl-a '
  [[ -n ${pick_hide:-} ]] && printf 'ctrl-x left right '
  return 0
}

_pick_open() {
  local k q table prompt out rc own; local -a binds=() ids=() cols
  own=$(_pick_own_keys)
  while IFS= read -r k; do
    [[ $own != *" ${k%%:*} "* ]] || die "pick_keys: the list uses ${k%%:*} itself · give '${k#*: }' another key"
  done <<<"${pick_keys// · /$'\n'}"
  ui_list_ok || { pick_ls; return; }
  PICK=$(mktemp -d) || return 1; export PICK
  : >"$PICK/on"; echo f2 >"$PICK/id"; echo shown >"$PICK/tab"
  table=$(_pick_table) || { rm -rf "$PICK"; return 1; }
  [[ -s $PICK/ids || -n ${pick_hide:-} ]] || { rm -rf "$PICK"; warn "No $(_pick_nouns) available."; return 1; }
  _pick_header
  q="$(printf %q "$PICK_SELF") __pick"
  while IFS= read -r k; do
    k=${k%%:*}; [[ -z $k || $k == enter ]] || binds+=(--bind "$k:transform:$q $k {2}")
  done <<<"${pick_keys// · /$'\n'}"
  if [[ -n ${pick_tick:-} ]]; then
    binds+=(--bind "tab:transform:$(ui_tick_cmd "$PICK") {2}" --bind "shift-tab:transform:$(ui_tick_range_cmd "$PICK") {2} {*2}"
            --bind "ctrl-a:transform:$q _all")
  fi
  if [[ -n ${pick_hide:-} ]]; then
    binds+=(--bind "start:transform:$q _header" --bind "ctrl-x:transform:$q _hide {2}"
            --bind "left:transform:$q _tab" --bind "right:transform:$q _tab")
  fi
  IFS='|' read -ra cols <<<"$pick_columns"; prompt=${cols[${pick_id:-1}-1]##+( )}
  out=$(ui_fzf "$pick_title" --sortable --header-lines=1 --delimiter=$'\t' --with-nth=1 --with-shell='bash -c' --toast \
    --prompt="${prompt,,}> " --header="$(<"$PICK/keys.none")" "${binds[@]}" <<<"$table"); rc=$?
  mapfile -t ids <"$PICK/on"; (( ${#ids[@]} )) || ids=("$(cut -f2 <<<"$out")")
  rm -rf "$PICK"; unset PICK
  (( rc == 0 )) && [[ -n ${ids[0]} ]] || return 0
  pick_enter "${ids[@]}"
}

# What a key does: prints fzf actions.
_pick_key() {   # key id
  local k=$1 id=${2:-} msg; local -a ids=()
  case $k in
    _run) shift; _pick_bg "$@"; return ;;
    _header) ui_tick_header "$PICK"; return ;;
    _all) ui_tick_all "$PICK/on" "$PICK/ids"; ui_tick_redraw "$PICK/on" f2; printf '+'; ui_tick_header "$PICK"; return ;;
    _tab)
      if [[ $(<"$PICK/tab") == hidden ]]; then echo shown; else echo hidden; fi >"$PICK/tab.new"
      mv -f "$PICK/tab.new" "$PICK/tab"; : >"$PICK/on"
      _pick_redraw 1; return ;;
  esac
  if _pick_is_here "$k"; then mapfile -t ids <"$PICK/here"
  else mapfile -t ids <"$PICK/on"; (( ${#ids[@]} )) || ids=("$id"); fi
  [[ -n ${ids[0]:-} ]] || return 0
  if [[ $k == _hide ]]; then
    msg=$(ui_hidden_done "$(<"$PICK/tab")" "$(_pick_nouns)" "${ids[@]}")
    ui_lines "$([[ $(<"$PICK/tab") == hidden ]] && echo del || echo add)" "$(_pick_hidden)" "${ids[@]}"
    : >"$PICK/on"; _pick_redraw && { printf '+'; ui_toast "$msg"; }
    return
  fi
  [[ -e $PICK/busy ]] && { ui_toast "Still working: wait for it to finish"; return; }
  : >"$PICK/busy"
  ui_bg "$PICK_SELF" __pick _run "$k" "${ids[@]}"
  if [[ -s $PICK/on ]] && ! _pick_is_here "$k"; then
    : >"$PICK/on"; ui_tick_redraw "$PICK/on" f2; printf '+'; ui_tick_header "$PICK"; printf '+'
  fi
  echo busy >"$UI_TOAST_DIR/id"   # the footer stays until the result
  ui_fz change-footer "⟳ $(_pick_did "$k" "${ids[@]}")…"
}

_pick_did() {   # key ids...: "restart web-1", "restart 3 servers"
  local w=${pick_keys#*"$1: "}; w=${w%% · *}; shift
  if (( $# == 1 )); then printf '%s %s' "$w" "$1"; else printf '%s %s %s' "$w" "$#" "$(_pick_nouns)"; fi
}

# In the background: the key's function, then the rows again and its result in the footer.
_pick_bg() {   # key ids...
  local k=$1 msg rc mark="${C_GREEN}✓${C_RESET}" draw; shift
  msg=$( "pick_${k//-/_}" "$@" 2>&1 ); rc=$?
  msg=$(grep . <<<"$msg" | tail -n 1)
  (( rc )) && mark="${C_RED}✗${C_RESET}"
  [[ -n $msg ]] || msg=$(_pick_did "$k" "$@")
  [[ $(strip_ansi "$msg") == [✓✗!]\ * ]] || msg="$mark $msg"
  [[ -d $PICK ]] || return 0   # closed meanwhile
  draw=$(_pick_redraw 2>/dev/null)
  ui_todo "${draw:+$draw+}$(ui_toast "$msg")"
  rm -f "$PICK/busy"
}

# The rows made again and the header with them. Rows that can't be had: the list stays as it is.
_pick_redraw() {   # [row to go to]
  local t; t=$(_pick_table) || return 1
  _pick_header; ui_live_feed "$@" <<<"$t"; printf '+'; ui_tick_header "$PICK"
}

# For uk layer check and uk doctor: the mistakes in a command's description, a line each. It reads
# the file and never runs it, so a value it can't know (made with $, set twice) isn't judged.
pick_check() {   # file
  local text err v n k w f fns own seen=" " known=1
  local pick_title="" pick_columns="" pick_keys="" pick_id="" pick_tick="" pick_hide="" pick_here=""
  err=$(bash -n "$1" 2>&1) || { echo "doesn't parse: $(head -1 <<<"$err")"; return; }
  text=$(grep -v '^[[:space:]]*#' "$1")
  for v in title columns keys id tick hide here; do
    n=$(grep -oE "(^|[; ])pick_$v\+?=(\"[^\"]*\"|'[^']*'|[^ ;]*)" <<<"$text")
    if [[ -z $n ]]; then
      [[ $v == title || $v == columns ]] && echo "has no pick_$v"
    elif [[ $n == *$'\n'* || $n == *"pick_$v+="* || $n == *[\$\`]* ]]; then
      [[ $v == title || $v == columns ]] || known=0
    else n=${n#*=}; n=${n#[\"\']}; printf -v "pick_$v" '%s' "${n%[\"\']}"; fi
  done
  fns=" $(grep -oE '(^|[; ])pick_[a-z0-9_]+ *\(\)' <<<"$text" | tr -d ' ;()' | tr '\n' ' ')"
  for f in pick_rows pick_enter; do [[ $fns == *" $f "* ]] || echo "has no $f()"; done
  if ! grep -q 'pick_run' <<<"$text"; then echo "never calls pick_run"
  elif ! grep -qE 'pick_run "\$@"|__pick' <<<"$text"; then echo "its keys do nothing: hand __pick to pick_run too"; fi
  (( known )) || return 0
  if [[ -n $pick_id && -n $pick_columns ]]; then
    n=${pick_columns//[!|]/}; n=$(( ${#n} + 1 ))
    [[ $pick_id =~ ^[1-9][0-9]*$ ]] && (( pick_id <= n )) || echo "pick_id is $pick_id: there are $n columns"
  fi
  own=$(_pick_own_keys)
  while IFS= read -r w; do
    [[ -n $w ]] || continue
    k=${w%%:*} f=pick_${k//-/_}
    if [[ $w != *': '* ]]; then echo "pick_keys: '$w' should be 'key: what it does'"; continue; fi
    [[ $seen == *" $k "* ]] && echo "pick_keys has $k twice"
    seen+="$k "
    if [[ $k == enter ]]; then continue
    elif [[ $own == *" $k "* ]]; then echo "pick_keys: the list uses $k itself"
    elif [[ " ctrl-n ctrl-w ctrl-c ctrl-v ctrl-[ ctrl-] " == *" $k "* ]]; then echo "pick_keys: kitty uses $k"
    elif ! [[ $k =~ ^(f[0-9]+|del|((ctrl|alt|shift)-)+[^\ ]+)$ ]]; then echo "pick_keys: $k can't be a key here (ctrl-r, alt-r, f5)"
    elif [[ $fns != *" $f "* ]]; then echo "pick_keys has $k, but there's no $f()"; fi
  done <<<"${pick_keys// · /$'\n'}"
  for f in $fns; do   # a key's function with no key
    [[ $f =~ ^pick_(ctrl|alt|shift|f[0-9]|del) ]] || continue
    k=${f#pick_}; k=${k//_/-}
    [[ $seen == *" $k "* ]] || echo "$f() never runs: pick_keys has no $k"
  done
  for k in $pick_here; do
    [[ $k != enter && $seen == *" $k "* ]] || echo "pick_here: $k isn't one of the side keys in pick_keys"
  done
  return 0
}
