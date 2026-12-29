"""uk shell: the shell terminals open in, by name and in the picker, and shell/init.sh switching to
it as a terminal starts (and only then)."""
import os
import subprocess

from fixture import REPO
from term import Term

PICK = "~/.config/unikit/shell"
# says which shell it is once it's up; the marker is split so the typed line can't match it
WHO = 'echo "is"":${ZSH_VERSION:+zsh}${BASH_VERSION:+bash}:"\r'


def setup(sb, login="/bin/bash"):
    sb.fake("getent", f'echo "me:x:1000:1000::$HOME:{login}"')
    for rc in ("bash", "zsh"):
        sb.write(f"~/.{rc}rc", f'. "{REPO}/shell/init.sh"\n')


def run(sb, *args):
    p = subprocess.run([REPO + "/bin/uk", "shell", *args], env=sb.env, cwd=sb.home, capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, timeout=60)
    return p.returncode, p.stdout + p.stderr


def type_in(t, text):
    t.settle()
    os.write(t.fd, text.encode())


def opens(sb, *argv, typed=()):
    """What a terminal that starts argv ends up in, after typing each of typed."""
    t = Term(list(argv), sb.env, cols=100, rows=24, cwd=sb.home)
    for line in (*typed, None):
        type_in(t, WHO)
        t.wait_for("is:")
        if line:
            type_in(t, "clear\r" + line + "\r")
            t.wait(lambda t: "is:" not in t.text(), what="a clear screen")
    out = t.line_with("is:")
    t.close()
    return out.split("is:")[1].split(":")[0]


def test_by_name(sb):
    setup(sb)
    assert run(sb) == (0, "bash\n")
    code, out = run(sb, "zsh")
    assert code == 0 and sb.read(PICK) == "zsh\n" and run(sb) == (0, "zsh\n"), out
    assert "already" in run(sb, "zsh")[1]
    code, out = run(sb, "fish")
    assert code != 0 and "isn't one of" in out and sb.read(PICK) == "zsh\n", out


def test_nothing_changes_when_a_shell_does_not_load_unikit(sb):
    setup(sb)
    sb.write("~/.bashrc", "# mine\n")   # the login shell: it couldn't switch
    code, out = run(sb, "zsh")
    assert code != 0 and "tk install bash" in out and sb.read(PICK) is None, out


def test_the_picker_switches(sb):
    setup(sb)
    t = Term([REPO + "/bin/uk", "shell"], sb.env, cols=110, rows=24, cwd=sb.home)
    t.wait_for("yours now")
    assert "bash" in t.line_with("yours now"), t.text()
    t.key("down" if "zsh" not in t.cursor_line() else "up")
    t.wait(lambda t: "zsh" in t.cursor_line(), what="the cursor on zsh")
    t.key("enter")
    assert t.wait_exit() == 0 and sb.read(PICK) == "zsh\n"


def test_a_new_terminal_opens_in_it(sb):
    setup(sb)
    assert opens(sb, "bash", "-i") == "bash"
    sb.write(PICK, "zsh\n")
    assert opens(sb, "bash", "-i") == "zsh"
    sb.write(PICK, "bash\n")
    assert opens(sb, "zsh", "-i") == "bash"
    sb.write(PICK, "nosuch\n")
    assert opens(sb, "bash", "-i") == "bash"


def test_a_typed_shell_and_a_command_stay(sb):
    setup(sb)
    sb.write(PICK, "zsh\n")
    assert opens(sb, "bash", "-i", typed=["bash"]) == "bash"
    t = Term(["bash", "-ic", 'echo "ran in ${BASH_VERSION:+bash}"; sleep 1'], sb.env, cols=100, rows=24, cwd=sb.home)
    t.wait_for("ran in bash")
    t.close()


def test_kitty_sets_up_the_shell_switched_to(sb):
    """kitty's shell integration (the tab's name) comes along, as kitty starts each shell."""
    setup(sb)
    kitty = sb.root + "/kitty"
    sb.write(kitty + "/shell-integration/bash/kitty.bash", 'echo "kitty in ${BASH_VERSION:+bash}"; unset KITTY_SHELL_INTEGRATION\n')
    sb.write(kitty + "/shell-integration/zsh/kitty-integration", 'echo "kitty in ${ZSH_VERSION:+zsh}"\n')
    sb.env.update(KITTY_INSTALLATION_DIR=kitty, KITTY_SHELL_INTEGRATION="enabled")
    for pick, start in (("bash", "zsh"), ("zsh", "bash")):
        sb.write(PICK, pick + "\n")
        t = Term([start, "-i"], sb.env, cols=100, rows=24, cwd=sb.home)
        t.wait_for("kitty in " + pick)
        t.close()
