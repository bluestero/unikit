#!/usr/bin/env bash
# Sets up unikit and its layers on this machine. Safe to run any number of times:
# it checks what's already in place and only asks about what isn't.
# `./install.sh help` lists the commands. Undo any part with ./uninstall.sh.
# Log: ~/.local/state/unikit/setup.log
set -uo pipefail

repo="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
mode=ask details=0 list=0 help=0 layer="" kit="" update=""
wanted=()
for arg in "$@"; do
  case "$arg" in
    ls|list)        list=1 ;;
    help|-h|--help) help=1 ;;
    -n|--dry-run)   mode=dry ;;
    -y|--yes)       mode=yes ;;
    -d|--details)   details=1 ;;
    -p|--plain)     export UNIKIT_PLAIN=1 ;;
    --layer=*)      layer=${arg#--layer=} ;;
    --kit=*)        kit=${arg#--kit=} ;;
    --update=*)     update=${arg#--update=} ;;   # uk update: what the pull changed (lib/update.sh)
    -*) printf '✗ unknown option %s · see: ./install.sh help\n' "$arg" >&2; exit 2 ;;
    *)  wanted+=("$arg") ;;
  esac
done

setup_phase=install   # lets lib/setup.sh keep your originals (see "originals" there)
# downloads go in ~/.local/bin: a part set up in this run is found by the ones that need it
[[ ":$PATH:" == *":$HOME/.local/bin:"* ]] || PATH="$HOME/.local/bin:$PATH"
. "$repo/lib/setup.sh"
ui_status "Loading the layers' parts…"
. "$repo/lib/components.sh"
. "$repo/lib/tabs.sh"
preticked=()
[[ -n $update ]] && . "$repo/lib/update.sh"
ui_status

if (( help )); then
  ui_help ./install.sh "set up unikit and its layers" <<'EOF'
## Commands
./install.sh	a tab per group: tick what to set up, then one question per change	Enter = yes
	or alt-enter on the summary: express, no questions (each takes its default)
./install.sh <component>...	just those, e.g. ./install.sh zsh
./install.sh ls	every component and whether it's installed
./install.sh help	this page

## Options
--dry-run	show what would change; changes nothing
--details	also show diffs (e.g. ~/.bashrc) before asking
--yes	no questions, for scripted setups
--plain	don't use or offer gum (the nicer-looking lists)
--layer=<name>	only that layer's parts (uk layers uses it)
--kit=<tk|fk>	only that kit's parts, from the toolkit and every layer (fk install uses it)

./install.sh ls names every component; ./uninstall.sh undoes any of them.
Log: ~/.local/state/unikit/setup.log
EOF
  exit 0
fi

# No layers yet (a first run): offer the ones unikit knows, nothing ticked. Skipped, it's offered
# again next run, until there's a layer. Added ones are set up in this run (it starts again with them).
if [[ $mode == ask && -t 0 && -t 1 && $list == 0 && -z $layer$kit$update ]] && (( ! ${#wanted[@]} )) &&
   [[ -z $(layer_dirs "$repo") ]]; then
  first=()
  for n in "${KNOWN_LAYERS[@]}"; do first+=("$n"$'\t'"${KNOWN_LAYER_WHAT[$n]}"); done
  say ""
  say "unikit is the base: its tools come from ${B}layers${R}, and there are none here yet."
  say "${D}Add one any time later: uk layer add bluetools (or bluefeels, or a layer's git URL)${R}"
  add=()
  if checklist "Add which layers? (none is fine: unikit's own parts still set up)" "${first[@]}"; then
    for i in "${CHECKLIST[@]}"; do add+=("${KNOWN_LAYERS[i]}"); done
  fi
  if (( ${#add[@]} )); then
    for n in "${add[@]}"; do "$repo/bin/uk" layer add --no-setup "$n" || warn "couldn't add $n"; done
    [[ -n $(layer_dirs "$repo") ]] && UNIKIT_FIRST_RUN=1 exec "$repo/install.sh" "$@"
  fi
fi

# What this run may touch: one layer's parts (--layer), one kit's (--kit), else the tk parts
if [[ -n $layer ]]; then
  layer_path "$repo" "$layer" >/dev/null || { printf '✗ no layer %s · see: uk layers\n' "'$layer'" >&2; exit 2; }
  mapfile -t allowed < <(layer_parts "$layer")
elif [[ -n $kit ]]; then
  [[ -v KIT_LABEL[$kit] ]] || { printf '✗ no kit %s (tk or fk)\n' "'$kit'" >&2; exit 2; }
  mapfile -t allowed < <(kit_parts "$kit")
  (( ${#allowed[@]} )) || { echo "$kit has no parts yet: no layer brings any. Add one: uk layers"; exit 0; }
elif [[ -n $update ]]; then allowed=("${COMPONENTS[@]}")   # uk update: every part, fk's too
else mapfile -t allowed < <(main_parts); fi
for w in "${wanted[@]}"; do
  [[ " ${allowed[*]} " == *" $w "* ]] && continue
  if [[ " ${COMPONENTS[*]} " == *" $w "* ]]; then printf '✗ %s is set up with: %s %s\n' "'$w'" "$(setup_cmd "$w")" "$w" >&2
  else printf '✗ unknown command or component %s · see: ./install.sh ls\n' "'$w'" >&2; fi
  exit 2
done
named=${#wanted[@]}
(( named )) || wanted=("${allowed[@]}")
[[ -n $layer ]] && (( ! ${#wanted[@]} )) && { echo "The $layer layer has nothing to set up."; exit 0; }
# how to set a part up again, and undo it: ./install.sh, or its kit's own command
again=./install.sh undo=./uninstall.sh
if [[ -n $layer ]]; then _k=${LAYER_KIT[$layer]:-tk}; else _k=${kit:-tk}; fi
[[ $_k != tk ]] && again="$_k install" undo="$_k uninstall"

# uk update with no terminal: where things stand, and nothing changed
[[ -n $update && "$mode" == ask && ! -t 0 ]] && list=1
if [[ "$mode" == ask && $list == 0 && ! -t 0 ]]; then
  echo "This installer asks before each change, but there's no terminal to ask in."
  echo "Run it in a terminal, or use --dry-run to preview / --yes to accept everything. (./install.sh ls just lists.)"
  exit 1
fi

logf ""; logf "=== install $ts ($mode) ${wanted[*]}"
# Overview: every component and its state, grouped, in one box.
todo=() prev="" table=""
if (( list )); then table+="${B}COMPONENT${R}"$'\x1f'"${B}LAYER${R}"$'\x1f'"${B}STATE${R}"$'\x1f'"${B}NOTE${R}"$'\n'
else table+="${B}COMPONENT${R}"$'\x1f'"${B}STATE${R}"$'\x1f'"${B}NOTE${R}"$'\n'; fi
skipped=0 shown=()
declare -A ST=() NT=() ND=()   # each one's state, note and the parts it needs first, for the tabs
states_all "${wanted[@]}"   # side by side, into ST / NT / ND
for id in "${wanted[@]}"; do
  STATE=${ST[$id]} NOTE=${NT[$id]} NEED=${ND[$id]}
  [[ -z $update ]] || update_status "$id" || continue
  ST[$id]=$STATE NT[$id]=$NOTE ND[$id]=$NEED; shown+=("$id")
  [[ "$STATE" == unsupported ]] && (( skipped++ ))
  if (( ! named )) && [[ "$(group_of "$id")" != "$prev" ]]; then
    [[ -n "$prev" ]] && table+=$'\n'
    prev=$(group_of "$id"); table+="${D}$prev${R}"$'\n'
  fi
  shown_note=$NOTE; [[ $STATE == partial && $NOTE == "update: "* ]] && shown_note=""   # the badge says it
  if (( list )); then table+="  $id"$'\x1f'"$D$(layer_name "$id")$R"$'\x1f'"$(badge "$STATE" "$NEED" "$NOTE")"$'\x1f'"$D${shown_note}$R"$'\n'
  else table+="  $id"$'\x1f'"$(badge "$STATE" "$NEED" "$NOTE")"$'\x1f'"$D${shown_note}$R"$'\n'; fi
  [[ "$STATE" == missing || "$STATE" == partial || "$STATE" == needs || "$STATE" == fix || "$STATE" == new || "$STATE" == removed ]] && todo+=("$id")
  # named on the command line and installed already: still offer its settings menu (keep / look / defaults)
  (( named )) && [[ "$STATE" == installed && " ${LOOK_PARTS[*]} " == *" $id "* ]] && todo+=("$id")
  # and claude-skill: set up once any skill is in, its picker still adds or removes the others
  (( named )) && [[ $mode == ask && "$STATE" == installed && $id == claude-skill ]] && todo+=("$id")
  # and editor: named again, it asks again (switch vim and nano)
  (( named )) && [[ $mode == ask && "$STATE" == installed && $id == editor ]] && todo+=("$id")
done
[[ -n $update ]] && wanted=("${shown[@]}")   # uk update shows only parts with something to say
# Naming only installed look components (their settings menu): no table, heading or summary, just the menu.
quick=0
if (( named )) && (( ${#todo[@]} == named )); then
  quick=1
  for id in "${todo[@]}"; do [[ " ${LOOK_PARTS[*]} " == *" $id "* ]] || quick=0; done
fi
if (( quick )); then
  ok_pad=""
  if [[ "$mode" == ask && "${UNIKIT_PLAIN:-0}" != 1 ]]; then use_gum || true; fi
  for id in "${todo[@]}"; do "$(fn install "$id")"; done
  exit 0
fi
# A full setup in a terminal opens on the tabs (fzf 0.63+: its footer), even with everything
# set up (to look through); else the table and the checklist below.
tabs=0
[[ "$mode" == ask && $named == 0 && $list == 0 && -t 1 ]] && ui_fzf_at_least 0.63 && tabs=1
[[ -n $update ]] && (( ! ${#todo[@]} )) && tabs=0   # uk update with nothing to do: just the table
printf '%s' "$table" | print_table 3 | sed 's/\x1b\[[0-9;]*m//g' >>"$log_file"
if (( ! tabs )); then
  say ""
  if (( ${#todo[@]} )); then right="${#todo[@]} to $([[ -n $update ]] && echo look at || echo set up)"; else right="${G}all set${R}"; fi
  printf '%s' "$table" | ui_table "unikit" "$right"
  # Which machine this is, and what that rules out (the reasons are in the NOTE column).
  say "${D}This machine: $OS_NAME · $DESKTOP_NAME · ${PKG_MGR/none/no package manager}${R}"
  (( skipped )) && say "${D}$skipped component(s) can't run here and are skipped (⊘ above, with the reason).${R}"
  (( list )) && { [[ -n $update ]] && (( ${#todo[@]} )) && say "Run ${B}uk update${R} in a terminal to fix these."; exit 0; }
  say ""
fi
if (( ${#todo[@]} == 0 && ! tabs )); then
  if [[ -n $update ]]; then say "Everything is up to date. Nothing to do."
  elif (( skipped == ${#wanted[@]} )); then say "None of these can run on this machine. Nothing to do."
  else say "Everything is already set up. Nothing to do."; fi
  exit 0
fi

if (( tabs )); then
  had=${#todo[@]}
  tabs_pick || { say "Cancelled. Nothing changed."; exit 0; }
  (( had )) || { say "Everything is already set up. Nothing to do."; exit 0; }
  (( ${#todo[@]} )) || { say "Nothing picked. Nothing changed."; exit 0; }
  logf "picked: ${todo[*]}"
  # express (alt-enter): no questions; each one takes its default, like --yes but a "no" stays no
  [[ ${TABS_EXPRESS:-} == 1 ]] && { mode=yes express=1; logf "express"; }
fi

dry || run_lock "$again ${todo[*]}"

# Use gum when it's there. Only a full setup (no components named) offers to
# download it; "./install.sh window-calls" and the like just use the plain look.
if [[ "$mode" == ask && "${UNIKIT_PLAIN:-0}" != 1 ]] && use_gum; then
  (( named )) || { say "${G}✓${R} gum is installed, so the lists and questions use it ${D}(--plain for the plain ones)${R}"; say ""; }
elif [[ "$mode" == ask && "${UNIKIT_PLAIN:-0}" != 1 && $named == 0 ]]; then
  if ask "Install gum for a nicer-looking installer? (small download to ~/.local/bin, no sudo)"; then
    if install_gum && use_gum; then ok "gum installed"
    else warn "carrying on with the plain installer"; fi
  else
    say "      ${D}OK, plain installer. (--plain skips this question)${R}"
  fi
  say ""
fi

# Pick what to set up (nothing ticked: you tick what you want with tab). Named components or
# --yes / --dry-run skip the list.
# uk update --yes / --dry-run: what it would tick
[[ -n $update && "$mode" != ask ]] && todo=("${preticked[@]}")
if [[ "$mode" == ask && $named == 0 ]] && (( ! tabs )); then
  say "Tick what you want with ${B}tab${R}, then ${B}Enter${R} sets it up."
  say "${D}Each change still asks first (Enter = yes), and $undo undoes any of it.${R}"
  say ""
  labels=() ids=() prev=""
  for id in "${todo[@]}"; do
    if [[ "$(group_of "$id")" != "$prev" ]]; then
      prev=$(group_of "$id"); labels+=("## $prev"); ids+=("")
    fi
    [[ " ${preticked[*]} " == *" $id "* ]] && CHECKLIST_ON+="${#labels[@]} "
    labels+=("$id"$'\t'"$("$(fn title "$id")")"); ids+=("$id")
  done
  checklist "Pick what to set up:" "${labels[@]}" || { say "Cancelled. Nothing changed."; exit 0; }
  picked=()
  for i in "${CHECKLIST[@]}"; do [[ -n "${ids[i]}" ]] && picked+=("${ids[i]}"); done
  todo=("${picked[@]}")
  (( ${#todo[@]} )) || { say "Nothing picked. Nothing changed."; exit 0; }
  say ""
fi

# The layers' settings (OKCLI_NAMING_DEFAULT, KX_ALIAS_RULES, ...) as a new terminal has them:
# a part that runs a layer's tool (kx sync) uses them even in a terminal opened before the layer
# came (a first install). Only the ones this shell hasn't set: yours win, as in a new terminal.
while IFS= read -r -d '' kv; do
  [[ ${kv%%=*} =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && ! [[ -v ${kv%%=*} ]] && export "$kv"
done < <(bash -c '. "$1/shell/init.sh" >/dev/null 2>&1 </dev/null; env -0' _ "$repo" 2>/dev/null)

# What a picked part needs and isn't set up yet joins the run, set up before it (setup order).
declare -A in_run=()
for id in "${todo[@]}"; do in_run[$id]=1; done
more=1
while (( more )); do
  more=0
  for id in "${!in_run[@]}"; do
    [[ -v ND[$id] ]] || { component_state "$id"; ND[$id]=$NEED; }
    for need in ${ND[$id]}; do [[ -v in_run[$need] ]] || { in_run[$need]=1; more=1; }; done
  done
done
todo=()
for id in "${COMPONENTS[@]}"; do [[ -v in_run[$id] ]] && todo+=("$id"); done

dry || run_start "$again" "${todo[@]}"   # cut short: says what's done and what isn't
for id in "${todo[@]}"; do
  run_part "$id"
  say "${B}$("$(fn label "$id")")${R}  ${D}$id · $("$(fn title "$id")")${R}"
  (( details )) && say "      ${D}$("$(fn detail "$id")")${R}"
  if [[ -n ${ND[$id]} ]]; then   # it needed other parts: set up now?
    component_state "$id"
    if [[ $STATE == needs ]]; then
      if dry; then say "      ${D}set up right after ${NEED// / and }${R}"; else skip "needs ${NEED// / and }, which isn't set up"; fi
      continue
    fi
  fi
  # another layer's part has set up the same thing: ask, never replace silently. Not when this
  # part is set up already: they share it (the same extension from two layers), nothing changes.
  component_state "$id"
  if [[ $STATE != installed ]] && clash=$(touch_clash "$id"); then
    o=${clash%%$'\t'*}; t=${clash#*$'\t'}; t=${t%%$'\n'*}
    opts=("Skip it" "Replace $o's")
    declare -F "$(fn addboth "$id")" >/dev/null && opts+=("Add both")
    pick=$(choose "${t/#$HOME/\~} is set up by $o ($(layer_name "$o")); $id ($(layer_name "$id")) would change it too." "${opts[@]}")
    case $pick in
      "Skip it")  skip "$o keeps it"; continue ;;
      "Add both") TK_PART=$id; "$(fn addboth "$id")"; continue ;;
    esac
  fi
  TK_PART=$id   # links it makes are recorded as its (lib/setup.sh)
  if [[ -n $update && ! -v U_GONE[$id] ]] && u_dead "$id" | grep -q .; then   # links it left pointing nowhere first
    u_clean "$id"; component_state "$id"; [[ $STATE == installed ]] && continue
  fi
  "$(fn install "$id")"
done
run_finished

say ""
if dry; then
  say "Dry run, nothing changed. Add --details to see the diffs."
  exit 0
fi

# Summary: what this run did, in a box; the footer says what's next.
summary=""
for id in "${todo[@]}"; do
  component_state "$id"
  case "$STATE" in
    installed) mark="${G}✓${R}" what="ready"; [[ -n $update && -v U_GONE[$id] ]] && what="cleaned up" ;;
    partial)   mark="${Y}◐${R}" what="partly done · $again $id finishes it" ;;
    *)         mark="${D}○${R}" what="skipped · $again $id any time" ;;
  esac
  summary+="$mark $("$(fn label "$id")")"$'\x1f'"$D$what$R"$'\n'
done
printf '%s' "$summary" | print_table 3 | sed 's/\x1b\[[0-9;]*m//g' >>"$log_file"
if [[ -t 1 ]]; then
  printf '%s' "$summary" | print_table 3 |
    ui_box "done" "$([[ -n ${RELOGIN:-} ]] && echo "log out and back in once to finish" || echo "open a new terminal to pick it up")" 0 "$(ui_hint "undo: $undo")"
  # the folders this run put things in, and how to move them
  declare -A ws_parts=()
  for u in "${WS_USED[@]}"; do [[ " ${ws_parts[${u%% *}]:-} " == *" ${u#* } "* ]] || ws_parts[${u%% *}]+=" ${u#* }"; done
  for n in "${!ws_parts[@]}"; do
    say "${D}\$$n:${R} $(ws_var "$n" | sed "s|^$HOME|~|") ${D}· to move it: ws edit, then $again${ws_parts[$n]}${R}"
  done
  [[ -n ${RELOGIN:-} ]] && say "${Y}!${R} ${B}Log out and back in once:${R} some of this only loads at login (see the ! lines above)."
  say "${D}log: ${log_file/#$HOME/\~}${R}"
  # the first run set up the tk parts; a layer like bluefeels brings fk's (how it looks)
  if [[ -n ${UNIKIT_FIRST_RUN:-} && -z $kit$layer && -n $(kit_parts fk) ]]; then
    say "Next: ${B}fk install${R} ${D}(how it looks: the parts of the fk layers)${R}"
  fi
else
  printf '%s' "$summary" | print_table 3
fi
