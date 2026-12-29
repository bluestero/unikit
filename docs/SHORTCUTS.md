# Keyboard shortcuts

Every key the toolkit sets up, by app. Start with the first table; look up the rest when you need it.

- [Start here](#start-here)
- [kitty](#kitty)
- [The shell: zsh and bash](#the-shell-zsh-and-bash)
- [VS Code](#vs-code)
- [Zed](#zed)
- [yazi](#yazi)
- [The desktop](#the-desktop)
- [The launcher](#the-launcher)
- [Pickers](#pickers)
- [Change a key](#change-a-key)

The name after each heading is the part that sets the keys up: `fk install <part>`.

## Start here

| Key | Does | Where |
|---|---|---|
| ctrl+backspace | deletes part of a word: `my-repo` → `my-` | kitty, VS Code and Zed terminals |
| alt+backspace | deletes the whole word, back to the space | kitty, VS Code and Zed terminals |
| ctrl+n / ctrl+w | new / close terminal | kitty, Zed's terminal |
| ctrl+shift+r | rename the terminal tab | kitty, VS Code, Zed |
| ↑ / ↓ | past commands that start with what you typed | zsh, bash |
| Alt+Space | open a window or an app | the desktop |
| Ctrl+Alt+T | go to kitty | the desktop |

The word keys work the same in zsh and bash.

## kitty

`kitty-config`

| Key | Does |
|---|---|
| **Tabs and windows** | |
| ctrl+n | new tab |
| ctrl+w | close the split; the last one closes the tab |
| ctrl+shift+n | new window |
| ctrl+shift+w | close the whole window, every tab |
| ctrl+page up / page down | previous / next tab |
| ctrl+shift+page up / page down | move the tab left / right |
| ctrl+shift+r | rename the tab |
| **Splits** | |
| ctrl+shift+enter | new split |
| ctrl+[ / ctrl+] | previous / next split |
| **Text** | |
| ctrl+c | copy what's selected; with nothing selected, stop the program |
| ctrl+v | paste |
| ctrl+backspace | delete part of a word |
| alt+backspace | delete the whole word |
| ctrl+shift+drag | select a rectangle, also inside pickers |
| ctrl+shift+click | open a link |
| **View** | |
| ctrl+shift+f | search the scrollback |
| ctrl+alt+f | full screen, and back |
| ctrl+shift+f5 | reload kitty's config (kitty's own key) |

kitty sends alt+backspace as ctrl+w. In nano that means search, so use ctrl+backspace there.

## The shell: zsh and bash

| Key | zsh (`zsh`) | bash (`keys`) |
|---|---|---|
| ↑ / ↓ | past commands that start with what you typed | the same |
| tab | complete; again for a menu you move through with the arrows | complete, showing every match |
| shift+tab | take the grey suggestion; with none, complete. In the menu: go back | go through the matches |
| → or end | take the grey suggestion | – |
| alt+f | take one word of the suggestion | one word forward |
| ctrl+← / ctrl+→ | one word back / forward | the same |
| ctrl+backspace | delete part of a word | the same |
| alt+backspace | delete the whole word | the same |

Completion ignores case and treats `-` and `_` as the same in both. Start a command with a space
in zsh to keep it out of the history.

## VS Code

`vscode-keys`

| Key | Does |
|---|---|
| **In the terminal** | |
| ctrl+backspace | delete part of a word |
| alt+backspace | delete the whole word |
| ctrl+shift+r | rename the terminal (needs the setting below) |
| **In the editor** | |
| shift+alt+↑ / ↓ | duplicate the line up / down |
| ctrl+alt+↑ / ↓ | add a cursor above / below |
| shift+alt+f | format the file (instead of ctrl+shift+i) |
| **In the file list** | |
| ctrl+k ctrl+e | collapse every folder |

One line for `settings.json`, so ctrl+shift+r reaches VS Code from the terminal:

```json
"terminal.integrated.commandsToSkipShell": ["workbench.action.terminal.rename"],
```

`uk shell` picks bash or zsh for its terminals, and every other app's.

## Zed

`zed-keys`

| Key | Does |
|---|---|
| **Go to** | |
| alt+1 | the editor |
| alt+2 | the terminal |
| alt+3 | the project panel |
| alt+4 | the agent panel |
| ctrl+tab / ctrl+shift+tab | next / previous tab, in order |
| **In the terminal** | |
| ctrl+n / ctrl+w | new / close terminal |
| ctrl+shift+r | rename the terminal |
| ctrl+backspace | delete part of a word |
| alt+backspace | delete the whole word |
| shift+enter | a new line without sending (Claude Code) |
| **In the editor** | |
| shift+alt+↑ / ↓ | duplicate the line up / down |
| ctrl+alt+↑ / ↓ | add a cursor above / below |
| j k | leave insert mode (only with Zed's vim mode on) |
| **In the project panel** | |
| ctrl+k ctrl+e | collapse every folder |

`uk shell` picks bash or zsh for its terminals, and every other app's.

## yazi

`yazi` and `yazi-keys`. Type `y` to open it. The toolkit adds two keys:

| Key | Does |
|---|---|
| > | pick a folder inside this one by typing |
| ctrl+backspace | delete a word in a text field (search, rename) |

yazi's own, to get going:

| Key | Does |
|---|---|
| ← / → (or h / l) | out of / into a folder |
| enter | open |
| space | select |
| y / x / p | copy / cut / paste |
| a / r / d | create / rename / move to the trash |
| / | find in this folder |
| . | show hidden files |
| q | quit; your shell moves to that folder |
| Q | quit; your shell stays where it was |
| F1 | every key |

## The desktop

GNOME only.

| Key | Does | Part |
|---|---|---|
| Alt+Space | the launcher: open windows, then apps | `rofi` |
| Alt+Shift+Space | ssh to a host | `rofi` |
| Super+S | speaker, mic, wifi, Bluetooth | `rofi` |
| Super+X | lock, suspend, log out, restart, shut down | `rofi` |
| Super+1..9 | the Nth app in the dock: open, bring to front, minimize | `app-keys` |
| Ctrl+Alt+T | go to kitty, or start it | `kitty-nautilus` |
| Ctrl+Shift+Alt+T | a new terminal window | `kitty-nautilus` |
| Ctrl+Shift+Enter | in Files: open kitty in this folder | `kitty-nautilus` |
| Super+Shift+S | a screenshot you can draw on | `flameshot` |
| Super+V | the notification list | `notification-key` |
| Super+right-drag | resize a window | `right-drag-resize` |

## The launcher

| Key | Does |
|---|---|
| → or ctrl+tab | next list (apps, ssh, files, power) |
| ← or ctrl+shift+tab | previous list |
| ctrl+b / ctrl+f | move the text cursor |
| ctrl+backspace or alt+backspace | delete a word |
| esc | close |

## Pickers

Each list shows its own keys at the top. These mean the same in all of them:

| Key | Does |
|---|---|
| type | filter |
| enter | do the main thing and close |
| esc | close |
| ctrl+↑ / ctrl+↓ | first / last row |
| ctrl+backspace / alt+backspace | delete part of a word / the whole word |

Where a list has them:

| Key | Does |
|---|---|
| tab | tick a row |
| shift+tab | tick every row from the closest ticked one to here |
| ← / → | the other tab (shown / hidden, …) |
| alt+s | sort by a column |
| alt+← / alt+→ | sort by the column beside it |
| alt+shift+← / → | move the column |

The ones you'll use most:

| List | Keys |
|---|---|
| `okcli` | enter: switch AWS profile · ctrl+r: refresh and switch · ctrl+d: make default · ctrl+x: hide |
| `kx` | enter: use the context · ctrl+d: make default · ctrl+x: hide |
| kx's pods | enter: logs · ctrl+s: a shell inside · ctrl+f: port-forward · ctrl+r: restart |
| any kx list | ctrl+p: details pane · ctrl+a: every namespace · ctrl+d: default namespace · ctrl+e: turn changes on |
| `ws` | enter: open · ← / →: which IDE · alt+h: its hats · ctrl+x: close the window |
| `hat` | ← / →: change the cell · alt+a: add a folder · ctrl+x: take its hats off |
| `twin` | enter: route through it · ctrl+x: stop |
| `k-bg` | ← / →: brightness · shift+← / →: opacity |
| `k-theme` | ← / →: Mine / All · ctrl+a: add to Mine · ctrl+f: dark / light |

## Change a key

Your changes stay when the toolkit updates:

| App | Where |
|---|---|
| kitty | `fk configs` → kitty → Edit my patch |
| bash | `fk configs` → readline → Edit my patch |
| zsh | `~/.zshrc`, below unikit's line |
| VS Code | `keybindings.json`, below the toolkit's block |
| Zed | `keymap.json`, below the toolkit's block |
| the desktop | Settings → Keyboard |

To use ctrl+w for deleting a word instead of closing the tab, put `map ctrl+w` in your kitty patch.
ctrl+shift+q still closes the tab.
