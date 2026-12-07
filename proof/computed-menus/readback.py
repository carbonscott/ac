"""Read back what each program received and what the screen showed, with no
ac code at all: the throwaway CLI's log of each line it read; the files Vim,
Neovim and bash wrote; git's own view of the repository; the store's files;
the pane snapshots run.sh took; the times and process counts it noted. The
expected values come from parsing the sample ~/.ssh/config here, in Python,
from git, from the file system, or were written below before the take.
Prints a table; writes readback.json; exits 1 on any failure.
Run with: OUT_DIR=... python3 -I readback.py"""
import json, os, re, stat, subprocess, sys

H = os.environ["HOME"]
OUT = os.environ.get("OUT_DIR", os.path.join(H, ".."))
STORE = os.path.join(H, ".config", "ac", "lists")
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

def shot(name, raw=False):
    s = read(os.path.join(OUT, "shots", name + ".ansi"))
    return s if raw else re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", s)

def popup(name):
    """The rows of the fzf popup in a snapshot: [(mark, name, rest)]; the
    query line and the separator left out, and a preview pane cut off."""
    out = []
    for l in shot(name).splitlines():
        if "│" not in l:
            continue
        inner = l.split("│")[1].strip()
        if not inner or inner.startswith(">") or set(inner) <= set("─ "):
            continue
        toks = inner.lstrip("▌ ").split()
        mark = toks[0] if toks and toks[0] in ("▶", "≡") else ""
        if mark:
            toks = toks[1:]
        if toks:
            out.append((mark, toks[0], " ".join(toks[1:])))
    return out

# The sample ssh config, parsed here: hosts that are not patterns, with HostName.
hosts, note, pending = [], {}, []
for l in read(os.path.join(H, ".ssh", "config")).splitlines():
    w = l.split()
    if not w:
        continue
    k = w[0].lower()
    if k in ("host", "match"):
        pending = [h for h in w[1:] if k == "host" and not re.search(r"[*?!]", h)]
        hosts += pending
    elif k == "hostname":
        for h in pending:
            note[h] = w[1]
check("hosts in the sample config (parsed here)", "~/.ssh/config", ["build", "gpu-a", "gpu-b", "bastion", "scratch", "lab"], hosts)

# The popup in the Python CLI.
rs = popup("tool-ssh")
check("popup for ;;ssh: the hosts, in order", "snapshot tool-ssh", hosts, [r[1] for r in rs])
check("...each with its HostName as the note", "snapshot tool-ssh", [note.get(h, "") for h in hosts], [r[2] for r in rs])
check("...and no pattern or Match line", "snapshot tool-ssh", False, bool(re.search(r"dev-\?|Host \*|internal", shot("tool-ssh"))))
check("the CLI read, in order", "~/mytool.log",
      ["connect: gpu-b", "quick: build", "jump: lab", "env: staging", "wait: ;;hang", "hosts: ;;inventory"],
      read(os.path.join(H, "mytool.log")).splitlines())

# The ;; list: each menu marked ≡, each program ▶, by the store's own files.
d = os.path.join(STORE, "text-snippets")
kind = {}
for f in os.listdir(d):
    x = os.stat(os.path.join(d, f)).st_mode & stat.S_IXUSR
    kind[f.rsplit(".", 1)[0]] = "≡" if x and f.endswith(".menu") else "▶" if x else ""
marks = {r[1]: r[0] for r in popup("tool-list")}
check("the ;; list marks entries by their files: .menu with the run bit ≡, other runnable ▶",
      "snapshot tool-list; os.stat", {n: kind[n] for n in sorted(kind)}, {n: marks.get(n, "(not shown)") for n in sorted(kind)})
check("...picking ssh opened its hosts", "snapshot tool-list-open", hosts, [r[1] for r in popup("tool-list-open")])

# The slow menu: its time, its note, its choices and the colour chip.
times = dict((l.split()[0], float(l.split()[1])) for l in read(os.path.join(H, "times.txt")).splitlines())
took = times.get("deploys-end", 0) - times.get("deploys-start", 0)
check("deploys (sleep 3) took 3 s or more before its choices", "times.txt", ">= 3 s", "%.1f s" % took, ok=took >= 3)
sn = shot("tool-slow-note")
check("...meanwhile the note counted, with Esc and no b", "snapshot tool-slow-note", [True, False],
      ["deploys · 2 s · Esc stops it" in sn, "b background" in sn])
check("...then its three choices", "snapshot tool-slow-choices", ["staging", "production", "canary"], [r[1] for r in popup("tool-slow-choices")])
rgb = "48;2;%d;%d;%d" % tuple(int("d95f43"[i:i + 2], 16) for i in (0, 2, 4))
prod = [l for l in shot("tool-slow-choices", raw=True).splitlines() if "production" in l]
check("...production with its colour #d95f43 drawn as a chip", "snapshot tool-slow-choices (raw)", True, bool(prod) and rgb in prod[0])

# Stopping and failing.
left = dict(l.split() for l in read(os.path.join(H, "left.txt")).splitlines())
check("Esc stopped hang: the message", "snapshot tool-hang", True, "ac: stopped hang; nothing typed" in shot("tool-hang"))
for k, what in [("tool", "Esc in the note"), ("nvim", "Ctrl-C in Neovim"), ("acbash", "Ctrl-C in ac.bash")]:
    check("after %s: sleep 600 processes left" % what, "ps, during the take", "0", left.get(k, "(not noted)"))
check("~/inventory.txt is not there", "os.path", False, os.path.exists(os.path.join(H, "inventory.txt")))
check("...so inventory failed, and tmux said why", "snapshot tool-fail", True,
      "ac: inventory failed (exit 2): awk: fatal: cannot open file" in shot("tool-fail"))

# bash in tmux, with rules that name menus.
check("ssh g, after the rule: the hosts that start with g", "snapshot bash-ssh", ["gpu-a", "gpu-b"], [r[1] for r in popup("bash-ssh")])
check("...and bash ran the line with the pick", "~/picks.txt", "ssh gpu-a\n", read(os.path.join(H, "picks.txt")))
repo = os.path.join(H, "work", "apollo")
git = lambda *a: subprocess.run(["git", "-C", repo] + list(a), capture_output=True, text=True,
                                env=dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null")).stdout.split()
newest = git("for-each-ref", "--sort=-committerdate", "--format=%(refname:short)", "refs/heads")
check("git switch f: the branches that start with f, newest first (git's order)", "snapshot bash-git; git",
      [b for b in newest if b.startswith("f")], [r[1] for r in popup("bash-git")])
check("...and git switched to the pick", "git branch --show-current", ["feature/login"], git("branch", "--show-current"))
lists = sorted(n[:-4] if n.endswith(".tsv") else n for n in os.listdir(STORE) if n.startswith("t"))
check("ac ls t, after the example rule: the lists that start with t", "snapshot bash-lists; os.listdir", lists, [r[1] for r in popup("bash-lists")])
nth = sum(1 for l in read(os.path.join(STORE, "themes.tsv")).splitlines() if l and not l.startswith("#"))
check("...themes' note, its count of words", "snapshot bash-lists; themes.tsv", "%d words" % nth,
      dict((r[1], r[2]) for r in popup("bash-lists")).get("themes"))
ls = dict((l.split()[0], l.split()[1]) for l in read(os.path.join(H, "ls.txt")).splitlines()[1:] if l.split())
check("ac ls text-snippets: KIND menu exactly for the .menu files", "~/ls.txt; os.stat",
      sorted(n for n, k in kind.items() if k == "≡"), sorted(n for n, k in ls.items() if k == "menu"))

# The editors and ac.bash: the files they saved.
check("Vim 9.1 saved", "~/work/apollo/NOTES.md", "Build box: build\nGPU: gpu-a\nBranch: feature/login\nEnv: staging\n",
      read(os.path.join(repo, "NOTES.md")))
check("Neovim 0.9 saved", "~/work/apollo/hosts.txt", "GPU: gpu-b\nWait: ;;hang kept\n", read(os.path.join(repo, "hosts.txt")))
check("ac.bash: picks went into the line", "~/acbash.txt", "bastion\nstaging\n", read(os.path.join(H, "acbash.txt")))
check("ac.bash: after Ctrl-C the line was still there", "~/acbash-kept.txt", ";;hang\n", read(os.path.join(H, "acbash-kept.txt")))

w = min(60, max(len(r["what"]) for r in rows))
for r in rows:
    v = r["measured"] if isinstance(r["measured"], str) else json.dumps(r["measured"], ensure_ascii=False)
    print("%-4s  %-*s  %s" % ("PASS" if r["ok"] else "FAIL", w, r["what"][:60], v.replace("\n", "\\n")[:34]))
print("%d of %d PASS" % (sum(r["ok"] for r in rows), len(rows)))
with open(os.path.join(os.environ.get("PROOF_OUT", H), "readback.json"), "w") as f:
    json.dump(rows, f, indent=1, ensure_ascii=False)
sys.exit(0 if all(r["ok"] for r in rows) else 1)
