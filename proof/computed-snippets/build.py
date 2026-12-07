#!/usr/bin/env python3
"""Build the computed-snippets proof page from one take.

    python3 build.py RUN_DIR OUT.html

RUN_DIR holds what run.sh recorded (demo.cast, chapters.txt, readback.json),
what shots.py drew (png/, shots.json), and facts.json, written after the
take (commit, pull request, CI). The page is one file that works offline:
player, recording, screenshots and data are inlined. Its style and zoom
viewer are the first proof page's, read from proof/end-to-end/build.py."""
import ast, base64, gzip, html, json, os, sys, time

RUN, OUT = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))
VENDOR = os.path.join(HERE, "..", "vendor")
E = html.escape
REPO = "https://github.com/carbonscott/ac"
PAGES = "https://carbonscott.github.io/ac"
CAST_LAG = 0.5   # asciinema's header time is rounded down (measured for the first proof)

def read(p, mode="r"):
    with open(p, mode) as f:
        return f.read()

first = ast.parse(read(os.path.join(HERE, "..", "end-to-end", "build.py")))
SHARED = {t.id: ast.literal_eval(n.value) for n in first.body if isinstance(n, ast.Assign)
          for t in n.targets if isinstance(t, ast.Name) and t.id in ("CSS", "VIEWER")}
CSS, VIEWER = SHARED["CSS"], SHARED["VIEWER"]
FACTS = json.loads(read(os.path.join(RUN, "facts.json")))

def hms(epoch):
    return time.strftime("%H:%M:%S", time.gmtime(epoch))

# --- recording, with chapter marks ------------------------------------------
lines = read(os.path.join(RUN, "demo.cast")).splitlines()
head = json.loads(lines[0])
events = [json.loads(l) for l in lines[1:]]
chapters = []
for l in read(os.path.join(RUN, "chapters.txt")).splitlines():
    t, label = l.split("\t")
    if label != "End":
        chapters.append((max(0.0, float(t) - head["timestamp"] - CAST_LAG), float(t), label))
events = sorted(events + [[round(t, 3), "m", label] for t, _, label in chapters], key=lambda e: e[0])
cast = "\n".join([json.dumps(head)] + [json.dumps(e, ensure_ascii=False) for e in events]) + "\n"
cast_b64 = base64.b64encode(gzip.compress(cast.encode(), 9)).decode()
start, end = head["timestamp"], head["timestamp"] + events[-1][0]

def idle(t, limit=2.0):          # time on the player's clock, pauses capped as in playback
    out, last = 0.0, 0.0
    for e in events:
        if e[0] > t:
            break
        out += min(e[0] - last, limit); last = e[0]
    return out + min(t - last, limit)

shots = json.loads(read(os.path.join(RUN, "shots.json")))
p = idle(next(s["epoch"] for s in shots if s["id"] == "tool-menu") - start)
poster = "npt:%d:%02d" % (p // 60, p % 60)
chap_items = "".join('<li><button type="button" data-marker="%d"><span class="t">%s</span><span>%s</span></button></li>'
                     % (i, hms(wall), E(label)) for i, (t, wall, label) in enumerate(chapters))

# --- screenshots --------------------------------------------------------------
figs, data = [], []
for i, s in enumerate(shots):
    png = base64.b64encode(read(os.path.join(RUN, "png", s["id"] + ".png"), "rb")).decode()
    alt = s["title"] + ". " + " ".join("%d: %s" % (l["n"], l["text"]) for l in s["legend"])
    figs.append(
        '<figure class="shot" id="shot-%02d"><button class="zoom" type="button" data-i="%d" aria-label="Open screenshot %d, %s, with zoom">'
        '<img alt="%s" src="data:image/png;base64,%s" width="%d" height="%d" loading="lazy"><span class="zoom-hint" aria-hidden="true">Click to zoom</span></button>'
        '<figcaption><b>%02d</b> %s <span class="muted">(%s)</span></figcaption></figure>'
        % (i + 1, i, i + 1, E(s["title"]), E(alt), png, s["w"] // 2, s["h"] // 2, i + 1, E(s["title"]), E(s["prov"])))
    data.append(dict(n=i + 1, title=s["title"], prov=s["prov"], w=s["w"], h=s["h"], legend=s["legend"]))
N = {s["id"]: i + 1 for i, s in enumerate(shots)}
def shot(*names):
    return ", ".join('<a href="#shot-%02d">%d</a>' % (N[n], N[n]) for n in names)

# --- read-back ----------------------------------------------------------------
def show(v):
    if isinstance(v, str):
        v = v.replace("\n", "\\n")
        return "<code>%s</code>" % E(v if len(v) <= 160 else v[:150] + " … " + v[-20:])
    if isinstance(v, list):
        return ", ".join(show(x) for x in v)
    return '<span class="mono">%s</span>' % E(str(v))
rb = json.loads(read(os.path.join(RUN, "readback.json")))
rb_rows = "".join('<tr><td>%s</td><td class="mono">%s</td><td>%s</td><td>%s</td><td><span class="chip %s">%s</span></td></tr>'
                  % (E(r["what"]), E(r["tool"]), show(r["expected"]), show(r["measured"]),
                     "pass" if r["ok"] else "fail", "PASS" if r["ok"] else "FAIL") for r in rb)
rb_pass = sum(r["ok"] for r in rb)

# --- checks -------------------------------------------------------------------
P, F = '<span class="chip pass">PASS</span>', '<span class="chip warn">FIXED</span>'
CHECKS = [
    ("<code>ac add --run</code> for 6 sample files; <code>ac edit --run text-snippets uuid</code>, typed in Vim", "8 programs (with the example store's <code>now.sh</code>), 3 text entries", "<code>ac ls</code>: KIND <code>run</code> on 8 rows; the files' x bits, read back (%s)" % shot("edit-run", "store"), P),
    ("<code>ac run text-snippets calc '17*23'</code>, then <code>… branch</code>, in the demo repo", "<code>391</code>; <code>feature/login</code>", "<code>391</code>; <code>feature/login</code> (%s)" % shot("store"), P),
    ("Python CLI: <code>total: ;;calc:17*23</code>, Alt-/", "one match, a program: run at once, no menu; <code>391</code> in place of the word", "<code>mytool&gt; total: 391</code>; the CLI read <code>total: 391</code> (%s; read-back)" % shot("tool-calc"), P),
    ("<code>;;</code>, Alt-/, <code>br</code>", "▶ on programs; the preview says where it runs; nothing runs yet", "▶ on <code>branch</code>, not on <code>bash-script</code>; “runs when picked, in ~/work/apollo” (%s)" % shot("tool-menu"), P),
    ("…Enter", "it runs in the pane's folder", "<code>feature/login</code> (%s)" % shot("tool-log"), P),
    ("<code>notes: ;;log</code>, Alt-/", "3 lines of output joined into one, as this CLI takes no paste", "one input: <code>notes: 144f836 … 922bdad Add the login form</code> (%s; read-back)" % shot("tool-log"), P),
    ("<code>when: ;;ts:abc</code>, Alt-/", "nothing typed; tmux shows the exit and stderr's last line", "“ac: ts failed (exit 1): ValueError: invalid literal for int() with base 10: 'abc'”; the word stays (%s)" % shot("tool-fail"), P),
    ("…<code>abc</code> → <code>1796600000</code>, Alt-/", "<code>2026-12-06 23:33:20 UTC</code>", "the same, read by the CLI (%s; read-back)" % shot("tool-timeout"), P),
    ("<code>;;slow</code> (<code>sleep 30</code>), Alt-/", "stopped at 5 s, nothing typed, nothing left running", "“ac: slow timed out after 5 s”; 0 <code>sleep 30</code> processes afterwards (%s; read-back)" % shot("tool-timeout"), P),
    ("bash in tmux, no ac.bash: <code>export PROJECT=apollo-prod</code>, <code>echo ';;where</code>", "the pane's folder; not the pane's export", "<code>no PROJECT in ~/work/apollo</code> (%s; read-back)" % shot("bash-popup"), P),
    ("<code>source ~/codes/ac/shell/ac.bash</code>, the same keys", "the pane option @ac-bash holds this shell's PID; the program sees PROJECT", "PIDs equal; <code>apollo-prod in ~/work/apollo</code> (%s; read-back)" % shot("bash-handoff"), P),
    ("…<code>printf '%s\\n' \";;</code>, Alt-/, <code>log</code>, Enter", "ac.bash's fzf, not tmux's popup; 3 lines into the line", "fzf in the shell with ▶ and the preview; <code>diff</code> with <code>git log</code>: same (%s)" % shot("bash-menu", "bash-same"), P),
    ("Vim 9.1: <code>Release notes for ;;branch</code>, Alt-/", "run at once, in Vim's folder", "<code>Release notes for feature/login</code> (%s)" % shot("vim-done"), P),
    ("…<code>;;</code>, Alt-/, ↓×4, CTRL-Y", "the menu marks programs <code>run</code>; the info popup shows the program; CTRL-Y runs it", "as expected; 3 lines put in (%s)" % shot("vim-menu", "vim-fail"), P),
    ("…<code>Tagged at ;;ts:abc</code>, Alt-/; fixed, Alt-/", "Vim shows the message over -- INSERT --; then the date", "the message on Vim's message line; then <code>Tagged at 2026-12-06 23:33:20 UTC</code>; the saved file matches (%s; read-back)" % shot("vim-fail", "vim-done"), P),
    ("Neovim 0.9: <code>Built ;;now</code>, <code>id: ;;uuid</code>", "the time of the take; a new UUID", "<code>Built 2026-12-07 00:53:59 UTC</code>, a version-4 UUID (%s; read-back)" % shot("nvim-done"), P),
    ("Claude Code %s (Haiku 5.5): <code>… number: ;;log</code>, Alt-/" % E(FACTS["claude"]), "3 lines pasted whole into the prompt, unsent", "the 3 commits in the prompt (%s)" % shot("claude-pasted"), P),
    ("…Enter", "Claude Code receives the 3 lines; the reply is 3", "its transcript holds the 3 commits line for line; it replied <code>3</code> (%s; read-back)" % shot("claude-reply"), P),
    ("bash outside tmux, <code>ac.bash</code>: <code>echo ;;calc:6*7</code>", "<code>42</code> in the line", "<code>echo 42 &gt; ~/outside.txt</code>; the file holds 42 (%s; read-back)" % shot("outside"), P),
    ("Full suite, inside the take", "every check passes", '<span class="num">%s (%s)</span>' % (E(FACTS["suite"]), shot("suite")), P),
    ('<a href="%s">CI at %s</a>, Ubuntu: %s' % (FACTS["ci_url"], FACTS["commit"], E(FACTS["ci_linux_tools"])), "every check passes", '<span class="num">%s</span>' % E(FACTS["ci_linux"]), P),
    ('<a href="%s">CI at %s</a>, macOS: %s' % (FACTS["ci_url"], FACTS["commit"], E(FACTS["ci_mac_tools"])), "every check passes; ac.bash's skipped (needs bash 4)", '<span class="num">%s</span>' % E(FACTS["ci_mac"]), P),
    ('<a href="%s">First CI run</a>, at d50834c, macOS' % FACTS["ci_first"], "every check passes", "3 checks failed: bash 3.2's job notices before ac run's message", F + "<small>Finding 1.</small>"),
]
check_rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % c for c in CHECKS)

DIAGRAM = """<svg viewBox="0 0 900 330" role="img" aria-labelledby="dg-t">
<title id="dg-t">Alt-/ reaches ac complete through tmux's popup, the Vim plugin, or ac.bash; the popup hands the key to a bash that sourced ac.bash. After the pick, an executable entry is run by ac run in the caller's folder, and its output goes to the same insert step as text; a failure shows a message and types nothing.</title>
<defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="arrowhead" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<g class="box strong"><rect x="10" y="20" width="160" height="74" rx="6"/><text x="22" y="44">;;calc:17*23</text><text class="sub" x="22" y="63">+ Alt-/</text><text class="sub" x="22" y="80">a name and :ARG</text></g>
<g class="box"><rect x="220" y="10" width="200" height="62" rx="6"/><text x="232" y="34">ac-popup (tmux)</text><text class="sub" x="232" y="53">or: hand bash the key</text></g>
<g class="box"><rect x="220" y="84" width="200" height="56" rx="6"/><text x="232" y="108">Vim plugin, ac.bash</text><text class="sub" x="232" y="127">ask ac themselves</text></g>
<g class="box strong"><rect x="470" y="20" width="180" height="74" rx="6"/><text x="482" y="44">ac complete</text><text class="sub" x="482" y="63">KIND run, ARG :17*23</text><text class="sub" x="482" y="80">(the file's x bit)</text></g>
<g class="box"><rect x="700" y="20" width="190" height="74" rx="6"/><text x="712" y="44">menu, or one match</text><text class="sub" x="712" y="63">▶ / run; the preview</text><text class="sub" x="712" y="80">shows the program</text></g>
<g class="box strong"><rect x="470" y="190" width="180" height="96" rx="6"/><text x="482" y="214">ac run LIST NAME ARG</text><text class="sub" x="482" y="233">in the caller's folder</text><text class="sub" x="482" y="251">$1 = ARG, stdin empty</text><text class="sub" x="482" y="269">5 s, then its group stops</text></g>
<g class="box"><rect x="700" y="160" width="190" height="74" rx="6"/><text x="712" y="184">stdout: put in</text><text class="sub" x="712" y="203">one line typed; several</text><text class="sub" x="712" y="220">pasted whole, or joined</text></g>
<g class="box"><rect x="700" y="250" width="190" height="62" rx="6"/><text x="712" y="274">fails: a message</text><text class="sub" x="712" y="293">the word stays as typed</text></g>
<g class="box"><rect x="220" y="190" width="200" height="96" rx="6"/><text x="232" y="214">the entry's program</text><text class="sub" x="232" y="233">calc.py: #! python3</text><text class="sub" x="232" y="251">where.txt: bash</text><text class="sub" x="232" y="269">(no #! line)</text></g>
<path class="edge" d="M170,45 H218" marker-end="url(#arr)"/>
<path class="edge" d="M170,70 C195,70 195,112 218,112" marker-end="url(#arr)"/>
<path class="edge" d="M420,41 C445,41 445,50 468,50" marker-end="url(#arr)"/>
<path class="edge" d="M420,112 C445,112 445,75 468,75" marker-end="url(#arr)"/>
<path class="edge" d="M650,57 H698" marker-end="url(#arr)"/>
<path class="edge" d="M795,94 C795,150 650,140 600,188" marker-end="url(#arr)"/><text class="lbl" x="700" y="140">pick: a program</text>
<path class="edge" d="M470,238 H422" marker-end="url(#arr)"/><text class="lbl" x="430" y="230">starts</text>
<path class="edge" d="M650,215 C675,215 675,197 698,197" marker-end="url(#arr)"/>
<path class="edge dashed" d="M650,262 C675,262 675,281 698,281" marker-end="url(#arr)"/>
</svg>"""

title = "ac, computed snippets: end-to-end proof"
page = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{title}</title>
<style>{css}
{player_css}</style></head><body>
<div class="wrap">
  <header style="display:grid;gap:10px">
    <div class="eyebrow">{host} (exe.dev VM, Ubuntu 24.04) · user exedev · 2026-12-07, {t0}–{t1} UTC · carbonscott/ac @ {commit} (pull request #{pr}) · one unedited take · single self-contained file</div>
    <h1>{title}</h1>
    <p class="lede">An entry whose file is executable is now a program: pick it with Alt-/, and <code>ac run</code> runs it and puts in what it printed. <code>;;calc:17*23</code> becomes <code>391</code>; <code>;;log</code> becomes a repo's last three commits. Below, one unedited take shows it in a throwaway Python CLI, in bash through tmux's popup and with <code>ac.bash</code>, in Vim and Neovim, in Claude Code, and in bash outside tmux, with a failure and a timeout. Afterwards, each program's own record was read back with no ac code. <b>Click any screenshot to zoom.</b></p>
    <div class="links"><a href="{repo}/pull/{pr}">Pull request #{pr}</a><a href="{pages}/mockups/computed-snippets/">The design mock-up</a><a href="{pages}/proofs/">All proofs</a><a href="{repo}">Repository</a></div>
  </header>
  <section aria-label="Verdicts"><div class="verdicts">
    <div class="verdict"><div class="k">Test suite <span class="chip pass">PASS</span></div><div class="v">{suite} here<br>CI: Ubuntu {ci_linux} · macOS {ci_mac}</div></div>
    <div class="verdict"><div class="k">A CLI with no completion <span class="chip pass">PASS</span></div><div class="v">;;calc:17*23 → 391, at once<br>▶ in the menu · output joined</div></div>
    <div class="verdict"><div class="k">Failures <span class="chip pass">PASS</span></div><div class="v">exit + stderr shown, word kept<br>5 s limit · nothing left running</div></div>
    <div class="verdict"><div class="k">bash in tmux <span class="chip pass">PASS</span></div><div class="v">popup: the pane's folder<br>ac.bash: the shell's exports too</div></div>
    <div class="verdict"><div class="k">Vim and Neovim <span class="chip pass">PASS</span></div><div class="v">run at once, or on CTRL-Y<br>Vim's folder · message on failure</div></div>
    <div class="verdict"><div class="k">Claude Code <span class="chip pass">PASS</span></div><div class="v">3 commits pasted whole<br>its transcript holds them; reply: 3</div></div>
    <div class="verdict"><div class="k">Independent read-back <span class="chip pass">PASS</span></div><div class="v">{rb_pass} of {rb_n}, with no ac code<br>mode bits, logs, files, transcript</div></div>
    <div class="verdict"><div class="k">Findings <span class="chip warn">3 FIXED</span></div><div class="v">bash 3.2's job notices on stderr<br>Vim's message hidden · long preview</div></div>
  </div></section>
  <section>
    <h2>Screencast</h2>
    <p class="muted">Recorded with asciinema from a terminal attached to a private tmux. The prompt shows the time and tmux's status line the minute (UTC). <code>run.sh</code> sent every key, one at a time, as if typed. Pauses are capped at 2 s in playback. Chapters are wall-clock times.</p>
    <div class="player-grid"><div class="term"><div id="player"></div></div><ol class="chapters" aria-label="Chapters">{chapters}</ol></div>
  </section>
  <section>
    <h2>How the pieces connect</h2>
    <div class="diagram">{diagram}</div>
    <p class="muted">Everything up to the pick works as before. The pick of an executable entry goes to <code>ac run</code>, whose output takes the insert path text already takes. Inside tmux, the popup hands Alt-/ to a bash that sourced <code>ac.bash</code> while that shell waits at its prompt.</p>
  </section>
  <section>
    <h2>Checks: expected versus measured</h2>
    <p class="muted">The expected column was written into <code>run.sh</code> and <code>readback.py</code> before the take. The demo repo's three commits have fixed authors and dates, so their hashes were known in advance; <code>17*23</code>, <code>6*7</code> and the epoch <code>1796600000</code> have known answers.</p>
    <div class="table-wrap"><table><thead><tr><th>Step</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{checks}</tbody></table></div>
  </section>
  <section>
    <h2>Screenshots from the take</h2>
    <p class="muted">Each picture is a <code>tmux capture-pane -e</code> snapshot of the recorded terminal, taken at the moment shown, drawn cell by cell in the colours tmux reported (<code>shots.py</code>). Each numbered box was placed by searching the captured text. Click any picture to zoom; the legend comes with it.</p>
    <div class="shots">{figs}</div>
  </section>
  <section>
    <h2>Independent read-back</h2>
    <p class="muted">After the take, <code>readback.py</code> (plain Python, run with <code>-I</code>, no ac code) read what each program kept: the store's mode bits, the CLI's log of each line it read, the files bash, Vim and Neovim wrote, and the message in Claude Code's own transcript. Its expected values come from <code>git</code> itself, from Python's arithmetic, or were written in the script. Screenshot {rb_shot} shows it running.</p>
    <div class="table-wrap"><table><thead><tr><th>What</th><th>Read from</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{rb_rows}</tbody></table></div>
  </section>
  <section>
    <h2>Findings</h2>
    <ol class="findings">
      <li><b>On macOS, <code>ac run</code>'s message came after “Terminated: 15” lines.</b> <code>ac run</code> uses job control (<code>set -m</code>) so a timeout stops the program's whole process group. bash 3.2 then reports each ended job on stderr, which bash 5 does not. The <a href="{ci_first}">first CI run</a> failed 3 checks on macOS. The front ends were not affected, as they show only stderr's last line. Fixed in b228032: stderr goes to <code>/dev/null</code> from starting the two jobs until both are reaped (<code>bin/ac</code>, <code>cmd_run</code>); macOS CI passes.</li>
      <li><b>Vim's message for a failed program was not visible.</b> An <code>:echo</code> from the <code>&lt;C-r&gt;=</code> expression is drawn over by <code>-- INSERT --</code>. In Neovim, a late <code>TextChangedI</code> for the keys typed before also put <code>'showmode'</code> back at once. The plugin now shows the message from a 50 ms timer, with <code>'showmode'</code> off until the next real change (<code>autoload/ac.vim</code>, <code>s:say</code>). Found in a smoke test before the first commit; screenshot {vim_fail} shows it working.</li>
      <li><b><code>ac.bash</code>'s preview named the folder in full</b>, so the line wrapped. It now says <code>~/work/apollo</code>, as the popup does (f1c3c54). Found in take 1.</li>
    </ol>
  </section>
  <section>
    <h2>Not covered</h2>
    <ol class="findings">
      <li>macOS's own bash 3.2 has no <code>ac.bash</code> (it needs bash 4), so there bash in tmux keeps the popup and programs see tmux's variables. CI runs the popup tests under bash 3.2.</li>
      <li>A pane running ssh: the program runs on this machine, not the remote one. This is by design and documented, but was not run.</li>
      <li>zsh and fish have no counterpart to <code>ac.bash</code>, so in them programs always see tmux's variables.</li>
      <li>Neovim's info popup for a program (Neovim 0.10 or later). This host has 0.9; CI's Neovim 0.11 and 0.12 run the program tests, but no test reads that popup.</li>
      <li>In Vim, a slow program holds Vim until it ends or is stopped at the time limit; the timeout ran only through the popup here, and through <code>ac run</code> in the tests.</li>
      <li>Programs that need a terminal: stdin is empty and stdout is a file, so a program that opens <code>/dev/tty</code> would stop and then be killed. Large outputs, over a few kilobytes, were not tried.</li>
    </ol>
  </section>
  <section>
    <h2>Run it again</h2>
    <p class="muted">Needs tmux 3.2+, fzf, Neovim, Vim as <code>vim.basic</code>, Python 3, asciinema, and a logged-in <code>claude</code> for the one Claude Code step, which sends one short message to Haiku. Everything else uses a throwaway home and private tmux servers, so your own tmux and store are not touched.</p>
    <pre>git clone {repo} && cd ac
proof/computed-snippets/run.sh /tmp/ac-run        # one take, about 5 minutes: cast, chapters, snapshots, read-back
uv run --with playwright python proof/computed-snippets/shots.py /tmp/ac-run   # set CHROMIUM=/path/to/chrome if Playwright has no browser
python3 proof/computed-snippets/build.py /tmp/ac-run proof.html   # after writing /tmp/ac-run/facts.json
test/run.sh                                      # the checks alone</pre>
  </section>
  <details>
    <summary>Audit trail</summary>
    <div>
      <p>One take, {t0}–{t1} UTC, at commit {commit}, which holds the change and <code>run.sh</code> and <code>readback.py</code>; <code>shots.py</code> and <code>build.py</code>, which only draw, were committed after it. A login shell ran under asciinema in a bare private tmux server (no ac binding); in it, a second private server, with ac's binding from <code>install.sh --example</code>, ran in a throwaway home.</p>
      <p>No person typed during the take. <code>run.sh</code> sent every key with <code>tmux send-keys</code> to the recorded terminal, so tmux's key bindings fired as they would for a person, and each step waited for text on the screen. Claude Code ran with the real home, so it could use its login, through a wrapper that passes only HOME, PATH, TERM and LANG. It started in the demo repo, asked whether to trust that folder, and the driver chose yes, which Claude Code records in its own settings. It sent one message to Haiku and was closed with Ctrl-C; take 2 sent the same message once.</p>
      <p>Two earlier takes were discarded; this is take 3, run from the start. Take 1 (00:40–00:42 UTC) stopped at Claude Code: the driver waited for “Pasted text”, but Claude Code shows a paste of 3 lines inline, and the 3 commits were in its prompt; the driver now waits for the commits. Take 1 also showed finding 3. Take 2 (00:45–00:50 UTC) ran to the end with 11 of 14 in its read-back. Two expectations were wrong, not the product: entries added with <code>ac add</code> are named <code>NAME.txt</code>, not after the source file; and <code>echo ~/work/apollo</code> wrote the path with <code>~</code> expanded by bash, which <code>readback.py</code> did not expect. The take now quotes that word. Both fixes were committed before take 3 (670b205).</p>
      <p>The commit hashes on screen (144f836, 4cfcd5a, 922bdad) belong to the throwaway demo repo, not to ac. No redaction was needed: the page shows the VM's host name and user, and the throwaway paths under <code>/tmp</code>. It was searched for the user's email address and contains none.</p>
      <p>Left in place: the throwaway home and raw files in the session's scratch folder, and Claude Code's transcript of the one message. <code>run.sh</code> stopped both tmux servers when it finished.</p>
    </div>
  </details>
</div>
<script type="application/json" id="shots-data">{shots_json}</script>
{viewer}
<!-- asciinema-player 3.17.0, Apache-2.0, inlined -->
<script>{player_js}</script>
<script type="application/octet-stream" id="cast-gz">{cast}</script>
<script>
(async function () {{
  var el = document.getElementById("player");
  try {{
    var b64 = document.getElementById("cast-gz").textContent.trim();
    var bytes = Uint8Array.from(atob(b64), function (c) {{ return c.charCodeAt(0); }});
    var text = await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"))).text();
    var player = AsciinemaPlayer.create({{ data: text }}, el, {{ fit: "width", idleTimeLimit: 2, poster: "{poster}" }});
    window.__player = player;
    document.querySelectorAll("[data-marker]").forEach(function (b) {{
      b.addEventListener("click", function () {{ Promise.resolve(player.seek({{ marker: Number(b.dataset.marker) }})).then(function () {{ player.play(); }}); }});
    }});
  }} catch (e) {{
    el.textContent = "The recording could not load in this browser (" + e + "). A current Chrome, Firefox or Safari is needed.";
    el.style.cssText = "color:#ddd;padding:16px;font:14px/1.5 sans-serif";
  }}
}})();
</script>
</body></html>
""".format(title=E(title), css=CSS, player_css=read(os.path.join(VENDOR, "asciinema-player.css")), host=FACTS["host"],
           t0=hms(start), t1=hms(end), commit=FACTS["commit"], pr=FACTS["pr"], repo=REPO, pages=PAGES,
           suite=E(FACTS["suite"]), ci_linux=E(FACTS["ci_linux"]), ci_mac=E(FACTS["ci_mac"]), ci_first=FACTS["ci_first"],
           rb_pass=rb_pass, rb_n=len(rb), chapters=chap_items, diagram=DIAGRAM, checks=check_rows, figs="".join(figs),
           rb_rows=rb_rows, rb_shot=shot("readback"), vim_fail=shot("vim-fail"), viewer=VIEWER,
           shots_json=json.dumps(data).replace("</", "<\\/"), player_js=read(os.path.join(VENDOR, "asciinema-player.min.js")),
           cast=cast_b64, poster=poster)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
with open(OUT, "w") as f:
    f.write(page)
print("%s: %.1f MB, %d screenshots, %d chapters, poster %s" % (OUT, len(page) / 1e6, len(figs), len(chapters), poster))
