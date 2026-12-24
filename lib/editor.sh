# The editor files open in (git commits, crontab -e, sudoedit, the toolkit's own "edit"): vim
# or nano, kept in ~/.config/unikit/editor; shell/init.sh sets EDITOR and VISUAL from it.
# Used by the installer's editor part (lib/components.sh) and uk editor (bin/uk).
editor_file="$HOME/.config/unikit/editor"
EDITORS=(nano vim)
editor_pick() { local e; [[ -r $editor_file ]] && read -r e <"$editor_file"; [[ " ${EDITORS[*]} " == *" ${e:-} "* ]] && printf '%s' "$e"; }
editor_save() { mkdir -p "${editor_file%/*}" && printf '%s\n' "$1" >"$editor_file"; }
