"""Read back what each program received, with no ac code at all: the store's
files and their modes, the throwaway CLI's log, the files bash, Vim and
Neovim wrote, and Claude Code's own transcript. The expected values come
from git itself, from Python's arithmetic, or were written below before the
take. Prints a table; writes readback.json; exits 1 on any failure.
Run with: python3 -I readback.py (RUN_LEFT: sleeps left after the timeout)."""
import glob, json, os, re, stat, subprocess, sys, time

H = os.environ["HOME"]
SNIP = os.path.join(H, ".config", "ac", "lists", "text-snippets")
REPO = os.path.join(H, "work", "apollo")
rows = []

def check(what, tool, expected, measured, ok=None):
    rows.append({"what": what, "tool": tool, "expected": expected, "measured": measured,
                 "ok": expected == measured if ok is None else ok})

def read(path):
    try:
        with open(path, newline="") as f:
            return f.read()
    except OSError as e:
        return "(missing: %s)" % e.strerror

gitlog = subprocess.run(["git", "-C", REPO, "log", "--oneline", "-3"], capture_output=True, text=True).stdout
branch = subprocess.run(["git", "-C", REPO, "branch", "--show-current"], capture_output=True, text=True).stdout.strip()
joined = " ".join(gitlog.split("\n")).strip()

# The store: which entries are programs, by the file's own mode bits.
modes = {f: bool(os.stat(os.path.join(SNIP, f)).st_mode & stat.S_IXUSR) for f in sorted(os.listdir(SNIP))}
check("programs in text-snippets (the x bit)", "os.stat",
      ["branch.txt", "calc.txt", "log.txt", "now.sh", "slow.txt", "ts.txt", "uuid.txt", "where.txt"],
      [f for f, x in modes.items() if x])
check("text entries (no x bit)", "os.stat", ["bash-script.txt", "date-stamp.txt", "lorem.txt"],
      [f for f, x in modes.items() if not x])
check("ac edit --run saved what was typed in Vim", "uuid.txt", "# a new random id\nuuidgen | tr A-Z a-z\n", read(os.path.join(SNIP, "uuid.txt")))

# The throwaway CLI: every line it read, in order. 17*23 is Python's own sum.
check("the CLI read, in order", "~/mytool.log",
      ["total: %d" % (17 * 23), branch, "notes: " + joined, "when: 2026-12-06 23:33:20 UTC"],
      read(os.path.join(H, "mytool.log")).splitlines())
check("the timed-out program left nothing running", "ps, during the take", "0", os.environ.get("RUN_LEFT", "(not given)"))

# bash in tmux: through the popup, then with ac.bash sourced.
check("popup: the pane's folder, not its export", "~/where-popup.txt", "no PROJECT in ~/work/apollo\n", read(os.path.join(H, "where-popup.txt")))
check("ac.bash: the shell's folder and its export", "~/where-shell.txt", "apollo-prod in ~/work/apollo\n", read(os.path.join(H, "where-shell.txt")))
m = re.match(r"this shell: (\d+), the pane's @ac-bash: (\d+)\n", read(os.path.join(H, "handoff-pid.txt")))
check("ac.bash stored this shell's PID in @ac-bash", "~/handoff-pid.txt", True, bool(m) and m.group(1) == m.group(2))
check("ac.bash: ;;log's lines, pasted in the line", "~/bash-log.txt", gitlog, read(os.path.join(H, "bash-log.txt")))

# The editors: the files they saved.
check("Vim 9.1 saved", "~/work/apollo/NOTES.md",
      "Release notes for %s\n\n%sTagged at 2026-12-06 23:33:20 UTC\n" % (branch, gitlog), read(os.path.join(REPO, "NOTES.md")))
stamp = read(os.path.join(REPO, "stamp.txt"))
m = re.fullmatch(r"Built (\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) UTC\nid: ([0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12})\n", stamp)
when = time.mktime(time.strptime(m.group(1), "%Y-%m-%d %H:%M:%S")) - time.timezone if m else 0
check("Neovim 0.9 saved the time of the take and a new UUID", "~/work/apollo/stamp.txt", "Built <within the last hour> UTC, id: <UUID v4>",
      stamp, ok=bool(m) and 0 <= time.time() - when < 3600)

# bash outside tmux.
check("ac.bash outside tmux: ;;calc:6*7", "~/outside.txt", "%d\n" % (6 * 7), read(os.path.join(H, "outside.txt")))

# Claude Code: the message in its own transcript, in the newest session that
# ran in the demo repo. It keeps a paste inside <pasted_content> tags.
want_cwd, sent, reply = os.environ.get("CLAUDE_CWD", ""), None, ""
for path in sorted(glob.glob(os.path.join(os.environ.get("CLAUDE_DIR", ""), "*", "*.jsonl")), key=os.path.getmtime, reverse=True):
    if sent is not None or os.path.getmtime(path) < time.time() - 3600:
        break
    for l in open(path):
        try:
            e = json.loads(l)
        except ValueError:
            continue
        if e.get("cwd") != want_cwd or not isinstance(e.get("message"), dict):
            continue
        c = e["message"].get("content")
        text = c if isinstance(c, str) else "".join(x.get("text", "") for x in c or [] if isinstance(x, dict))
        if e.get("type") == "user" and text and sent is None:
            sent = text
        elif e.get("type") == "assistant":
            reply += text
# A long paste is kept inside <pasted_content> tags; a short one, as here, inline.
m = re.search(r"<pasted_content[^>]*>\n(.*)\n</pasted_content", sent or "", re.S)
got = m.group(1) if m else (sent or "(none found)")
check("Claude Code's message holds the 3 commits, line for line", "its transcript (.jsonl)", gitlog.rstrip("\n"), got,
      ok=got.endswith(gitlog.rstrip("\n")))
check("Claude's reply", "its transcript (.jsonl)", "3", reply.strip())

w = max(len(r["what"]) for r in rows)
for r in rows:
    v = r["measured"] if isinstance(r["measured"], str) else json.dumps(r["measured"])
    print("%-4s  %-*s  %s" % ("PASS" if r["ok"] else "FAIL", w, r["what"], v.replace("\n", "\\n")[:48]))
print("%d of %d PASS" % (sum(r["ok"] for r in rows), len(rows)))
with open(os.path.join(os.environ.get("PROOF_OUT", H), "readback.json"), "w") as f:
    json.dump(rows, f, indent=1)
sys.exit(0 if all(r["ok"] for r in rows) else 1)
