#!/usr/bin/env python3
"""Draw the annotated screenshots for the slow-note proof.

    uv run --with playwright python shots.py RUN_DIR

The renderer is the first proof's (proof/end-to-end/shots.py); this file
gives it the shots of this take. A box is found by searching the captured
text, as there; a box can also stop before a column marked by `until`."""
import importlib.util, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("e2e_shots", os.path.join(HERE, "..", "end-to-end", "shots.py"))
R = importlib.util.module_from_spec(spec)
spec.loader.exec_module(R)                 # reads RUN from sys.argv[1]
RUN = sys.argv[1]
rb = json.load(open(os.path.join(RUN, "readback.json")))
n_ok, n_rb = sum(r["ok"] for r in rb), len(rb)

plain_locate = R.locate
def locate(b, text, sid):
    r0, r1, c0, c1 = plain_locate(b, text, sid)
    if b.get("until"):                   # the widest row, up to the column of `until`
        stop = text[r0].index(b["until"], c0 + 1)
        c1 = max(c0 + len(text[r][c0:stop].rstrip()) - 1 for r in range(r0, r1 + 1))
    return r0, r1, c0, c1
R.locate = locate

TOOL, VIM = "tmux, a throwaway Python CLI", "tmux, Vim 9.1"
R.SHOTS = [
    dict(id="versions", where="the recorder's shell",
         title="Where and what: the host, the time, the commit under test, the tools",
         boxes=[dict(find="2026-12-07 03:04:28 UTC", to="exedev", tag="host, user, time",
                     text="The take ran on indigo-galaxy as exedev, starting 03:04:28 UTC on 7 December 2026."),
                dict(find="ac at 6a04b39", tag="the commit",
                     text="The ac repository at commit 6a04b39: the change and this proof's driver and read-back."),
                dict(find="tmux 3.4", to="uv 0.11.28", tag="versions",
                     text="tmux 3.4, fzf 0.74.2, Neovim 0.9.5, Vim 9.1, bash 5.2 and uv 0.11.28.")]),
    dict(id="store", where="the recorder's shell",
         title="Four programs, and an empty uv cache, so the uv script must install pandas first",
         boxes=[dict(find="stats        run", tag="a uv script",
                     text="stats is a uv script that needs pandas. Its note skips the script's /// block (a fix found in take 1)."),
                dict(find="report       run", to="slow         run", tag="8 s, never",
                     text="report takes 8 s; slow never ends; nap, above, takes 3 s."),
                dict(find="uv cache: ", tag="0 files",
                     text="The take's uv cache is empty: the first run of stats has to download and install pandas.")]),
    dict(id="tool-cold-note", where=TOOL,
         title="A cold uv run: after 1 s a note under the word counts, with the keys that stop it",
         boxes=[dict(find="mytool> summary: ;;stats:3,1,2", tag="typed",
                     text="Typed summary: ;;stats:3,1,2 and pressed Alt-/: one match, a program, so ac ran it."),
                dict(find="stats · 2 s", tag="the note",
                     text="Still running after 1 s: a one-row note under the word counts its seconds. It takes the keys: Esc stops the program, b sends it to the background.")]),
    dict(id="tool-cold-done", where=TOOL,
         title="No time limit: the cold run took 5.6 s, past the old 5 s limit, and its output landed",
         boxes=[dict(find="mytool> summary: n=3 mean=2.00 sd=1.00", tag="pandas' answer",
                     text="pandas installed and ran: n=3 mean=2.00 sd=1.00 replaced ;;stats:3,1,2. The read-back checks it with Python's statistics module."),
                dict(find="[demo]", span=True, tag="the note is gone",
                     text="The note closed when the program ended. 5.6 s from Alt-/ to output, by the take's clock.")]),
    dict(id="tool-warm", where=TOOL,
         title="Warm, the same program takes 0.7 s, and no note opens",
         boxes=[dict(find="mytool> again: n=3 mean=2.00 sd=1.00", tag="0.7 s, no note",
                     text="again: ;;stats:3,1,2 with pandas installed: under the 1 s threshold, so the output went in with no note.")]),
    dict(id="tool-slow-note", where=TOOL,
         title="A program that never ends: the note counts, and nothing stops it but you",
         boxes=[dict(find="mytool> wait: ;;slow", tag="typed",
                     text="wait: ;;slow, Alt-/: slow runs sleep 600."),
                dict(find="slow · 2 s", tag="counting",
                     text="No limit is set, so it would run on; Esc is about to be pressed.")]),
    dict(id="tool-esc", where=TOOL,
         title="Esc stopped it: nothing typed, and the word stays",
         boxes=[dict(find="mytool> wait: ;;slow", tag="the word stays",
                     text="Nothing was typed; ;;slow is still there. Enter then sent it as typed, and the CLI logged it."),
                dict(find="ac: stopped slow; nothing typed", tag="tmux's message",
                     text="tmux says so. 1.3 s later no sleep 600 process was left: the program's group was stopped.")]),
    dict(id="tool-bg", where=TOOL,
         title="b: the note closes, the keys come back, and the status line counts",
         boxes=[dict(find="mytool> status: ;;report", tag="report runs",
                     text="status: ;;report, Alt-/, then b in the note: report (8 s) runs on in the background."),
                dict(find="ac: report in the background", tag="the count",
                     text="The status line counts its seconds, and says Alt-/ in this pane stops it.")]),
    dict(id="other-window", where="tmux, the other window",
         title="Meanwhile the keys are free: typing in another window",
         boxes=[dict(find="echo \"typing in another window", to="typing in another window while report runs", tag="typed elsewhere",
                     text="prefix n to window 1, and a command typed and run there while report is still running."),
                dict(find="ac: report in the background · 5 s", tag="still counting",
                     text="The status line counts on, whichever window is shown.")]),
    dict(id="tool-bg-done", where=TOOL,
         title="When it ended, the line was as it was, so its output was typed in place",
         boxes=[dict(find="mytool> status: report: 3 builds green", tag="typed",
                     text="Back in window 0: report's output replaced ;;report after 8.4 s, by the take's clock."),
                dict(find="ac: report finished", tag="finished",
                     text="tmux says it finished, as the person may have been elsewhere.")]),
    dict(id="tool-buffer", where=TOOL,
         title="b, then typing on the line: nothing is typed; the output waits in the paste buffer",
         boxes=[dict(find="mytool> draft: ;;report (later)", tag="the line changed",
                     text="draft: ;;report, b, then (later) typed on the same line while report ran."),
                dict(find="ac: report finished; the line changed", tag="paste buffer",
                     text="So ac typed nothing into the changed line, and put the output in tmux's paste buffer.")]),
    dict(id="tool-pasted", where=TOOL,
         title="prefix ] pastes it",
         boxes=[dict(find="mytool> pasted: report: 3 builds green", tag="pasted",
                     text="The line cleared, pasted: typed, then prefix ]: report's output, which the CLI then read.")]),
    dict(id="tool-alt", where=TOOL,
         title="Alt-/ again in that pane stops a program in the background",
         boxes=[dict(find="mytool> stop: ;;slow", tag="the word stays",
                     text="stop: ;;slow, b, and 1.5 s later Alt-/ again in this pane."),
                dict(find="ac: stopped slow; nothing typed", tag="stopped",
                     text="The program was stopped; no sleep 600 was left.")]),
    dict(id="vim-note", where=VIM,
         title="Vim 9.1: the message line counts while the program runs",
         boxes=[dict(find="Nap: ;;nap", tag="typed",
                     text="Nap: ;;nap in Insert mode, then Alt-/: nap takes 3 s."),
                dict(find="ac: nap · 1 s · Ctrl-C stops it", tag="the count",
                     text="Vim runs it as a job and counts on the message line, in place of -- INSERT --.")]),
    dict(id="vim-stop", where=VIM,
         title="Ctrl-C stops it; the word stays, and so does Insert mode",
         boxes=[dict(find="Nap: rested 3 s", tag="nap's output",
                     text="nap's output, put in when it ended."),
                dict(find="Long: ;;slow", tag="the word stays",
                     text="Long: ;;slow, Alt-/, Ctrl-C at 2 s: nothing put in."),
                dict(find="ac: stopped slow; nothing typed", tag="Vim's message",
                     text="Vim says so. Typing went on in Insert mode; the saved file reads Long: ;;slow kept.")]),
    dict(id="nvim-note", where="tmux, Neovim 0.9",
         title="Neovim 0.9: the same count",
         boxes=[dict(find="ac: slow · 2 s · Ctrl-C stops it", tag="the count",
                     text="Long: ;;slow in Neovim: the message line counts.")]),
    dict(id="nvim-stop", where="tmux, Neovim 0.9",
         title="Neovim: Ctrl-C stops it, and Insert mode stays",
         boxes=[dict(find="Long: ;;slow", tag="the word stays",
                     text="Nothing put in. Neovim's Ctrl-C would also have left Insert mode; the plugin reads it first."),
                dict(find="ac: stopped slow; nothing typed", tag="the message",
                     text="Neovim says so; the saved file reads Long: ;;slow kept.")]),
    dict(id="bash-note", where="tmux, bash 5.2 with ac.bash",
         title="bash with ac.bash: the line, then the count",
         boxes=[dict(find="source ~/codes/ac/shell/ac.bash", span=True, tag="ac.bash",
                     text="This shell sourced ac.bash, so it takes Alt-/ itself."),
                dict(find="echo ';;nap  ", from_match=True, tag="the line, the count",
                     text="bash clears its line while a key binding runs; ac.bash shows the line, then counts.")]),
    dict(id="bash-stop", where="tmux, bash 5.2 with ac.bash",
         title="Ctrl-C stops it, and bash keeps the line",
         boxes=[dict(find="echo 'rested 3 s' > ~/bash-nap.txt", tag="nap's output",
                     text="nap's output went into the line; the redirect was typed after it."),
                dict(find="ac: stopped slow; nothing typed", tag="Ctrl-C",
                     text="Ctrl-C reached ac.bash, not bash, which would have dropped the line: the terminal's signal keys were off meanwhile."),
                dict(find="echo ';;slow' > ~/bash-kept.txt", tag="the line kept",
                     text="The line was still there, and could be finished and run.")]),
    dict(id="limit", where="tmux, bash",
         title="A limit is still a setting: AC_RUN_TIMEOUT=2",
         boxes=[dict(find="AC_RUN_TIMEOUT=2 ac run", to="timed out after 2 s", tag="2 s limit",
                     text="With a limit set, ac run stops the program after it; by default there is none.")]),
    dict(id="readback", where="bash, after the take",
         title="Read-back with no ac code: %d of %d PASS" % (n_ok, n_rb),
         boxes=[dict(find="readback.py", to="%d of %d PASS" % (n_ok, n_rb), tag="read-back",
                     text="Plain Python: the CLI's log, the take's clock, process counts, and the files Vim, Neovim and bash saved.")]),
    dict(id="suite", where="bash, after the take",
         title="The full test suite, run inside the take: 308 checks",
         boxes=[dict(find="# cli.sh:", to="# all passed", tag="all passed",
                     text="174 + 20 + 114 checks: the command, the installer, and the end-to-end tests in tmux, Vim and Neovim.")]),
]
R.main()
