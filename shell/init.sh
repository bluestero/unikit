# Work shell toolkit: the one file your shell loads. Works in bash and zsh.
#   bash: ~/.bashrc has one line that sources this (install.sh adds it)
#   zsh:  ~/.zshrc has the same line (the zsh-hook part)
#
# Loads, in order: the layers' shell/init.sh (by name, a layer's requires first), then
# unikit's own (tk's hook, Tab completion). Safe to source more than once.

_work_root="$(cd "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")/.." && pwd)"

# The shell you picked (uk shell): a terminal that opened in the other one switches to it here,
# before anything else loads. Only as a terminal starts: not in a script, for a command
# (bash -ic '...'), for a shell typed inside another one, or when this file is sourced again.
_work_shell() {
  [ -z "${_work_started:-}" ] && [ -r "$HOME/.config/unikit/shell" ] || return 0
  case $- in *i*) ;; *) return 0 ;; esac
  [ -t 0 ] && [ -t 1 ] && [ -z "${BASH_EXECUTION_STRING:-}${ZSH_EXECUTION_STRING:-}" ] || return 0
  local want now=bash parent=""; [ -n "${ZSH_VERSION:-}" ] && now=zsh
  read -r want <"$HOME/.config/unikit/shell"
  case "$want" in "$now") return 0 ;; bash|zsh) ;; *) return 0 ;; esac
  [ -r "/proc/$PPID/comm" ] && read -r parent <"/proc/$PPID/comm"
  case "$parent" in bash|zsh|sh|dash|fish) return 0 ;; esac
  want=$(command -v "$want") && [ -x "$want" ] || return 0
  export SHELL="$want"   # what programs open a shell with (tmux, vim)
  # kitty's own setup for its shell (the tab's name, prompt marks): bash has it in ksi_val while
  # ~/.bashrc loads. The new shell picks it up at the end of this file.
  [ -n "${KITTY_SHELL_INTEGRATION:-${ksi_val:-}}" ] && export KITTY_SHELL_INTEGRATION="${KITTY_SHELL_INTEGRATION:-$ksi_val}"
  exec "$want"
}
_work_shell
_work_started=1   # (not exported)

# The folders once named work-toolkit move to their unikit names (once; lib/migrate.sh).
[ -r "$_work_root/lib/migrate.sh" ] && . "$_work_root/lib/migrate.sh" && unikit_migrate

# Layers (lib/layers.sh): extra parts in layers/<name>/, each from its own repo.
# Listed with ls, not a glob: an empty glob is an error in zsh.
# (Loops use $(...) because zsh doesn't split a plain variable into words.)
# Each folder goes in front, so the last one comes first: unikit's own, a layer can't take
# one of its command names (uk doctor names a layer that tries).
# Order: by name, but a layer's requires (its requires file) load before it.
_work_layer_add() {   # name: prints layers/<name> after the ones it requires, each one once
  case "$_work_seen" in *" $1 "*) return 0 ;; esac
  [ -d "$_work_root/layers/$1" ] || return 0
  _work_seen="$_work_seen$1 "
  if [ -r "$_work_root/layers/$1/requires" ]; then
    for _r in $(grep -v '^[[:space:]]*\(#\|$\)' "$_work_root/layers/$1/requires"); do _work_layer_add "$_r"; done
  fi
  echo "layers/$1"
}
_work_layers() {
  _work_seen=" "
  for _n in $(command ls -1 "$_work_root/layers" 2>/dev/null); do _work_layer_add "$_n"; done
}
for _d in $(_work_layers); do
  case ":$PATH:" in *":$_work_root/$_d/bin:"*) ;; *) [ -d "$_work_root/$_d/bin" ] && PATH="$_work_root/$_d/bin:$PATH" ;; esac
done
case ":$PATH:" in *":$_work_root/bin:"*) ;; *) PATH="$_work_root/bin:$PATH" ;; esac
export PATH

# A layer's settings come before the tools, which read them (OKTA_AWSCLI_*, KX_ALIAS_RULES).
for _l in $(_work_layers); do
  [ -r "$_work_root/$_l/shell/init.sh" ] && . "$_work_root/$_l/shell/init.sh"
done

# The editor you picked (uk editor): vim or nano, after the layers so your pick wins. Read
# again before each prompt (_work_gap), so a change reaches every open terminal.
_work_editor() {
  [ -r "$HOME/.config/unikit/editor" ] || return 0
  local e; read -r e <"$HOME/.config/unikit/editor"
  case "$e" in vim|nano) [ "${EDITOR:-}" = "$e" ] && [ "${VISUAL:-}" = "$e" ] || export EDITOR="$e" VISUAL="$e" ;; esac
}
_work_editor


# A blank line before each prompt, except the first one (and the first after
# 'clear'): a new terminal starts on the top line, not one down.
_work_gap() { _work_editor; [ -n "${_work_prompted:-}" ] && echo; _work_prompted=1; }
clear() { command clear "$@"; unset _work_prompted; }
if [ -n "${ZSH_VERSION:-}" ]; then
  autoload -Uz add-zsh-hook && add-zsh-hook precmd _work_gap
elif declare -F starship_precmd >/dev/null; then
  case "${STARSHIP_PROMPT_COMMAND:-}" in *_work_gap*) ;; *)
    STARSHIP_PROMPT_COMMAND="_work_gap${STARSHIP_PROMPT_COMMAND:+;$STARSHIP_PROMPT_COMMAND}" ;; esac
else
  case "${PROMPT_COMMAND:-}" in *_work_gap*) ;; *)
    PROMPT_COMMAND="_work_gap${PROMPT_COMMAND:+;$PROMPT_COMMAND}" ;; esac
fi

for _f in \
  shell/tk.sh \
  shell/complete.sh
do
  [ -r "$_work_root/$_f" ] && . "$_work_root/$_f"
done

# kitty sets up only the shell it starts itself. After a switch (_work_shell) it's still to do,
# the way kitty's docs say; where kitty did it already, its files do nothing.
if [ -n "${KITTY_SHELL_INTEGRATION:-}" ] && [ -n "${KITTY_INSTALLATION_DIR:-}" ]; then
  if [ -n "${ZSH_VERSION:-}" ]; then
    _f="$KITTY_INSTALLATION_DIR/shell-integration/zsh/kitty-integration"
    [ -r "$_f" ] && autoload -Uz -- "$_f" && kitty-integration && unfunction kitty-integration
  else
    _f="$KITTY_INSTALLATION_DIR/shell-integration/bash/kitty.bash"
    [ -r "$_f" ] && . "$_f"
  fi
fi
unset _f _d _l _work_root; unset -f _work_layers _work_layer_add _work_shell

# One name per tool (no okp / kctx); old shells may still have them, so drop them.
unalias okp kctx 2>/dev/null
