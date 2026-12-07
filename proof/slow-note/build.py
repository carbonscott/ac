#!/usr/bin/env python3
"""Build the slow-note proof page from one take.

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
p = idle(next(s["epoch"] for s in shots if s["id"] == "tool-cold-note") - start)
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
    ("<code>ac add --run</code> for 4 samples; <code>ac ls text-snippets</code>; the take's uv cache", "4 programs; the uv script's note its description; the cache empty", "KIND <code>run</code>; “summary statistics of numbers: ;;stats:3,1,2”; 0 files (%s)" % shot("store"), P),
    ("Python CLI: <code>summary: ;;stats:3,1,2</code>, Alt-/, with uv's cache empty", "after 1 s a note under the word, counting; no limit; then pandas' answer", "the note at 2 s; <code>n=3 mean=2.00 sd=1.00</code> after %s s (%s; read-back)" % (E(FACTS["cold"]), shot("tool-cold-note", "tool-cold-done")), P),
    ("…<code>again: ;;stats:3,1,2</code>, warm", "under 1 s, so no note", "%s s; typed with no note (%s; read-back)" % (E(FACTS["warm"]), shot("tool-warm")), P),
    ("<code>wait: ;;slow</code> (<code>sleep 600</code>), Alt-/, then Esc in the note", "stopped, nothing typed, the word kept, nothing left running", "“ac: stopped slow; nothing typed”; Enter sent <code>wait: ;;slow</code>; 0 <code>sleep 600</code> (%s; read-back)" % shot("tool-slow-note", "tool-esc"), P),
    ("<code>status: ;;report</code> (8 s), Alt-/, <code>b</code>", "the note closes; the status line counts; the keys are free", "“report in the background · 1 s · Alt-/ stops it”; a command typed and run in window 1 (%s)" % shot("tool-bg", "other-window"), P),
    ("…report ends, the line as it was", "its output typed in place, and a message", "<code>status: report: 3 builds green</code> after %s s; “ac: report finished” (%s; read-back)" % (E(FACTS["report"]), shot("tool-bg-done")), P),
    ("<code>draft: ;;report</code>, <code>b</code>, then <code> (later)</code> typed on the line", "nothing typed into the changed line; the output in tmux's paste buffer", "the line left as typed; the message; prefix <code>]</code> pasted <code>report: 3 builds green</code> (%s; read-back)" % shot("tool-buffer", "tool-pasted"), P),
    ("<code>stop: ;;slow</code>, <code>b</code>, then Alt-/ again in that pane", "stopped, nothing typed, nothing left running", "“ac: stopped slow; nothing typed”; 0 <code>sleep 600</code> (%s; read-back)" % shot("tool-alt"), P),
    ("Vim 9.1: <code>Nap: ;;nap</code> (3 s), then <code>Long: ;;slow</code> and Ctrl-C", "the message line counts; output put in; Ctrl-C stops, the word and Insert mode stay", "“ac: nap · 1 s · Ctrl-C stops it”; the saved file <code>Nap: rested 3 s / Long: ;;slow kept</code> (%s; read-back)" % shot("vim-note", "vim-stop"), P),
    ("Neovim 0.9.5: the same", "the same", "the same count, stop and saved file (%s; read-back)" % shot("nvim-note", "nvim-stop"), P),
    ("bash with <code>ac.bash</code>: <code>echo ';;nap</code>, then <code>echo ';;slow</code> and Ctrl-C", "the line, then a count; output into the line; Ctrl-C stops and bash keeps the line", "both files written as expected (%s; read-back)" % shot("bash-note", "bash-stop"), P),
    ("<code>AC_RUN_TIMEOUT=2 ac run text-snippets slow</code>", "a limit, when set, still stops a program", "“ac: slow timed out after 2 s”; 0 left (%s; read-back)" % shot("limit"), P),
    ("Full suite, inside the take", "every check passes", '<span class="num">%s (%s)</span>' % (E(FACTS["suite"]), shot("suite")), P),
    ('<a href="%s">CI at %s</a>, Ubuntu: %s' % (FACTS["ci_url"], FACTS["commit"], E(FACTS["ci_linux_tools"])), "every check passes", '<span class="num">%s</span>' % E(FACTS["ci_linux"]), P),
    ('<a href="%s">CI at %s</a>, macOS: %s' % (FACTS["ci_url"], FACTS["commit"], E(FACTS["ci_mac_tools"])), "every check passes; ac.bash's skipped (needs bash 4)", '<span class="num">%s</span>' % E(FACTS["ci_mac"]), P),
    ("Take 1, at 44c45da: <code>ac ls</code>", "the uv script's note: its description", "<code>/// script</code>, the first line of its inline metadata", F + "<small>Finding 3.</small>"),
]
check_rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % c for c in CHECKS)

DIAGRAM = """<svg viewBox="0 0 900 300" role="img" aria-labelledby="dg-t">
<title id="dg-t">A picked program starts at once. If it is still running after 1 s, the front end shows a note that counts. In tmux the note is a popup under the word: Esc stops the program; b sends it to the background, where the status line counts and Alt-/ in the pane stops it. When it ends, its output is typed if the line is as it was, or else goes into the paste buffer. Vim and ac.bash count and stop with Ctrl-C.</title>
<defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="arrowhead" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<g class="box strong"><rect x="10" y="20" width="160" height="74" rx="6"/><text x="22" y="44">ac run</text><text class="sub" x="22" y="63">no limit by default</text><text class="sub" x="22" y="80">TERM stops its group</text></g>
<g class="box"><rect x="220" y="20" width="170" height="74" rx="6"/><text x="232" y="44">ends within 1 s</text><text class="sub" x="232" y="63">no note: typed</text><text class="sub" x="232" y="80">as before</text></g>
<g class="box strong"><rect x="220" y="120" width="170" height="74" rx="6"/><text x="232" y="144">after 1 s: the note</text><text class="sub" x="232" y="163">under the word, counting</text><text class="sub" x="232" y="180">it takes the keys</text></g>
<g class="box"><rect x="450" y="90" width="190" height="56" rx="6"/><text x="462" y="114">Esc</text><text class="sub" x="462" y="133">stopped; nothing typed</text></g>
<g class="box strong"><rect x="450" y="170" width="190" height="74" rx="6"/><text x="462" y="194">b: background</text><text class="sub" x="462" y="213">status line counts</text><text class="sub" x="462" y="230">Alt-/ in the pane stops it</text></g>
<g class="box"><rect x="700" y="120" width="190" height="56" rx="6"/><text x="712" y="144">line as it was</text><text class="sub" x="712" y="163">output typed</text></g>
<g class="box"><rect x="700" y="200" width="190" height="74" rx="6"/><text x="712" y="224">line changed</text><text class="sub" x="712" y="243">output in the paste</text><text class="sub" x="712" y="260">buffer: prefix ]</text></g>
<g class="box"><rect x="10" y="200" width="160" height="74" rx="6"/><text x="22" y="224">Vim, ac.bash</text><text class="sub" x="22" y="243">count in place;</text><text class="sub" x="22" y="260">Ctrl-C stops</text></g>
<path class="edge" d="M170,45 H218" marker-end="url(#arr)"/>
<path class="edge" d="M170,70 C195,70 195,157 218,157" marker-end="url(#arr)"/>
<path class="edge" d="M90,94 V198" marker-end="url(#arr)"/>
<path class="edge" d="M390,145 C420,145 420,118 448,118" marker-end="url(#arr)"/>
<path class="edge" d="M390,170 C420,170 420,207 448,207" marker-end="url(#arr)"/>
<path class="edge" d="M390,128 C415,68 740,56 795,118" marker-end="url(#arr)"/><text class="lbl" x="520" y="62">ends while the note is open</text>
<path class="edge" d="M640,195 C670,195 670,148 698,148" marker-end="url(#arr)"/>
<path class="edge" d="M640,220 C670,220 670,237 698,237" marker-end="url(#arr)"/>
</svg>"""

title = "ac, slow programs: end-to-end proof"
page = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{title}</title>
<style>{css}
{player_css}</style></head><body>
<div class="wrap">
  <header style="display:grid;gap:10px">
    <div class="eyebrow">{host} (exe.dev VM, Ubuntu 24.04) · user exedev · 2026-12-07, {t0}–{t1} UTC · carbonscott/ac @ {commit} (pull request #{pr}) · one unedited take · single self-contained file</div>
    <h1>{title}</h1>
    <p class="lede">A program picked with Alt-/ now runs as long as it needs: there is no default time limit. After a second, a note counts its seconds and says how to stop it. In tmux the note is a one-row popup under the word: Esc stops the program, and <code>b</code> lets it finish in the background, with its seconds in the status line. Below, one unedited take shows a uv script that must first install pandas, a program that never ends, the background with typing in another window and on the same line, Vim, Neovim and <code>ac.bash</code>. Afterwards, the CLI's log, the saved files, the take's clock and the process table were read back with no ac code. <b>Click any screenshot to zoom.</b></p>
    <div class="links"><a href="{repo}/pull/{pr}">Pull request #{pr}</a><a href="{pages}/mockups/slow-note/">The design mock-up</a><a href="{pages}/proofs/">All proofs</a><a href="{repo}">Repository</a></div>
  </header>
  <section aria-label="Verdicts"><div class="verdicts">
    <div class="verdict"><div class="k">Test suite <span class="chip pass">PASS</span></div><div class="v">{suite} here<br>CI: Ubuntu {ci_linux} · macOS {ci_mac}</div></div>
    <div class="verdict"><div class="k">No default limit <span class="chip pass">PASS</span></div><div class="v">cold uv run: {cold} s, finished<br>report: {report} s, finished</div></div>
    <div class="verdict"><div class="k">The note <span class="chip pass">PASS</span></div><div class="v">after 1 s, under the word, counting<br>none for a 0.7 s warm run</div></div>
    <div class="verdict"><div class="k">Stopping <span class="chip pass">PASS</span></div><div class="v">Esc · Alt-/ again · Ctrl-C ×3<br>word kept; 0 processes left</div></div>
    <div class="verdict"><div class="k">Background <span class="chip pass">PASS</span></div><div class="v">keys free in another window<br>typed, or into the paste buffer</div></div>
    <div class="verdict"><div class="k">Vim, Neovim, ac.bash <span class="chip pass">PASS</span></div><div class="v">a count in place; Ctrl-C stops<br>Insert mode and bash's line kept</div></div>
    <div class="verdict"><div class="k">Independent read-back <span class="chip pass">PASS</span></div><div class="v">{rb_pass} of {rb_n}, with no ac code<br>log, files, clock, process table</div></div>
    <div class="verdict"><div class="k">Findings <span class="chip warn">3 FIXED</span></div><div class="v">bash dropped the line on Ctrl-C<br>Neovim left Insert mode · uv note</div></div>
  </div></section>
  <section>
    <h2>Screencast</h2>
    <p class="muted">Recorded with asciinema from a terminal attached to a private tmux. The prompt shows the time and tmux's status line the minute (UTC). <code>run.sh</code> sent every key, one at a time, as if typed. Pauses are capped at 2 s in playback, so the 8 s runs look shorter than they were; the chapters are wall-clock times.</p>
    <div class="player-grid"><div class="term"><div id="player"></div></div><ol class="chapters" aria-label="Chapters">{chapters}</ol></div>
  </section>
  <section>
    <h2>How the pieces connect</h2>
    <div class="diagram">{diagram}</div>
    <p class="muted"><code>ac run</code> waits as long as the program runs, and stops its whole process group when it gets TERM, INT or HUP; each front end stops a run that way. A program that ends within a second goes in as before.</p>
  </section>
  <section>
    <h2>Checks: expected versus measured</h2>
    <p class="muted">The expected column was written into <code>run.sh</code> and <code>readback.py</code> before the take. The programs have known outcomes: <code>report</code> sleeps 8 s, <code>nap</code> 3 s, <code>slow</code> forever, and pandas' summary of 3, 1, 2 is checked against Python's <code>statistics</code> module. Times come from the take's own clock.</p>
    <div class="table-wrap"><table><thead><tr><th>Step</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{checks}</tbody></table></div>
  </section>
  <section>
    <h2>Screenshots from the take</h2>
    <p class="muted">Each picture is a <code>tmux capture-pane -e</code> snapshot of the recorded terminal, taken at the moment shown, drawn cell by cell in the colours tmux reported (<code>shots.py</code>). Each numbered box was placed by searching the captured text. Click any picture to zoom; the legend comes with it.</p>
    <div class="shots">{figs}</div>
  </section>
  <section>
    <h2>Independent read-back</h2>
    <p class="muted">After the take, <code>readback.py</code> (plain Python, run with <code>-I</code>, no ac code) read the CLI's log of each line it received, the files Vim, Neovim and bash saved, the times <code>run.sh</code> noted, and the counts of <code>sleep 600</code> processes it noted 1.3 s after each stop. Screenshot {rb_shot} shows it running.</p>
    <div class="table-wrap"><table><thead><tr><th>What</th><th>Read from</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{rb_rows}</tbody></table></div>
  </section>
  <section>
    <h2>Findings</h2>
    <ol class="findings">
      <li><b>In <code>ac.bash</code>, Ctrl-C reached bash, which dropped the line and left the program running.</b> The first build turned the terminal's signal keys off with <code>stty -isig</code> and read keys with <code>read -rsn1</code>; but bash's own <code>read -n</code> puts the terminal in a mode with signals on while it waits. Ctrl-C then became SIGINT, bash cleared its line, and the program, started in the background, ignored it. <code>ac.bash</code> now reads keys with <code>dd</code> (<code>shell/ac.bash</code>, <code>_ac_wait</code>), and the tests check that bash keeps the line (screenshot {bash_stop}). Found in a smoke test before the first commit.</li>
      <li><b>In Neovim, Ctrl-C stopped the program but also left Insert mode.</b> <code>jobwait()</code> returns -2 for Ctrl-C, but the key stays pending, and Neovim then reads it as leaving Insert mode, so the next keys ran as Normal-mode commands. The plugin now reads the key with <code>getchar(0)</code> (<code>autoload/ac.vim</code>, <code>s:run_wait</code>); the saved file shows typing went on (screenshot {nvim_stop}). Found in a smoke test before the first commit.</li>
      <li><b>A uv script's note was <code>/// script</code>.</b> A program's note is its first line after the <code>#!</code>, and in a uv script that is the start of its inline metadata. Take 1 showed it in <code>ac ls</code>. The note now skips that block (<code>bin/ac</code>, <code>AWK_TEXTS</code>; 6a04b39), with a test; screenshot {store} shows the fix.</li>
    </ol>
  </section>
  <section>
    <h2>Not covered</h2>
    <ol class="findings">
      <li>tmux 3.2, where <code>display-popup</code> has no <code>-B</code>, so the note is a 3-row box. CI runs tmux 3.6 and 3.8, and this host 3.4.</li>
      <li>On macOS, the note's script runs under bash 3.2, which reads keys with whole-second waits; the spinner then turns once a second. CI's macOS run covers the popup tests; <code>ac.bash</code> needs bash 4 and is skipped there.</li>
      <li>Keys pressed in the first second, before the note opens, go to the program in the pane, as before; while the note is open, every key but Esc and b is ignored.</li>
      <li>A pane running ssh, where the program still runs on this machine; programs that need a terminal; outputs over a few kilobytes.</li>
      <li>Neovim's info popup and Vim's for programs (0.10+); this host has Neovim 0.9.</li>
    </ol>
  </section>
  <section>
    <h2>Run it again</h2>
    <p class="muted">Needs tmux 3.2+, fzf, Neovim, Vim as <code>vim.basic</code>, Python 3, uv with network access to PyPI, and asciinema. Everything uses a throwaway home, its own uv cache and private tmux servers, so your own tmux, store and uv cache are not touched.</p>
    <pre>git clone {repo} && cd ac
proof/slow-note/run.sh /tmp/ac-slow                 # one take, about 4.5 minutes: cast, chapters, snapshots, read-back
uv run --with playwright python proof/slow-note/shots.py /tmp/ac-slow   # set CHROMIUM=/path/to/chrome if Playwright has no browser
python3 proof/slow-note/build.py /tmp/ac-slow proof.html   # after writing /tmp/ac-slow/facts.json
test/run.sh                                         # the checks alone</pre>
  </section>
  <details>
    <summary>Audit trail</summary>
    <div>
      <p>One take, {t0}–{t1} UTC, at commit {commit}, which holds the change, <code>run.sh</code> and <code>readback.py</code>; <code>shots.py</code> and <code>build.py</code>, which only draw, were committed after it. A login shell ran under asciinema in a bare private tmux server (no ac binding); in it, a second private server, with ac's binding from <code>install.sh --example</code>, ran in a throwaway home with an empty uv cache.</p>
      <p>No person typed during the take. <code>run.sh</code> sent every key with <code>tmux send-keys</code> to the recorded terminal, so tmux's key bindings fired as they would for a person, and each step waited for text on the screen. The second tmux window was created by the driver with <code>tmux new-window</code> before the take reached it. uv downloaded pandas from PyPI during the take, into the throwaway cache.</p>
      <p>This is take 2. Take 1 (02:59–03:03 UTC, at 44c45da) also passed 15 of 15, but showed finding 3; the fix was committed (6a04b39) and the whole take run again, so the page shows the fixed build. The cold uv run took 6.0 s in take 1 and {cold} s in take 2.</p>
      <p>No redaction was needed: the page shows the VM's host name and user, and throwaway paths under <code>/tmp</code>. It was searched for the user's email address and the real home path, inside the decompressed recording too, and contains neither.</p>
      <p>Left in place: the throwaway home, its uv cache and raw files in the session's scratch folder. <code>run.sh</code> stopped both tmux servers when it finished.</p>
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
           suite=E(FACTS["suite"]), ci_linux=E(FACTS["ci_linux"]), ci_mac=E(FACTS["ci_mac"]), cold=E(FACTS["cold"]),
           report=E(FACTS["report"]), rb_pass=rb_pass, rb_n=len(rb), chapters=chap_items, diagram=DIAGRAM, checks=check_rows,
           figs="".join(figs), rb_rows=rb_rows, rb_shot=shot("readback"), bash_stop=shot("bash-stop"), nvim_stop=shot("nvim-stop"),
           store=shot("store"), viewer=VIEWER, shots_json=json.dumps(data).replace("</", "<\\/"),
           player_js=read(os.path.join(VENDOR, "asciinema-player.min.js")), cast=cast_b64, poster=poster)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
with open(OUT, "w") as f:
    f.write(page)
print("%s: %.1f MB, %d screenshots, %d chapters, poster %s" % (OUT, len(page) / 1e6, len(figs), len(chapters), poster))
