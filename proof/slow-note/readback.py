"""Read back what each program received, with no ac code at all: the
throwaway CLI's log of each line it read, the files Vim, Neovim and bash
wrote, the timings and process counts run.sh noted during the take, and the
limit's message. The expected values were written below before the take, or
come from Python's own statistics module. Prints a table; writes
readback.json; exits 1 on any failure. Run with: python3 -I readback.py"""
import json, os, statistics, sys

H = os.environ["HOME"]
rows = []

def check(what, tool, expected, measured, ok=None):
    rows.append({"what": what, "tool": tool, "expected": expected, "measured": measured,
                 "ok": expected == measured if ok is None else ok})

def read(path):
    try:
        with open(os.path.join(H, path), newline="") as f:
            return f.read()
    except OSError as e:
        return "(missing: %s)" % e.strerror

nums = [3.0, 1.0, 2.0]
stats = "n=%d mean=%.2f sd=%.2f" % (len(nums), statistics.mean(nums), statistics.stdev(nums))
times = {}
for l in read("times.txt").splitlines():
    k, v = l.split()
    times[k] = float(v)
took = lambda a: times.get(a + "-end", 0) - times.get(a + "-start", 0)
left = dict(l.split() for l in read("left.txt").splitlines())

# The throwaway CLI: every line it read, in order.
check("the CLI read, in order", "~/mytool.log",
      ["summary: " + stats, "again: " + stats, "wait: ;;slow", "status: report: 3 builds green",
       "pasted: report: 3 builds green", "stop: ;;slow"],
      read("mytool.log").splitlines())
check("the cold uv run finished, with no limit", "times.txt", "finished", "finished in %.1f s" % took("cold"),
      ok=took("cold") > 0)
check("the warm run showed no note: under 1 s", "times.txt", "< 1 s", "%.2f s" % took("warm"), ok=0 < took("warm") < 1)
check("report ran 8 s in the background, past the old 5 s limit", "times.txt", "8 s or more", "%.1f s" % took("report"),
      ok=took("report") >= 8)

# Stops leave nothing running.
for k, what in [("esc", "Esc in the note"), ("alt", "Alt-/ again"), ("vim", "Ctrl-C in Vim"),
                ("nvim", "Ctrl-C in Neovim"), ("bash", "Ctrl-C in ac.bash"), ("limit", "the 2 s limit")]:
    check("after %s: sleep 600 processes left" % what, "ps, during the take", "0", left.get(k, "(not noted)"))

# The editors and bash: the files they saved.
check("Vim 9.1 saved", "~/work/NOTES.md", "Nap: rested 3 s\nLong: ;;slow kept\n", read("work/NOTES.md"))
check("Neovim 0.9 saved", "~/work/stamp.txt", "Nap: rested 3 s\nLong: ;;slow kept\n", read("work/stamp.txt"))
check("ac.bash: the output went into the line", "~/bash-nap.txt", "rested 3 s\n", read("bash-nap.txt"))
check("ac.bash: after Ctrl-C the line was still there", "~/bash-kept.txt", ";;slow\n", read("bash-kept.txt"))
check("AC_RUN_TIMEOUT=2 still stops a program", "~/limit.txt", "ac: slow timed out after 2 s\n", read("limit.txt"))

w = max(len(r["what"]) for r in rows)
for r in rows:
    v = r["measured"] if isinstance(r["measured"], str) else json.dumps(r["measured"])
    print("%-4s  %-*s  %s" % ("PASS" if r["ok"] else "FAIL", w, r["what"], v.replace("\n", "\\n")[:40]))
print("%d of %d PASS" % (sum(r["ok"] for r in rows), len(rows)))
with open(os.path.join(os.environ.get("PROOF_OUT", H), "readback.json"), "w") as f:
    json.dump(rows, f, indent=1)
sys.exit(0 if all(r["ok"] for r in rows) else 1)
