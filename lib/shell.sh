# The shell your terminals open in: bash or zsh, kept in ~/.config/unikit/shell. Whatever shell an
# app starts, unikit's shell/init.sh switches to this one as it loads (_work_shell), so it needs no
# chsh (a password, a new login, and a company policy can block it). Used by uk shell (bin/uk).
shell_file="$HOME/.config/unikit/shell"
SHELLS=(bash zsh)
login_shell_name() { local s; s=$(getent passwd "${USER:-$(id -un)}" | cut -d: -f7); printf '%s' "${s##*/}"; }
shell_pick() { local s; [[ -r $shell_file ]] && read -r s <"$shell_file"; [[ " ${SHELLS[*]} " == *" ${s:-} "* ]] && printf '%s' "$s"; }
shell_save() { mkdir -p "${shell_file%/*}" && printf '%s\n' "$1" >"$shell_file"; }
# shell_loads_unikit <shell> <unikit's folder>: its rc file has unikit's line
shell_loads_unikit() { grep -qF "$2/shell/init.sh" "$HOME/.${1}rc" 2>/dev/null; }
