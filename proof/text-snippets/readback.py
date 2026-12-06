"""Read back what each program received, with no ac code at all: the files
bash, Vim and Neovim wrote, the throwaway CLI's log, Claude Code's own
transcript, and the store's files. The expected values are the snippet files
themselves, or were written below before the run. Prints a table; writes
readback.json; exits 1 on any failure. Run with: python3 -I readback.py"""
import glob, json, os, re, sys, time

H = os.environ["HOME"]
STORE = os.path.join(H, ".config", "ac")
SNIP = os.path.join(STORE, "lists", "text-snippets")
rows = []

def check(what, tool, expected, measured):
    rows.append({"what": what, "tool": tool, "expected": expected,
                 "measured": measured, "ok": expected == measured})

def read(path):
    try:
        with open(path, newline="") as f:
            return f.read()
    except OSError as e:
        return "(missing: %s)" % e.strerror

lorem = read(os.path.join(SNIP, "lorem.txt"))
standup = read(os.path.join(SNIP, "standup.txt"))
joined = " ".join(l.strip() for l in lorem.splitlines() if l.strip())

# the store: files, as ls sees them
check("text-snippets entries", "os.listdir", ["bash-script.txt", "date-stamp.txt", "echo-back.txt", "lorem.txt", "standup.txt"],
      sorted(os.listdir(SNIP)))
check("the trigger rule", "rules file", True, "text-snippets:trigger ;;" in [" ".join(l.split()) for l in read(os.path.join(STORE, "rules")).splitlines()])
check("ac edit saved what was typed in Vim", "standup.txt", "Standup notes\n\nYesterday: \nToday: \nBlocked on: \n", standup)
check("ac add < file stored the file as is", "echo-back.txt", read(os.path.join(H, "echo-back.txt")), read(os.path.join(SNIP, "echo-back.txt")))

# the throwaway CLI: every line it read, in order
check("mytool read, in order", "~/mytool.log",
      [joined, "when: date '+%Y-%m-%d %H:%M:%S %Z'", "theme merino", "theme merino-dark"],
      read(os.path.join(H, "mytool.log")).splitlines())

# bash, in tmux and outside it, and the editors: the files they wrote
check("bash 5.2 in tmux wrote the pasted text", "~/bash-got.txt", lorem, read(os.path.join(H, "bash-got.txt")))
check("bash outside tmux wrote the text", "~/outside-got.txt", standup, read(os.path.join(H, "outside-got.txt")))
check("Vim 9.1 saved", "~/notes.md", "# Notes\n\n" + lorem, read(os.path.join(H, "notes.md")))
check("Neovim 0.9 saved", "~/script.sh", "date '+%Y-%m-%d %H:%M:%S %Z'\n", read(os.path.join(H, "script.sh")))

# Claude Code: the message it recorded in its own transcript, in the newest
# session that ran in this take's folder. It keeps a paste inside its own
# <pasted_content> tags; the text inside them is what was pasted.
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
m = re.search(r"<pasted_content[^>]*>\n(.*)\n</pasted_content", sent or "", re.S)
check("Claude Code recorded the whole prompt", "its transcript, inside <pasted_content>", read(os.path.join(H, "echo-back.txt")).rstrip("\n"),
      m.group(1) if m else (sent or "(none found)"))
check("Claude's reply ends with the last line", "its transcript (.jsonl)", True, "Its last word is zephyr." in reply)

w = max(len(r["what"]) for r in rows)
for r in rows:
    m = r["measured"] if isinstance(r["measured"], str) else json.dumps(r["measured"])
    print("%-4s  %-*s  %s" % ("PASS" if r["ok"] else "FAIL", w, r["what"], m.replace("\n", "\\n")[:52]))
print("%d of %d PASS" % (sum(r["ok"] for r in rows), len(rows)))
with open(os.path.join(os.environ.get("PROOF_OUT", H), "readback.json"), "w") as f:
    json.dump(rows, f, indent=1)
sys.exit(0 if all(r["ok"] for r in rows) else 1)
