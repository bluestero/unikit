"""lib/pick.sh: a described picker. The command says its rows and keys; the engine makes the list."""
import os
import subprocess

from fixture import REPO
from term import Term

ACME = r'''#!/usr/bin/env bash
set -uo pipefail
. "%s/lib/ui.sh"; . "%s/lib/pick.sh"
pick_title="acme · servers"
pick_columns="NAME|REGION|STATE"
pick_keys="enter: connect · ctrl-r: restart"
%s
pick_rows()   { printf '%%s\n' "$(ui_mark_here) web-1	eu	$(cat "$HOME/state" 2>/dev/null || echo up)" "web-2	us	up" "db-1	eu	down"; }
pick_enter()  { echo "connected to $*"; }
pick_ctrl_r() { sleep 0.5; [[ $1 != db-1 ]] || die "db-1 is locked"; echo restarted >"$HOME/state"; echo "$*" >>"$HOME/restarts"; }
pick_run "$@"
'''


def acme(sb, options=""):
    f = os.path.join(sb.bin, "acme")
    with open(f, "w") as fh:
        fh.write(ACME % (REPO, REPO, options))
    os.chmod(f, 0o755)
    return f


def opened(sb, options=""):
    t = Term([acme(sb, options)], sb.env, cols=130)
    t.wait_for("name>")
    t.wait_for("db-1")
    t.settle()
    return t


def test_no_terminal_prints_the_table(sb):
    f = acme(sb, "pick_tick=yes; pick_hide=yes")
    for args in ([], ["ls"]):
        p = subprocess.run([f, *args], env=sb.env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=20)
        lines = p.stdout.splitlines()
        assert p.returncode == 0 and len(lines) == 4, p.stdout + p.stderr
        assert lines[0].split() == ["NAME", "REGION", "STATE"] and "[ ]" not in p.stdout, p.stdout
    p = subprocess.run([f, "nope"], env=sb.env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=20)
    assert p.returncode == 1 and "unknown command 'nope'" in p.stderr, p.stderr


def test_enter_closes_and_gets_the_row(sb):
    t = opened(sb)
    assert "[ ]" not in t.text() and "tab tick" not in t.text(), t.text()
    t.key("enter")   # web-1, without its mark
    assert t.wait_exit() == 0
    assert "connected to web-1" in t.text(), t.text()


def test_a_key_runs_behind_the_open_list(sb):
    t = opened(sb)
    t.key("down", "ctrl-r")
    t.wait_for("restart web-2…")
    t.wait_for("✓ restart web-2")
    t.wait(lambda t: "restarted" in (t.line_with("web-1") or ""), what="the rows again")
    assert "web-2" in t.cursor_line(), t.text()
    t.key("down", "ctrl-r")
    t.wait_for("✗ db-1 is locked")
    assert t.alive() and sb.read("~/restarts") == "web-2\n"
    t.key("esc")
    assert t.wait_exit() == 0


def test_ticked_rows(sb):
    t = opened(sb, "pick_tick=yes")
    t.key("tab", "down", "tab")
    t.wait_for("restart 2 ticked")
    t.wait(lambda t: t.text().count("[✓]") == 2, what="both boxes ticked")
    t.key("ctrl-r")
    t.wait_for("✓ restart 2 servers")
    assert sb.read("~/restarts") == "web-1 web-2\n"
    t.wait(lambda t: "[✓]" not in t.text() and "ticked" not in t.text(), what="the ticks to go")
    t.key("ctrl-a")
    t.wait_for("connect 3 ticked")
    t.key("enter")
    t.wait_exit()
    assert "connected to web-1 web-2 db-1" in t.text(), t.text()


def test_hidden_rows(sb):
    t = opened(sb, "pick_hide=yes")
    t.wait_for("shown 3")
    t.key("ctrl-x")
    t.wait_for("Hid web-1")
    t.wait_for("shown 2")
    assert sb.read("~/.config/acme/hidden") == "web-1\n"
    t.key("right")
    t.wait_for("ctrl-x unhide")
    t.wait(lambda t: "web-1" in t.cursor_line() and "web-2" not in t.text(), what="the hidden tab")
    t.key("ctrl-x")
    t.wait_for("Nothing hidden")
    t.key("ctrl-x", "left")   # the message is no row: nothing happens
    t.wait_for("shown 3")
    assert sb.read("~/.config/acme/hidden") == ""
    t.key("esc")
    t.wait_exit()


def test_a_sort_stays_through_a_key(sb):
    t = opened(sb, "pick_tick=yes")
    order = lambda t: [w for l in t.text().splitlines() for w in ("web-1", "web-2", "db-1") if w in l and "[" in l]
    t.key("alt-s")
    t.wait(lambda t: order(t)[:1] == ["db-1"], what="sorted by name")
    t.key("down", "ctrl-r")
    t.wait_for("✓ restart web-1")
    t.settle()
    assert order(t) == ["db-1", "web-1", "web-2"], t.text()
    t.key("esc")
    t.wait_exit()


def test_a_key_the_list_has_itself_is_refused(sb):
    t = Term([acme(sb, 'pick_hide=yes; pick_keys="enter: connect · ctrl-x: stop"')], sb.env)
    assert t.wait_exit() == 1
    assert "the list uses ctrl-x itself · give 'stop' another key" in t.text(), t.text()


def test_the_template_picker(sb):
    t = Term([REPO + "/docs/layer-template/bin/example-servers"], sb.env)
    t.wait_for("db-1")
    t.settle()
    t.key("ctrl-r")
    t.wait_for("✓ Restarted web-1")
    t.key("down", "enter")
    assert t.wait_exit() == 0
    assert "Connected to web-2" in t.text(), t.text()
