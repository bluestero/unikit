"""./install.sh's tab view, in a scratch copy of the repo (bluefeels included: a layer whose kit is fk,
so only fk install / --kit=fk shows it) with a scratch HOME and a fake GNOME.
Nothing is set up, but in the scratch HOME by the express test: the others stop at the first question of the run, or before."""
import os
import re
import shutil
import subprocess

from fixture import REPO
from term import Term

TABS = ["Recommended", "Kitty", "Optional", "Desktop (GNOME)", "Cloud", "Apps", "Workspaces", "Claude Code"]


def copy(sb):
    dst = sb.root + "/repo"
    shutil.copytree(REPO, dst, ignore=shutil.ignore_patterns(".git", "layers.lock", "tests", "tasks", "airpr", "*.zip"))
    sb.fake("gnome-shell", "exit 0")
    return dst


def start(sb, *args):
    repo = copy(sb)
    t = Term([repo + "/install.sh", *args], sb.env, cols=120, rows=34, cwd=sb.home)
    t.wait_for("enter to the summary", timeout=20)
    t.settle()
    return repo, t


def test_every_component_is_on_a_tab(sb):
    repo, t = start(sb)
    seen = set()
    for _ in TABS:
        seen |= set(re.findall(r"^│ . (?:\[.\]|   )\s+(\S+)\s+[○✓◐⊘–] ", t.text(), re.M))
        before = t.text()
        t.key("right")
        t.wait(lambda t: t.text() != before, what="the next tab")   # one tab at a time, even when slow
        t.settle()
    t.key("esc")
    t.wait_exit()
    ls = subprocess.run([repo + "/install.sh", "ls"], env=sb.env, cwd=sb.home, capture_output=True, text=True,
                        stdin=subprocess.DEVNULL, timeout=60).stdout
    every = set(re.findall(r"^  (\S+)\s", ls, re.M)) - {"COMPONENT"}
    assert every and every == seen, (every ^ seen)


def test_esc_changes_nothing(sb):
    _, t = start(sb)
    t.key("tab", "right", "enter")
    t.wait_for("SETS UP")
    t.key("esc")
    assert t.wait_exit() == 0
    assert "Nothing changed" in t.text()
    assert not os.path.exists(sb.path("~/.bashrc")) and not os.path.exists(sb.path("~/.local/bin"))


def test_nothing_starts_ticked(sb):
    _, t = start(sb)
    assert "Summary · nothing ticked" in t.text() and "[✓]" not in t.text(), t.text()
    t.key("enter")
    t.wait_for("Nothing ticked")
    t.key("enter")                                        # enter with nothing ticked: leaves, nothing changed
    assert t.wait_exit() == 0
    assert "Nothing picked" in t.text()


def test_tick_follows_to_the_summary(sb):
    _, t = start(sb)
    t.key("down", "tab")                                # zsh-hook, the second row
    t.wait_for("Summary · 1 to set up")
    t.key("enter")
    t.wait_for("✓ zsh-hook ")
    t.settle()
    assert "✓ bash " not in t.text(), "only zsh-hook was ticked"
    t.key("esc")
    t.wait_exit()


def test_shift_tab_ticks_from_the_closest_ticked_row(sb):
    _, t = start(sb)
    t.key("tab")                                        # the first row
    t.wait_for("Summary · 1 to set up")
    t.settle()
    t.key("down", "down")
    t.settle()
    t.key("shift-tab")                                  # the third row: the second and third join
    t.wait_for("Summary · 3 to set up")
    t.wait(lambda t: t.text().count("[✓]") == 3, what="3 boxes ticked")
    t.key("esc")
    t.wait_exit()


def run(sb, repo, *args):
    p = subprocess.run([repo + "/" + args[0], *args[1:]], env=sb.env, cwd=sb.home, capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, timeout=60)
    return p.returncode, p.stdout + p.stderr


def test_feelkit_stays_out_of_the_main_install(sb):
    repo = copy(sb)
    _, out = run(sb, repo, "install.sh", "ls")
    assert "kitty-bg" not in out and "dash2dock" not in out and "fzf" in out, out
    code, out = run(sb, repo, "install.sh", "kitty-bg")
    assert code == 2 and "fk install kitty-bg" in out, out
    code, out = run(sb, repo, "uninstall.sh", "kitty-bg")
    assert code == 2 and "fk uninstall kitty-bg" in out, out
    _, out = run(sb, repo, "install.sh", "--layer=bluefeels", "ls")
    rows = set(re.findall(r"^  (\S+) ", out, re.M))
    assert "kitty-bg" in rows and "fzf" not in rows, out


def test_both_bars_ask_and_no_goes_back(sb):
    _, t = start(sb, "--layer=bluefeels")
    for _ in range(8):                                    # to GNOME looks: dash2dock, dash-to-panel first
        if "dash2dock" in (t.cursor_line() or ""):
            break
        before = t.text()
        t.key("right")
        t.wait(lambda t: t.text() != before, what="the next tab")   # one tab at a time, even when slow
        t.settle(quiet=0.2)
    t.wait(lambda t: "dash2dock" in t.cursor_line(), what="the cursor on dash2dock")
    t.key("tab", "down", "tab")
    t.wait_for("Summary · 2 to set up")
    t.key("enter")
    t.wait_for("SETS UP")
    t.key("enter")
    t.wait_for("Both bars use the same space. Keep both?")
    t.key("n")
    t.wait_gone("Keep both?")
    t.wait(lambda t: "dash2dock" in t.cursor_line() and "[✓]" in t.cursor_line(),
           what="back on the GNOME looks tab, on dash2dock, still ticked")
    t.key("esc")
    assert t.wait_exit() == 0
    assert not os.path.exists(sb.path("~/.bashrc"))


def test_both_bars_yes_sets_up(sb):
    _, t = start(sb, "--plain", "--layer=bluefeels")
    for _ in range(8):                                    # to GNOME looks: dash2dock, dash-to-panel first
        if "dash2dock" in (t.cursor_line() or ""):
            break
        before = t.text()
        t.key("right")
        t.wait(lambda t: t.text() != before, what="the next tab")   # one tab at a time, even when slow
        t.settle(quiet=0.2)
    t.wait(lambda t: "dash2dock" in t.cursor_line(), what="the cursor on dash2dock")
    t.key("tab", "down", "tab")
    t.wait_for("Summary · 2 to set up")
    t.key("enter")
    t.wait_for("SETS UP")
    t.key("enter")
    t.wait_for("Keep both?")
    t.key("y")
    t.wait_for("[y/N, default: no]")                      # the run has started: its first question
    t.close()


def test_enter_on_the_summary_sets_up_the_ticked(sb):
    _, t = start(sb, "--plain")
    t.key("tab")                                        # bash
    t.wait_for("Summary · 1 to set up")
    t.key("enter")
    t.wait_for("✓ bash ")
    t.key("enter")
    t.wait_for("[Y/n, default: yes]")                     # the run has started: its first question
    t.close()


def test_alt_enter_on_the_summary_sets_up_with_no_questions(sb):
    _, t = start(sb, "--plain")
    t.key("tab")                                        # bash
    t.wait_for("Summary · 1 to set up")
    t.key("enter")
    t.wait_for("alt-enter express")
    t.key("alt-enter")
    t.wait_for("open a new terminal", timeout=30)         # the run went to the end
    assert "(express)" in t.text() and "[Y/n" not in t.text()
    t.close()


def test_all_set_still_opens_the_tabs(sb):
    repo = copy(sb)
    os.makedirs(repo + "/layers/demo")
    with open(repo + "/layers/demo/components.sh", "w") as f:
        f.write('COMPONENTS+=(demo-part)\ngroup_demo_part() { echo Demo; }\n'
                'label_demo_part() { echo Demo; }; title_demo_part() { echo "a part that is in"; }\n'
                'detail_demo_part() { echo nothing; }; state_demo_part() { STATE=installed NOTE=""; }\n'
                'install_demo_part() { ok "already there"; }; uninstall_demo_part() { :; }\n')
    t = Term([repo + "/install.sh", "--layer=demo"], sb.env, cols=120, rows=34, cwd=sb.home)
    t.wait_for("Summary · all set", timeout=20)
    t.wait_for("demo-part")
    t.key("enter")
    t.wait_for("Everything here is set up")
    t.key("enter")
    assert t.wait_exit() == 0
    assert "Everything is already set up" in t.text()


def test_a_run_has_the_layers_settings_and_says_where_folders_went_and_to_log_out(sb):
    repo = copy(sb)
    os.makedirs(repo + "/layers/demo/shell")
    with open(repo + "/layers/demo/shell/init.sh", "w") as f:   # a terminal opened before the layer: not loaded
        f.write('export DEMO_SETTING="${DEMO_SETTING:-from the layer}"\n')
    with open(repo + "/layers/demo/components.sh", "w") as f:
        f.write('COMPONENTS+=(demo-part)\ngroup_demo_part() { echo Demo; }\n'
                'label_demo_part() { echo Demo; }; title_demo_part() { echo "a demo"; }\n'
                'detail_demo_part() { echo nothing; }; state_demo_part() { STATE=missing NOTE=""; }\n'
                'install_demo_part() { ask_ws_folder DEMO "the demo things" "~/demo-here" && say "setting: ${DEMO_SETTING:-none}"; '
                'warn "log out and back in once (demo)"; }\n'
                'uninstall_demo_part() { :; }\n')
    t = Term([repo + "/install.sh", "--yes", "--layer=demo", "demo-part"], sb.env, cols=120, rows=34, cwd=sb.home)
    assert t.wait_exit() == 0
    text = t.text()
    assert "setting: from the layer" in text, text
    assert "$DEMO: ~/demo-here · to move it: ws edit, then ./install.sh demo-part" in text, text
    assert os.path.isdir(sb.path("~/demo-here"))
    assert "log out and back in once to finish" in text and "Log out and back in once:" in text, text


def _mixed_layer(repo, kit_file=None, odd_kit="fk"):
    """A layer with a tk part and a part that names its kit (the layer's default is tk)."""
    d = repo + "/layers/mix"
    os.makedirs(d)
    if kit_file:
        with open(d + "/kit", "w") as f:
            f.write(kit_file + "\n")
    with open(d + "/components.sh", "w") as f:
        f.write('COMPONENTS+=(mix-work mix-look)\n')
        for p in ("work", "look"):
            f.write(f'group_mix_{p}() {{ echo Mix; }}; label_mix_{p}() {{ echo {p}; }}; title_mix_{p}() {{ echo {p}; }}\n'
                    f'detail_mix_{p}() {{ echo x; }}; state_mix_{p}() {{ STATE=missing NOTE=""; }}\n'
                    f'install_mix_{p}() {{ :; }}; uninstall_mix_{p}() {{ :; }}\n')
        f.write(f'kit_mix_look() {{ echo {odd_kit}; }}\n')


def test_a_layer_feeds_both_kits(sb):
    repo = copy(sb)
    _mixed_layer(repo)
    _, out = run(sb, repo, "install.sh", "ls")                       # tk: its default-kit part only
    rows = set(re.findall(r"^  (\S+) ", out, re.M))
    assert "mix-work" in rows and "mix-look" not in rows, out
    _, out = run(sb, repo, "install.sh", "--kit=fk", "ls")           # fk: bluefeels' parts and mix-look
    rows = set(re.findall(r"^  (\S+) ", out, re.M))
    assert "mix-look" in rows and "kitty-bg" in rows and "mix-work" not in rows, out
    code, out = run(sb, repo, "install.sh", "mix-look")
    assert code == 2 and "fk install mix-look" in out, out
    code, out = run(sb, repo, "uninstall.sh", "mix-look")
    assert code == 2 and "fk uninstall mix-look" in out, out


def test_a_layer_can_default_to_fk_and_a_part_can_pick_tk(sb):
    repo = copy(sb)
    _mixed_layer(repo, kit_file="fk", odd_kit="tk")
    _, out = run(sb, repo, "install.sh", "ls")
    rows = set(re.findall(r"^  (\S+) ", out, re.M))
    assert "mix-look" in rows and "mix-work" not in rows, out


def test_an_unknown_kit_is_said_and_falls_back_to_tk(sb):
    repo = copy(sb)
    _mixed_layer(repo, odd_kit="gk")
    code, out = run(sb, repo, "install.sh", "ls")
    assert "names the kit 'gk'" in out and "mix-look" in out, out
    code, out = run(sb, repo, "install.sh", "--kit=gk", "ls")
    assert code == 2 and "no kit 'gk'" in out, out


def _removable_layer(repo):
    """Two installed parts (demo-tool needs demo-base) and one that isn't installed."""
    d = repo + "/layers/demo"
    os.makedirs(d)
    with open(d + "/components.sh", "w") as f:
        f.write('COMPONENTS+=(demo-base demo-tool demo-off)\nNEEDS[demo-tool]=demo-base\n')
        for p, st in (("base", "installed"), ("tool", "installed"), ("off", "missing")):
            f.write(f'group_demo_{p}() {{ echo Demo; }}; label_demo_{p}() {{ echo {p}; }}; title_demo_{p}() {{ echo "the {p}"; }}\n'
                    f'detail_demo_{p}() {{ echo "~/{p}"; }}; state_demo_{p}() {{ STATE={st} NOTE=""; }}\n'
                    f'install_demo_{p}() {{ :; }}; uninstall_demo_{p}() {{ ok "{p} gone"; }}\n')


def start_remove(sb):
    repo = copy(sb)
    _removable_layer(repo)
    t = Term([repo + "/uninstall.sh", "--plain", "--layer=demo"], sb.env, cols=120, rows=34, cwd=sb.home)
    t.wait_for("enter to the summary", timeout=20)
    t.settle()
    return t


def test_uninstall_opens_the_tabs(sb):
    t = start_remove(sb)
    assert "demo · remove" in t.text() and "Summary · nothing ticked" in t.text(), t.text()
    assert "demo-off" in t.text(), "a part that isn't installed still shows, not tickable"
    t.key("esc")
    assert t.wait_exit() == 0
    assert "Nothing changed" in t.text()


def test_uninstall_ticks_what_needs_it(sb):
    t = start_remove(sb)
    t.key("tab")                                          # demo-base: demo-tool needs it, so it goes too
    t.wait_for("Summary · 2 to remove")
    t.key("down", "tab")                                  # unticking demo-tool keeps it: and so demo-base
    t.wait_for("Summary · nothing ticked")
    t.key("tab")                                          # demo-tool alone
    t.wait_for("Summary · 1 to remove")
    t.key("enter")
    t.wait_for("REMOVES")
    t.settle()
    assert "✗ demo-tool " in t.text() and "✗ demo-base " not in t.text(), t.text()
    t.key("enter")
    t.wait_for("Go ahead?")                               # one more question before anything goes
    t.close()
