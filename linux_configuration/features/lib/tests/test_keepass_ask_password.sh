#!/usr/bin/env bash
# keepass_ask_password.sh: one dot per character in a terminal, never the character
# itself; backspace removes one; without a terminal it reads one line.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
[[ $(printf 'a b\nrest\n' | {
	./keepass_ask_password.sh 2>/dev/null
	cat
}) == $'a b\nrest' ]] || { echo "FAIL piped" && exit 1; }
if ./keepass_ask_password.sh </dev/null >/dev/null 2>&1; then echo "FAIL no input passed" && exit 1; fi
command -v systemd-ask-password >/dev/null || {
	echo "skip: no systemd-ask-password"
	exit 0
}
python3 - <<'PY'
import os, pty, select, time

pid, fd = pty.fork()
if pid == 0:
    os.environ.update(LC_ALL="C.UTF-8", TERM="xterm")
    os.execvp("bash", ["bash", "-c", 'p=$(./keepass_ask_password.sh "Vault") && [[ $p == "qżw" ]] && echo MATCH'])
screen, keys, end = b"", ["q", "ż", "x", "\x7f", "w", "\n"], time.time() + 20
while time.time() < end:
    if select.select([fd], [], [], 0.1)[0]:
        try:
            data = os.read(fd, 4096)
        except OSError:
            break
        if not data:
            break
        screen += data
    elif keys and b"Vault:" in screen:
        os.write(fd, keys.pop(0).encode())
os.waitpid(pid, 0)
text = screen.decode()
assert "MATCH" in text, text
# q ż x w; the x is erased again. Older systemd draws * for the dot.
assert text.count("•") + text.count("*") == 4, text
assert not set("qżwx") & set(text.split("Vault:")[1].replace("(press TAB for no echo)", "")), text
PY
echo "ok keepass_ask_password"
