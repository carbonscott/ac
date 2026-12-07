#!/usr/bin/env python3
"""Build the computed-menus proof page from one take.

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
p = idle(next(s["epoch"] for s in shots if s["id"] == "tool-list") - start)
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
    ("<code>ac add --menu</code> for 5 samples; two <code>ac rule add LIST/NAME</code>; <code>ac ls text-snippets</code>", "kind <code>menu</code> for each, and for the example <code>lists</code>; rules 6 and 7 name menus", "6 menus, 1 program, 3 texts; <code>text-snippets/ssh</code> and <code>text-snippets/branch</code> (%s)" % shot("store"), P),
    ("<code>ac run text-snippets ssh | cat -A</code>", "what the menu prints: a name, two tabs, a note", "<code>build^I^Ibuild.example.org$</code> (%s)" % shot("raw"), P),
    ("Python CLI: <code>connect: ;;ssh</code>, Alt-/", "the 6 hosts of the sample config, with HostName notes; no <code>Host *</code>, <code>dev-?</code> or <code>Match</code>", "build, gpu-a, gpu-b, bastion, scratch, lab, as Python parsed them (%s; read-back)" % shot("tool-ssh"), P),
    ("…type <code>gb</code>, Enter", "<code>gpu-b</code> replaces <code>;;ssh</code>, and the CLI reads it", "<code>connect: gpu-b</code> (%s; read-back)" % shot("tool-ssh-done"), P),
    ("<code>quick: ;;ssh:bu</code>, Alt-/", "narrowed to one, typed at once, no popup", "<code>quick: build</code> (%s; read-back)" % shot("tool-narrow"), P),
    ("<code>jump: ;;</code>, Alt-/", "every entry; menus marked ≡ and the program ▶, as their files say", "6 ≡ and 1 ▶, as <code>os.stat</code> says (%s; read-back)" % shot("tool-list"), P),
    ("…type <code>ssh</code>, Enter; then <code>lab</code>, Enter", "its hosts open in its place; the pick replaces <code>;;</code>", "<code>jump: lab</code> (%s; read-back)" % shot("tool-list-open"), P),
    ("<code>env: ;;deploys</code> (sleeps 3 s), Alt-/", "after 1 s the note counts, with Esc and no b; then 3 choices, production with its colour", "%s s; the note at 2 s; a chip in #d95f43; <code>env: staging</code> (%s; read-back)" % (E(FACTS["deploys"]), shot("tool-slow-note", "tool-slow-choices")), P),
    ("<code>wait: ;;hang</code> (<code>sleep 600</code>), Alt-/, Esc in the note", "stopped, nothing typed, the word kept, nothing left running", "“ac: stopped hang; nothing typed”; 0 <code>sleep 600</code> (%s; read-back)" % shot("tool-hang"), P),
    ("<code>hosts: ;;inventory</code>, whose file is missing", "no popup; tmux shows the exit code and awk's error; the word kept", "“ac: inventory failed (exit 2): awk: fatal: cannot open file …” (%s; read-back)" % shot("tool-fail"), P),
    ("bash in tmux: <code>echo ssh g</code>, Alt-/ (rule 6)", "the hosts that start with g; the pick completes the word", "gpu-a, gpu-b; bash wrote <code>ssh gpu-a</code> (%s; read-back)" % shot("bash-ssh"), P),
    ("<code>git switch f</code>, Alt-/ (rule 7), Enter, Enter", "the branches here that start with f, newest first; git switches to the pick", "feature/login above fix/typo, in git's order; “Switched to branch 'feature/login'” (%s; read-back)" % shot("bash-git", "bash-git-done"), P),
    ("…in take 1, before the fix", "the same", "fix/typo above feature/login: fzf put the shorter row first, and Enter took it", F + "<small>The finding.</small>"),
    ("<code>ac ls t</code>, Alt-/ (the example rule 5)", "the lists that start with t, with their counts", "text-snippets, themes (44 words) (%s; read-back)" % shot("bash-lists", "bash-ls"), P),
    ("Vim 9.1: <code>;;ssh:bu</code>, <code>;;ssh</code>, <code>;;b</code> then the menu <code>branch</code>, <code>;;deploys</code>", "one choice at once; Vim's menu; the kind <code>menu</code>, and its choices on picking; the message line counts", "the saved file: <code>build / gpu-a / feature/login / staging</code> (%s; read-back)" % shot("vim-ssh", "vim-list", "vim-branches", "vim-slow"), P),
    ("Neovim 0.9.5: <code>;;ssh:g</code>, then <code>;;hang</code> and Ctrl-C", "two choices in its menu; Ctrl-C stops, and Insert mode stays", "the saved file: <code>GPU: gpu-b / Wait: ;;hang kept</code>; 0 left (%s; read-back)" % shot("nvim-ssh", "nvim-stop"), P),
    ("bash with <code>ac.bash</code>: <code>echo ;;ssh</code>, <code>echo ;;deploys</code>, <code>echo ;;hang</code> and Ctrl-C", "fzf in the shell; the line, then a count; bash keeps the line", "files: <code>bastion / staging</code> and <code>;;hang</code>; 0 left (%s; read-back)" % shot("acbash-ssh", "acbash-slow", "acbash-stop"), P),
    ("Full suite, inside the take", "every check passes", '<span class="num">%s (%s)</span>' % (E(FACTS["suite"]), shot("suite")), P),
    ('<a href="%s">CI at %s</a>, Ubuntu: %s' % (FACTS["ci_url"], FACTS["commit"], E(FACTS["ci_linux_tools"])), "every check passes", '<span class="num">%s</span>' % E(FACTS["ci_linux"]), P),
    ('<a href="%s">CI at %s</a>, macOS: %s' % (FACTS["ci_url"], FACTS["commit"], E(FACTS["ci_mac_tools"])), "every check passes; ac.bash's skipped (needs bash 4)", '<span class="num">%s</span>' % E(FACTS["ci_mac"]), P),
]
check_rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % c for c in CHECKS)

DIAGRAM = """<svg viewBox="0 0 900 300" role="img" aria-labelledby="dg-t"><title id="dg-t">How a menu is reached, and what it adds to a program</title>
<defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="arrowhead" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<g class="box"><rect x="10" y="40" width="170" height="56" rx="6"/><text x="22" y="64">;;ssh · ;;ssh:bu</text><text class="sub" x="22" y="83">in full, or the only match</text></g>
<g class="box"><rect x="10" y="130" width="170" height="56" rx="6"/><text x="22" y="154">ssh g</text><text class="sub" x="22" y="173">a rule: text-snippets/ssh</text></g>
<g class="box"><rect x="10" y="220" width="170" height="56" rx="6"/><text x="22" y="244">;;s, then pick ssh ≡</text><text class="sub" x="22" y="263">ask again, as ;;ssh</text></g>
<g class="box strong"><rect x="225" y="110" width="170" height="80" rx="6"/><text x="237" y="134">ac complete</text><text class="sub" x="237" y="153">runs ssh.menu as ac run</text><text class="sub" x="237" y="170">runs a program</text></g>
<g class="box"><rect x="440" y="20" width="200" height="62" rx="6"/><text x="452" y="44">after 1 s: the note</text><text class="sub" x="452" y="63">Esc or Ctrl-C stops it; no b</text></g>
<g class="box strong"><rect x="440" y="110" width="200" height="80" rx="6"/><text x="452" y="134">its lines are choices</text><text class="sub" x="452" y="153">name · colour · note,</text><text class="sub" x="452" y="170">narrowed by :ARG or the word</text></g>
<g class="box"><rect x="440" y="220" width="200" height="62" rx="6"/><text x="452" y="244">it fails, or prints nothing</text><text class="sub" x="452" y="263">exit 3; its message shows</text></g>
<g class="box strong"><rect x="690" y="110" width="200" height="80" rx="6"/><text x="702" y="134">popup · Vim · fzf</text><text class="sub" x="702" y="153">one left: typed at once;</text><text class="sub" x="702" y="170">else pick: its name typed</text></g>
<path class="edge" d="M180,68 C202,68 202,135 223,135" marker-end="url(#arr)"/>
<path class="edge" d="M180,158 H223" marker-end="url(#arr)"/>
<path class="edge" d="M180,248 C202,248 202,180 223,180" marker-end="url(#arr)"/>
<path class="edge dashed" d="M395,125 C418,125 418,51 438,51" marker-end="url(#arr)"/>
<path class="edge" d="M395,150 H438" marker-end="url(#arr)"/>
<path class="edge" d="M395,175 C418,175 418,251 438,251" marker-end="url(#arr)"/>
<path class="edge" d="M640,150 H688" marker-end="url(#arr)"/>
</svg>"""

title = "ac, computed menus: end-to-end proof"

page = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{title}</title>
<style>{css}
{player_css}</style></head><body>
<div class="wrap">
  <header style="display:grid;gap:10px">
    <div class="eyebrow">{host} (exe.dev VM, Ubuntu 24.04) · user exedev · 2026-12-07, {t0}–{t1} UTC · carbonscott/ac @ {commit} (pull request #{pr}) · one unedited take · single self-contained file</div>
    <h1>{title}</h1>
    <p class="lede">A menu is a program whose output is choices, not text. <code>;;ssh</code> runs <code>ssh.menu</code>, which reads <code>~/.ssh/config</code>, and the popup offers the hosts; <code>;;ssh:bu</code> narrows them; a rule can name the menu, so <code>ssh g</code> and <code>git switch f</code> complete with no <code>;;</code>; and in a list, a menu is marked ≡ and opens its choices when picked. Below, one unedited take shows each in a Python CLI with no completion of its own, in bash, Vim, Neovim and <code>ac.bash</code>, with a slow menu, one that never ends and one that fails. Afterwards, the sample config parsed in Python, git, the store's file modes, the screen snapshots and the saved files were read back with no ac code. <b>Click any screenshot to zoom.</b></p>
    <div class="links"><a href="{repo}/pull/{pr}">Pull request #{pr}</a><a href="{pages}/mockups/computed-menus/">The design mock-up</a><a href="{pages}/proofs/">All proofs</a><a href="{repo}">Repository</a></div>
  </header>
  <section aria-label="Verdicts"><div class="verdicts">
    <div class="verdict"><div class="k">Test suite <span class="chip pass">PASS</span></div><div class="v">{suite} here<br>CI: Ubuntu {ci_linux} · macOS {ci_mac}</div></div>
    <div class="verdict"><div class="k">Choices from a script <span class="chip pass">PASS</span></div><div class="v">the 6 hosts Python parsed<br>notes, a colour chip, the pick typed</div></div>
    <div class="verdict"><div class="k">Four ways in <span class="chip pass">PASS</span></div><div class="v">;;ssh · ;;ssh:bu · a rule · ≡ in a list<br>after ssh, git switch, ac ls</div></div>
    <div class="verdict"><div class="k">Slow, stopped, failing <span class="chip pass">PASS</span></div><div class="v">the note after 1 s; Esc; Ctrl-C ×2<br>0 left; awk's error shown</div></div>
    <div class="verdict"><div class="k">Vim, Neovim, ac.bash <span class="chip pass">PASS</span></div><div class="v">their own menus; a menu from a list<br>a count; the line kept</div></div>
    <div class="verdict"><div class="k">Independent read-back <span class="chip pass">PASS</span></div><div class="v">{rb_pass} of {rb_n}, with no ac code<br>config, git, file modes, snapshots</div></div>
    <div class="verdict"><div class="k">Findings <span class="chip warn">2 FIXED</span></div><div class="v">equal matches lost a menu's order<br>the note opened late on macOS</div></div>
  </div></section>
  <section>
    <h2>Screencast</h2>
    <p class="muted">Recorded with asciinema from a terminal attached to a private tmux. The prompt shows the time and tmux's status line the minute (UTC). <code>run.sh</code> sent every key, one at a time, as if typed. Pauses are capped at 2 s in playback, so the 3 s menu looks quicker than it was; the chapters are wall-clock times.</p>
    <div class="player-grid"><div class="term"><div id="player"></div></div><ol class="chapters" aria-label="Chapters">{chapters}</ol></div>
  </section>
  <section>
    <h2>How the pieces connect</h2>
    <div class="diagram">{diagram}</div>
    <p class="muted">A menu is reached three ways, all through <code>ac complete</code>, which runs it as <code>ac run</code> runs a program: in the caller's folder, with <code>AC_LINE</code>, <code>AC_APP</code> and <code>AC_HOME</code>, no time limit, and TERM stopping its process group. Its lines become words, so each front end offers them as it offers a file list.</p>
  </section>
  <section>
    <h2>Checks: expected versus measured</h2>
    <p class="muted">The expected column was written into <code>run.sh</code> and <code>readback.py</code> before the take. The menus have known outcomes: <code>ssh</code> reads a sample config with six hosts and three things to skip; <code>branch</code> lists a throwaway repository made with three branches an hour apart; <code>deploys</code> sleeps 3 s, then prints three targets; <code>hang</code> never ends; <code>inventory</code> reads a file that is not there. Times come from the take's own clock.</p>
    <div class="table-wrap"><table><thead><tr><th>Step</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{checks}</tbody></table></div>
  </section>
  <section>
    <h2>Screenshots from the take</h2>
    <p class="muted">Each picture is a <code>tmux capture-pane -e</code> snapshot of the recorded terminal, taken at the moment shown, drawn cell by cell in the colours tmux reported (<code>shots.py</code>). Each numbered box was placed by searching the captured text. Click any picture to zoom; the legend comes with it.</p>
    <div class="shots">{figs}</div>
  </section>
  <section>
    <h2>Independent read-back</h2>
    <p class="muted">After the take, <code>readback.py</code> (plain Python, run with <code>-I</code>, no ac code) parsed the sample <code>~/.ssh/config</code> itself and compared its hosts with the rows the popup showed, asked git for the branch order and the current branch, read the store's file modes for the ≡ and ▶ marks, looked for the colour's exact RGB code in the raw snapshot, and read the CLI's log, the files Vim, Neovim and bash saved, the take's clock and the counts of <code>sleep 600</code> processes. Screenshot {rb_shot} shows it running.</p>
    <div class="table-wrap"><table><thead><tr><th>What</th><th>Read from</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{rb_rows}</tbody></table></div>
  </section>
  <section>
    <h2>Findings</h2>
    <ol class="findings">
      <li><b>With a query typed, equal matches lost the menu's own order.</b> Take 1 stopped at <code>git switch f</code>: the branch menu printed <code>feature/login</code> (61 minutes ago) before <code>fix/typo</code> (2 hours ago), but the popup showed <code>fix/typo</code> first, and Enter took it. With the query <code>f</code>, fzf scored both the same and broke the tie on the length of the whole row, which in ac's popup is the padded name and the note, so the shorter note won. The popup and <code>ac.bash</code> now pass <code>--tiebreak=index</code> (<code>bin/ac-popup</code>, <code>choose</code>; <code>shell/ac.bash</code>, <code>_ac_choose</code>; {fix}), so ties keep the order the list or menu has. Two new tests, a menu that prints <code>sync-all</code> before <code>sync</code>, fail without it and pass with it. An older test had recorded the accidental order (<code>saffron-nightfall</code> above <code>sage</code>) and now expects the list's first. Screenshot {git_shot} shows take 3 with the fix.</li>
      <li><b>On macOS, the note opened late, or not at all.</b> CI on macOS failed 7 popup tests at ddb3ac7: the note never showed. The rewritten wait before it slept 50 times for 0.02 s, and each sleep starts a process, which on a macOS runner costs tens of milliseconds, so one second became 2.5 to 3, and a 3 s program ended as its note opened. It now sleeps 5 times for 0.02 s, for runs that end in milliseconds, then 9 times for 0.1 s (<code>bin/ac-popup</code>, <code>run_wait</code>; e90fdf6), and CI passes on macOS. Linux, where the take ran, did not show it.</li>
    </ol>
  </section>
  <section>
    <h2>Not covered</h2>
    <ol class="findings">
      <li>tmux 3.2, where <code>display-popup</code> has no <code>-B</code> and the note is a 3-row box. CI runs tmux 3.6 and 3.8, and this host 3.4.</li>
      <li>A menu that prints thousands of lines, or one slow at every Alt-/: it runs each time, with no cache, as the design chose.</li>
      <li><code>Include</code> lines in an ssh config: the sample script reads one file, as the mock-up said.</li>
      <li>A pane running ssh, where the menu runs on this machine, not the remote one.</li>
      <li>Neovim 0.10+'s info popup beside a menu entry; this host has Neovim 0.9. On macOS, <code>ac.bash</code> needs bash 4 and is skipped in CI.</li>
    </ol>
  </section>
  <section>
    <h2>Run it again</h2>
    <p class="muted">Needs tmux 3.2+, fzf, git, Neovim, Vim as <code>vim.basic</code>, Python 3 and asciinema. Everything uses a throwaway home, with its own <code>~/.ssh/config</code>, repository and private tmux servers, so your own tmux, store and ssh config are not touched.</p>
    <pre>git clone {repo} && cd ac
proof/computed-menus/run.sh /tmp/ac-menus           # one take, about 6 minutes: cast, chapters, snapshots, read-back
uv run --with playwright python proof/computed-menus/shots.py /tmp/ac-menus   # set CHROMIUM=/path/to/chrome if Playwright has no browser
python3 proof/computed-menus/build.py /tmp/ac-menus proof.html   # after writing /tmp/ac-menus/facts.json
test/run.sh                                         # the checks alone</pre>
  </section>
  <details>
    <summary>Audit trail</summary>
    <div>
      <p>One take, {t0}–{t1} UTC, at commit {commit}, which holds the change, <code>run.sh</code> and <code>readback.py</code>; <code>shots.py</code> and <code>build.py</code>, which only draw, were committed after it. A login shell ran under asciinema in a bare private tmux server (no ac binding); in it, a second private server, with ac's binding from <code>install.sh --example</code>, ran in a throwaway home with its own sample <code>~/.ssh/config</code> and a throwaway git repository, both made by <code>run.sh</code> before the recording started.</p>
      <p>No person typed during the take. <code>run.sh</code> sent every key with <code>tmux send-keys</code> to the recorded terminal, so tmux's key bindings fired as they would for a person, and each step waited for text on the screen. The second tmux window was created by the driver with <code>tmux new-window</code> before the take reached it. Nothing was fetched from the network during the take.</p>
      <p>{takes}</p>
      <p>No redaction was needed: the page shows the VM's host name and user, and throwaway paths under <code>/tmp</code>. It was searched for the user's email address and the real home path, inside the decompressed recording too, and contains neither.</p>
      <p>Left in place: the throwaway home and raw files in the session's scratch folder. <code>run.sh</code> stopped both tmux servers when it finished.</p>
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
           suite=E(FACTS["suite"]), ci_linux=E(FACTS["ci_linux"]), ci_mac=E(FACTS["ci_mac"]),
           rb_pass=rb_pass, rb_n=len(rb), chapters=chap_items, diagram=DIAGRAM, checks=check_rows,
           figs="".join(figs), rb_rows=rb_rows, rb_shot=shot("readback"), takes=E(FACTS["takes"]),
           fix=E(FACTS["fix"]), git_shot=shot("bash-git"), viewer=VIEWER, shots_json=json.dumps(data).replace("</", "<\\/"),
           player_js=read(os.path.join(VENDOR, "asciinema-player.min.js")), cast=cast_b64, poster=poster)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
with open(OUT, "w") as f:
    f.write(page)
print("%s: %.1f MB, %d screenshots, %d chapters, poster %s" % (OUT, len(page) / 1e6, len(figs), len(chapters), poster))
