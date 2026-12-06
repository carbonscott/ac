"""Read back what each program received, with no ac code at all: bash's own
history file, the throwaway CLI's log, the files Vim and Neovim saved, the
store's TSV, tmux.conf and the installer's links. The expected values below
were written before the run. Prints a table; writes readback.json; exits 1
on any failure. Run with: python3 -I readback.py"""
import ast, csv, json, os, sys

H = os.environ["HOME"]
REPO = os.path.realpath(os.path.join(H, "codes", "ac"))
rows = []

def check(what, tool, expected, measured):
    rows.append({"what": what, "tool": tool, "expected": expected,
                 "measured": measured, "ok": expected == measured})

def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError as e:
        return "(missing: %s)" % e.strerror

# bash: the lines bash itself saved to its history
hist = [l for l in read(H + "/.bash_history").splitlines() if l and not l.startswith("#")]
for line in ["export TERM_THEME=harbour-night", 'export BG_COLOR="light"',
             "export TERM_THEME=silver-point-light"]:
    check("bash ran: " + line, "~/.bash_history", "present", "present" if line in hist else "absent")

# the throwaway CLI: every non-empty line it received, in order
got = []
for l in read(H + "/mytool.log").splitlines():
    parts = l.split("\t")
    if len(parts) == 3:
        text = ast.literal_eval(parts[2])
        if text:
            got.append(text)
check("mytool received, in order", "~/mytool.log",
      ["theme coastal-linen", "theme sonoran-dusk", "hello", "theme ",
       "theme nocturne-rose", "theme merino-light"], got)

# the editors: the files they saved
check("Neovim saved", "cat ~/demo-nvim.sh",
      "export TERM_THEME=merino-light\nexport BG_COLOR=light\n", read(H + "/demo-nvim.sh"))
check("Vim saved", "cat ~/demo-vim.sh",
      "export TERM_THEME=silver-point-light\n", read(H + "/demo-vim.sh"))

# the store, as plain TSV
themes = os.path.join(H, ".config", "ac", "lists", "themes.tsv")
with open(themes) as f:
    words = [r for r in csv.reader(f, delimiter="\t") if r and not r[0].startswith("#")]
check("store row added by ac add", "csv, themes.tsv",
      ["harbour-night", "#225588", "dark, mine"],
      next((r for r in words if r[0] == "harbour-night"), None))
check("store word count", "csv, themes.tsv", 45, len(words))

# what the installer did
conf = read(H + "/.tmux.conf").splitlines()
check("tmux.conf run-shell lines for ac.tmux", "~/.tmux.conf", 1,
      sum(1 for l in conf if l.startswith("run-shell") and "ac.tmux" in l))
for path, target in [(H + "/.local/bin/ac", "bin/ac"), (H + "/.local/bin/ac-popup", "bin/ac-popup"),
                     (H + "/.local/share/nvim/site/pack/ac/start/ac", ""), (H + "/.vim/pack/ac/start/ac", "")]:
    real = os.path.realpath(path) if os.path.islink(path) else "(not a link)"
    if real == REPO or real.startswith(REPO + "/"):
        real = ("repo/" + os.path.relpath(real, REPO)).replace("/.", "")
    check("link " + path.replace(H, "~"), "os.path.realpath", ("repo/" + target).rstrip("/"), real)

w = max(len(r["what"]) for r in rows)
for r in rows:
    m = r["measured"] if isinstance(r["measured"], str) else json.dumps(r["measured"])
    print("%-4s  %-*s  %s" % ("PASS" if r["ok"] else "FAIL", w, r["what"], m.replace("\n", "\\n")[:60]))
print("%d of %d PASS" % (sum(r["ok"] for r in rows), len(rows)))
with open(os.path.join(os.environ.get("PROOF_OUT", H), "readback.json"), "w") as f:
    json.dump(rows, f, indent=1)
sys.exit(0 if all(r["ok"] for r in rows) else 1)
