"""The editor new terminals open files in: uk editor <name>, uk editor's picker, and what
shell/init.sh sets from it (EDITOR, VISUAL)."""
import subprocess

from fixture import REPO
from term import Term


def run(sb, *args):
    p = subprocess.run([REPO + "/bin/uk", "editor", *args], env=sb.env, cwd=sb.home, capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, timeout=60)
    return p.returncode, p.stdout + p.stderr


def shell_editor(sb):
    p = subprocess.run(["bash", "-c", f'. "{REPO}/shell/init.sh"; echo "$EDITOR $VISUAL"'], env=sb.env,
                       cwd=sb.home, capture_output=True, text=True, timeout=60)
    return p.stdout.strip().splitlines()[-1] if p.stdout.strip() else ""


def test_by_name_then_a_new_shell_has_it(sb):
    code, out = run(sb)
    assert code == 0 and "none picked" in out, out
    code, out = run(sb, "vim")
    assert code == 0 and "✓ vim" in out, out
    assert sb.read("~/.config/unikit/editor").strip() == "vim"
    assert shell_editor(sb) == "vim vim"
    code, out = run(sb, "vim")
    assert code == 0 and "already" in out, out
    code, out = run(sb, "emacs")
    assert code != 0 and "isn't one of" in out, out
    assert sb.read("~/.config/unikit/editor").strip() == "vim"


def test_the_picker_marks_yours_and_enter_switches(sb):
    sb.write("~/.config/unikit/editor", "nano\n")
    t = Term([REPO + "/bin/uk", "editor"], sb.env, cols=100, rows=20, cwd=sb.home)
    t.wait_for("yours now")
    assert "nano" in t.line_with("yours now"), t.text()
    t.key("down" if "vim" not in t.cursor_line() else "up")
    t.wait(lambda t: "vim" in t.cursor_line(), what="the cursor on vim")
    t.key("enter")
    assert t.wait_exit() == 0
    assert sb.read("~/.config/unikit/editor").strip() == "vim"
    assert shell_editor(sb) == "vim vim"


def test_an_open_shell_follows_at_its_next_prompt(sb):
    sb.write("~/.config/unikit/editor", "nano\n")
    script = (f'. "{REPO}/shell/init.sh"; echo "$EDITOR"; {REPO}/bin/uk editor vim >/dev/null 2>&1; '
              'eval "$PROMPT_COMMAND" >/dev/null; echo "$EDITOR $VISUAL"')
    p = subprocess.run(["bash", "-c", script], env=sb.env, cwd=sb.home, capture_output=True, text=True, timeout=60)
    assert p.stdout.split("\n")[-3:-1] == ["nano", "vim vim"], p.stdout + p.stderr
