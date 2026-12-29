# Writing a layer

A layer adds to unikit without changing it: a team's settings, repos and commands, or one
person's own look, kept in a repo of its own. unikit clones it into `layers/<name>/` and finds
everything in it by its place. Nothing is registered, and unikit never changes for it.

This page is for whoever writes one, a person or an AI. Start from the template:

```bash
cp -r <unikit>/docs/layer-template ~/code/acme-layer   # then rename "example" everywhere
cd ~/code/acme-layer && git init
uk layer check .                                       # well formed, no clashes
```

## Managing layers

```bash
uk layers                                            # the list: what's there, the kits it feeds, where from, which version; alt-i: about it
uk layer add git@github.com:acme/acme-toolkit.git   # clones into layers/acme (a unix- prefix and -toolkit are dropped), asks, offers to set it up
uk layer rm acme                                     # deletes it (refuses while it has unpushed work)
uk layer check ~/code/acme-toolkit                   # a layer you're making: well formed, no clashes with unikit or the layers here
```

`layers/` is gitignored; there's nothing to register. Copying a folder into `layers/` works too
(no updates then). `lib/layers.sh` has the list below in short.

## What a layer can hold

All optional. A layer with none of these is an error (`uk doctor` says so).

| Path | What unikit does with it |
|---|---|
| `bin/<command>` | on PATH in every shell, **after** unikit's own folders: a command unikit has never runs from a layer. The `commands` part also links it into `~/.local/bin` (not where another program has the name) |
| `tk/<name>`, `fk/<name>` | the kit's subcommands: `tk <name>`, `fk <name>`. Not on PATH, so there's one way to run each. Not `ls`, `install`, `uninstall`, `help`: every kit has those |
| `shell/init.sh` | sourced by every bash and zsh, before unikit's tools load: settings they read (`OKTA_AWSCLI_*`, `KX_ALIAS_RULES`, …), aliases. Layers load by name, the ones in its `requires` before it. Runs in every new terminal: keep it fast and silent |
| `components.sh` | installer parts (below) |
| `kit` | one line, `tk` or `fk`: the kit its parts go to (default `tk`). A part can name its own: `kit_<id>() { echo fk; }` |
| `tools` | a line per command for the kit's picker and help: `name\|group\|what it does\|program it needs[\|kit]` |
| `requires` | other layers it needs, one name per line. A layer should need only unikit; `uk doctor` and `uk layer add` say when one is missing |
| `workspaces` | a shared workspace list (`lib/workspaces.sh`: bluetools' ws opens them, `ws_var NAME` gives its folders to any layer) (folder and GitHub repo per line); `@<name>` in a person's own list brings it in |
| `claude/skills/<skill>/SKILL.md` | Claude Code skills, linked by unikit's `claude-skill` part (a picker of skills and profiles, also `uk skills`). A skill lives with the command it documents |
| `claude/plugins` | Claude Code plugins from GitHub, a line each: `plugin@marketplace\|owner/repo\|what it gives` (`#` comments). The same picker installs them in the profiles picked (`claude plugin install`) |
| `README.md` | its first paragraph is the about card in `uk layers` (alt-i): keep it plain text, right under the `#` title (no images or badges before it) |
| `VERSION` | optional; shown next to its commit in `uk version` and `uk layers` |

## Installer parts (`components.sh`)

unikit sources it after its own parts, so its helpers are there. A part `<id>` (functions use
`<id>` with `-` as `_`):

```bash
COMPONENTS+=(acme-thing)
label_acme_thing()   { echo "acme-thing"; }                     # short name
title_acme_thing()   { echo "what you get, in plain words"; }
detail_acme_thing()  { echo "~/.config/acme/thing.conf"; }      # what it touches (--details)
state_acme_thing()   { NOTE=""; STATE=missing; }                # installed | partial | missing | n/a
install_acme_thing() { ...; }                                   # ask first; nothing when already done
uninstall_acme_thing() { ...; }                                 # puts back what was there
```

Optional, per part:

| | |
|---|---|
| `group_<id>` | its installer tab (`GROUP_ABOUT[<group>]="one line"` for a new group) |
| `touches_<id>` | what it changes, one per line: a file, or `dconf:/a/path/`. Before it changes something another layer's part set up, the installer asks (below) |
| `addboth_<id>` | sets it up beside the other layer's, when that makes sense ("Add both") |
| `config_<id>` | a preset for `<kit> configs` (the part's kit), one line: `file\|name\|program\|the config\|the preset\|link, block or merge\|your patch's file name\|what it is`, or a GNOME extension's settings: `dconf\|name\|uuid\|dconf path\|the preset (a dconf dump)\|name its originals keep\|what it is\|keys to ignore (regex)`. A `merge` preset (a program that rewrites its own config) brings `merge_build_<id>`, `merge_ours_<id>`, `merge_made_<id>` and `merge_keep_<id>`. `config_after_<id>` (a change made: what has to notice it) and `config_saved_<id>` (its patch edited: the result line) when it needs them. The top of `lib/configs.sh` has the details |
| `doctor_<id>` | its own checks for `<kit> doctor`, run when the part is set up: a line each, `✓ what's fine` or `! what's wrong — the fix`. A part set up only in part is left out, unless its state's `NOTE` is `clash: <what>` (a shortcut something else also has) |
| `requires_<id>` | what the machine needs: `linux`, `apt`, `gnome` (space separated) |
| `kit_<id>` | `fk` or `tk`, against the layer's `kit` |
| `NEEDS[<id>]="other-id"` | a part that must be set up first |
| `CLASHES+=("id other\|question")` | two parts that shouldn't both be in: asked on the summary |
| `LOOK_PARTS+=(<id>)` | a settings look: keep / re-apply / reset menu |

Helpers (`lib/setup.sh`): `ask "question" [y\|n]`, `choose "question" option…`, `ok`, `skip`, `warn`,
`fail`, `say`, `dry` (true in `--dry-run`), `linked <link> <target>`, `link_file`, `unlink_file`
(backs up a real file first, puts it back after), `set_block <file> <body>`, `has_block`,
`drop_block` (unikit's marked block in an rc file: **one per file**, so declare the file in
`touches_`), `apt_install`, `as_root`, `backup`; for a program from its releases, `get_tool`,
`gh_tool`, `tool_state`, `drop_tool` (a `ver_<program>` function gives its version when
`--version` doesn't); `shared_keep <id>` at the top of an uninstall, for a thing another layer's
part may bring too (see below).

Rules every part keeps:

- **Ask before changing anything**; risky things default to No. `--yes` answers yes,
  `--dry-run` changes nothing and says what it would do.
- **Run it twice, nothing changes** the second time: check first, change only what's missing.
- **Uninstall puts back** what was there (the helpers keep backups for you).
- **Every choice is a picker** (`ask`, `choose`, `confirm`, `ui_ask`), never a typed y/N.
- **Names start with the layer's name**: parts, functions, variables, commands.

## Lists and messages: what's ready made

A layer's commands use unikit's pieces, so they look and work like the rest and get its fixes.
The comment above each function says how to call it. At the top of a command in `bin/`:

```bash
SELF=$(readlink -f "${BASH_SOURCE[0]}")
ROOT=${SELF%/*}; until [[ -f $ROOT/lib/ui.sh || -z $ROOT ]]; do ROOT=${ROOT%/*}; done
. "$ROOT/lib/ui.sh"        # and . "$ROOT/lib/inplace.sh" for a list that asks questions
```

Most lists need no more than a description: `lib/pick.sh` makes the list from it, with the layout,
sorting, key hints, results in the footer, and a plain table where there's no terminal.

```bash
. "$ROOT/lib/ui.sh"; . "$ROOT/lib/pick.sh"
pick_title="acme · servers"
pick_columns="NAME|REGION|STATE"
pick_keys="enter: connect · ctrl-r: restart"
pick_tick=yes                          # optional: rows can be ticked
pick_hide=yes                          # optional: shown / hidden tabs, ctrl-x
pick_rows()   { acme_list; }           # a line per row, cells split by TAB
pick_enter()  { acme_connect "$1"; }   # the list closes, then this runs
pick_ctrl_r() { acme_restart "$@"; }   # in the background, the list stays open; its last line is the result
pick_run "$@"
```

The top of `lib/pick.sh` has the rest; the template's `bin/example-servers` is one to copy. A list whose keys ask questions
is still made by hand, from these:

| You need | Use |
|---|---|
| a list to pick from | `ui_fzf "title" --header='enter: open · esc: cancel'`; `--sortable` adds sorting and moving columns |
| to know a list that stays open can run here | `ui_list_ok` (a terminal, fzf 0.63+); print a plain table when not |
| yes / no, or a typed answer | `confirm`, `ui_ask`; inside a list `ip_confirm`, `ip_ask`, `ip_reask` |
| a result in the footer, gone after 5 s | `ui_fzf --toast`, and the key prints `ui_toast "✓ done"` |
| slow work while the list stays open | `ui_bg <command>`, which ends with `ui_todo "$(ui_toast "✓ done")"` |
| a list to tick rows in | `ui_tick_table`, `ui_tick_keys`, `ui_tick_binds`; in a sortable list `ui_tick_cmd`, `ui_tick_range_cmd` |
| rows people can hide | `ui_hidden_tabs`, `ui_hidden_key`, `ui_hidden_done`, and `ui_lines` to keep them in a file |
| a table or a box | `ui_table`, `ui_fields`, `ui_box`; a message line in a table is a row with one cell |
| a `doctor` command | `ui_check` for each check, then `ui_checks_box "acme doctor"` |
| PROD marked the same everywhere | `is_prod`, `env_badge`, `ui_badge PROD` |

## Living next to other layers

| What clashes | What happens |
|---|---|
| a part name unikit or another layer has | the loader leaves **all** this layer's parts out, with one line; `uk doctor` names it |
| a file or dconf path another layer's part set up (from `touches_`) | the installer asks: **Skip it** (default; `--yes` and dry runs skip too), **Replace** theirs (backups as always), or **Add both** (with `addboth_<id>`) |
| one thing two layers both bring (a GNOME extension: each layer has its own part, the same `touches_`) | the second part finds it set up (its state says so) and isn't asked about; its uninstall starts with `shared_keep <id>`, which leaves it while the other's part has it set up (asked, default No; `--yes` keeps it) |
| a command unikit has | never runs from the layer (unikit is first on PATH); `uk doctor` says so |
| a command another layer has | the first on PATH runs; `uk doctor` says so |
| a layer it needs isn't there | `uk doctor` and `uk layer add` say so |
| a function in `components.sh` that unikit or another layer has | the one loaded last replaces the other; `uk doctor` names it. Prefix helpers with the layer's name |
| a function, alias or variable `shell/init.sh` sets that unikit or another layer sets | the last layer sourced wins; `uk doctor` names it (adding to `PATH` or `PROMPT_COMMAND` is fine). Prefix with the layer's name |
| a Claude skill folder or a `tools` name another layer has | only one skill can be linked, the picker shows the tool twice; `uk doctor` says so |
| `components.sh` that doesn't load (a syntax error, an unset variable) | the loader leaves the layer's parts out, with one line; a part's `state_` that fails marks that part, never stops the installer |

## Trust: what people see before your code runs

A layer's code runs on the machine of whoever adds it: `shell/init.sh` in every shell, its
commands, `components.sh` whenever the installer or `tk` runs, its skills as instructions to Claude.

- `uk layer add` clones it aside, shows where it's from, the commit, and that list, then asks
  (default No). Yes pins the commit in `layers.lock` (in their unikit folder, not in git).
- `uk update` lists a layer whose **code** changed since the pin unticked, the changed files under
  the cursor and the diff on alt-i; ticking it trusts it and moves the pin. Docs (`*.md` at the top,
  `docs/`) and the plain lists (`tools`, `kit`, `requires`, `workspaces`, `VERSION`) aren't code.
  `--yes` pulls everything else and holds those back.
- `uk doctor` says when a layer moved past its pin some other way (a `git pull` by hand, or commits
  made in it): `uk update` shows those and moves the pin.
- Layers added before pins existed are pinned where they are on the first `uk update`.
- `uk doctor` notes, under each layer, the files that call `sudo` or the network (`sudo:`,
  `network:` for curl, wget, git, pip, npm): to see, not a problem.

So: small commits that say what they change, and code changes kept apart from doc changes,
make your layer quick to trust.

## Checking it

```bash
uk layer check ~/code/acme-layer    # before you push: shape, tools lines, commands, part names, pickers
uk layer add <url> && uk doctor     # on a machine: the whole, pins included
tk install --dry-run --layer=acme   # its parts, nothing changed
```

`uk layer check` checks a folder anywhere against unikit and the layers there (a copy of the same
layer in `layers/` aside): what `uk doctor` checks for one layer, plus its part names. In a described picker (`lib/pick.sh`) it finds a key with no
function, a function with no key, a key the list or kitty uses, and missing pieces; it reads the
command, never runs it.
