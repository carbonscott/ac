#!/usr/bin/env python3
"""Build the proof page from one run.

    python3 build.py RUN_DIR OUT.html

RUN_DIR holds what run.sh recorded (demo.cast, chapters.txt, readback.json)
and what shots.py drew (png/, shots.json). The page is one file that works
offline: player, recording, screenshots and data are inlined."""
import base64, gzip, html, json, os, sys

RUN, OUT = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))
VENDOR = os.path.join(HERE, "..", "vendor")
E = html.escape

# Facts from this run that the files above do not hold.
COMMIT = "cb06a1c"
LATER = "11803fc"
REPO = "https://github.com/carbonscott/ac"
PAGES = "https://carbonscott.github.io/ac"
CI_GOOD = "https://github.com/carbonscott/ac/actions/runs/47594960858"
CI_FIRST = "https://github.com/carbonscott/ac/actions/runs/47593201886"
HOST = "indigo-galaxy"
CAST_LAG = 0.5   # asciinema's header time is rounded down; marks measured 0.45 s late

def read(p, mode="r"):
    with open(p, mode) as f:
        return f.read()

# --- recording, with chapter marks ------------------------------------------
lines = read(os.path.join(RUN, "demo.cast")).splitlines()
head = json.loads(lines[0])
events = [json.loads(l) for l in lines[1:]]
chapters = []
for l in read(os.path.join(RUN, "chapters.txt")).splitlines():
    t, label = l.split("\t")
    if label != "End":
        chapters.append((max(0.0, float(t) - head["timestamp"] - CAST_LAG), float(t), label))
marks = [[round(t, 3), "m", label] for t, _, label in chapters]
events = sorted(events + marks, key=lambda e: e[0])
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

def hms(epoch):
    import time
    return time.strftime("%H:%M:%S", time.gmtime(epoch))

shots = json.loads(read(os.path.join(RUN, "shots.json")))
poster = idle(next(s["epoch"] for s in shots if s["id"] == "tool-fuzzy") - start)
poster = "npt:%d:%02d" % (poster // 60, poster % 60)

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
def shot(name):
    return '<a href="#shot-%02d">%d</a>' % (N[name], N[name])

# --- read-back ----------------------------------------------------------------
def show(v):
    if isinstance(v, str):
        return "<code>%s</code>" % E(v.replace("\n", "\\n"))
    if isinstance(v, list):
        return ", ".join("<code>%s</code>" % E(str(x)) for x in v)
    return '<span class="mono">%s</span>' % E(str(v))
rb = json.loads(read(os.path.join(RUN, "readback.json")))
rb_rows = "".join('<tr><td>%s</td><td class="mono">%s</td><td>%s</td><td>%s</td><td><span class="chip %s">%s</span></td></tr>'
                  % (E(r["what"]), E(r["tool"]), show(r["expected"]), show(r["measured"]),
                     "pass" if r["ok"] else "fail", "PASS" if r["ok"] else "FAIL") for r in rb)
rb_pass = sum(r["ok"] for r in rb)

# --- checks -------------------------------------------------------------------
P, F = '<span class="chip pass">PASS</span>', '<span class="chip warn">FIXED</span>'
CHECKS = [
    ("Install into a throwaway home: <code>install.sh --example</code>", "both commands linked, the store created, one tmux line, both plugins", "as expected, ending “Done.” (screenshot %s)" % shot("install"), P),
    ("The store: <code>ac rules</code>, <code>ac ls</code>", "3 rules; lists bg (2 words) and themes (44)", "3 rules; bg 2, themes 44 (%s)" % shot("store"), P),
    ("<code>ac add themes harbour-night '#225588' dark, mine</code>", "the row is added and offered at once", "“added harbour-night to themes”; the next Alt-/ offered it (%s, %s)" % (shot("store"), shot("bash-one")), P),
    ("bash in tmux: <code>TERM_THEME=harb</code>, Alt-/", "one match, typed at once, no popup", "<code>harbour-night</code> typed; no popup drawn (%s)" % shot("bash-one"), P),
    ("bash in tmux: <code>BG_COLOR=\"</code>, after a quote", "a popup at the word's column, 2 rows with notes", "popup's left edge on the word's column; picked <code>light</code> (%s)" % shot("bash-popup"), P),
    ("Throwaway CLI: <code>theme </code>, Alt-/", "all 44 themes, with colour chips and notes", "44 matches, 8 rows shown (%s)" % shot("tool-popup"), P),
    ("Fuzzy query <code>light coa</code>", "both terms match, notes included", "5 rows, coastal-linen first (%s)" % shot("tool-fuzzy"), P),
    ("Enter in the popup", "the rest of the word typed; the CLI reads the whole line", "mytool read <code>theme coastal-linen</code> (%s)" % shot("tool-typed"), P),
    ("One match: <code>theme sonoran-d</code>", "typed at once", "<code>theme sonoran-dusk</code> (%s)" % shot("tool-norule"), P),
    ("No rule covers <code>hello</code>", "a message; nothing typed", "“ac: nothing to complete here”; mytool read <code>hello</code> (%s)" % shot("tool-norule"), P),
    ("Esc in the popup", "nothing typed", "mytool read <code>theme </code> (read-back)", P),
    ("The cursor on the pane's last row", "the popup opens above, at the word's column", "popup on rows 16–27, cursor on row 28 (%s)" % shot("tool-bottom"), P),
    ("A split pane, mytool on the right", "the popup under the word in that pane", "left edge at the word's column, pane column 14 (%s)" % shot("split"), P),
    ("Neovim 0.9.5: <code>TERM_THEME=me</code>, Alt-/", "Vim's menu with notes, no popup, Insert mode kept", "2 rows with notes; “-- INSERT --” (%s)" % shot("nvim-menu"), P),
    ("Neovim, Normal mode, after <code>l</code>", "appends after the cursor, then completes", "<code>BG_COLOR=light</code>, now in Insert mode (%s)" % shot("nvim-normal"), P),
    ("Vim 9.1 (vim.basic): <code>TERM_THEME=sil</code>", "the same menu", "2 rows with notes; Ctrl-N gave silver-point-light (%s)" % shot("vim-menu"), P),
    ("bash outside tmux, <code>shell/ac.bash</code>", "fzf in place of the prompt, the line in view; the pick lands", "fzf's input line reads <code>export TERM_THEME=silver-point-l</code>; the variable is silver-point-light (%s)" % shot("outside"), P),
    ("Lookup time, 100 lookups for each of 3 inputs (outside the recording)", "under 50 ms each, so the key feels instant", '<span class="num">about 14 ms each, starting the process included</span>', P),
    ("Full suite on this host", "114 checks, 0 failed", '<span class="num">67 + 19 + 28 passed (%s)</span>' % shot("suite"), P),
    ('<a href="%s">CI at %s</a>, Ubuntu: bash 5.3, tmux 3.6, fzf 0.67, Neovim 0.11.6, Vim 9.1' % (CI_GOOD, COMMIT), "114 checks, 0 failed", '<span class="num">114 passed</span>', P),
    ('<a href="%s">CI at %s</a>, macOS: bash 3.2, tmux 3.8, fzf 0.75, Neovim 0.12.6, Vim 9.1' % (CI_GOOD, COMMIT), "all pass; the bash 4 binding's 4 checks skipped", '<span class="num">110 passed, 1 skip line</span>', P),
    ('<a href="%s">First CI run</a>, at 39cba17, macOS' % CI_FIRST, "all pass", "2 end-to-end checks failed: they read fzf before it had drawn", F + "<small>Finding 2.</small>"),
    ("bash outside tmux, take 2 of this proof", "the line stays in view while fzf is open", "the line vanished", F + "<small>Finding 1.</small>"),
]
check_rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % c for c in CHECKS)

chap_items = "".join('<li><button type="button" data-marker="%d"><span class="t">%s</span><span>%s</span></button></li>'
                     % (i, hms(wall), E(label)) for i, (t, wall, label) in enumerate(chapters))

DIAGRAM = """<svg viewBox="0 0 900 330" role="img" aria-labelledby="dg-t">
<title id="dg-t">Alt-/ reaches ac three ways: through tmux to Vim's menu or to a popup, or through bash's own binding. All three ask ac complete, which reads only ac's own store.</title>
<defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="arrowhead" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<g class="box strong"><rect x="10" y="40" width="160" height="56" rx="6"/><text x="22" y="64">Alt-/ in tmux</text><text class="sub" x="22" y="83">any pane</text></g>
<g class="box strong"><rect x="10" y="244" width="160" height="56" rx="6"/><text x="22" y="268">Alt-/ in bash</text><text class="sub" x="22" y="287">no tmux</text></g>
<g class="box"><rect x="220" y="40" width="200" height="56" rx="6"/><text x="232" y="64">ac.tmux key binding</text><text class="sub" x="232" y="83">looks at the pane's command</text></g>
<g class="box"><rect x="480" y="10" width="210" height="62" rx="6"/><text x="492" y="34">plugin/ac.vim</text><text class="sub" x="492" y="53">Vim's own menu, complete()</text></g>
<g class="box"><rect x="480" y="112" width="210" height="80" rx="6"/><text x="492" y="136">bin/ac-popup</text><text class="sub" x="492" y="155">capture-pane: text before cursor</text><text class="sub" x="492" y="173">fzf popup, then send-keys -l</text></g>
<g class="box"><rect x="480" y="240" width="210" height="62" rx="6"/><text x="492" y="264">shell/ac.bash</text><text class="sub" x="492" y="283">bind -x; fzf in the line</text></g>
<g class="box strong"><rect x="740" y="112" width="150" height="62" rx="6"/><text x="752" y="136">ac complete</text><text class="sub" x="752" y="155">the one brain</text></g>
<g class="box"><rect x="740" y="232" width="150" height="80" rx="6"/><text x="752" y="256">~/.config/ac</text><text class="sub" x="752" y="275">rules, lists/*.tsv</text><text class="sub" x="752" y="293">edited by ac add/rm</text></g>
<path class="edge" d="M170,68 H218" marker-end="url(#arr)"/>
<path class="edge" d="M420,60 C450,60 450,41 478,41" marker-end="url(#arr)"/><text class="lbl" x="428" y="30">vim, nvim</text>
<path class="edge" d="M420,80 C450,80 450,150 478,150" marker-end="url(#arr)"/><text class="lbl" x="424" y="128">any other</text>
<path class="edge" d="M170,272 H478" marker-end="url(#arr)"/>
<path class="edge" d="M690,41 C720,41 720,130 738,130" marker-end="url(#arr)"/>
<path class="edge" d="M690,152 H738" marker-end="url(#arr)"/>
<path class="edge" d="M690,271 C720,271 720,160 738,160" marker-end="url(#arr)"/>
<path class="edge dashed" d="M815,174 V230" marker-end="url(#arr)"/><text class="lbl" x="822" y="207">reads</text>
</svg>"""

CSS = r"""
:root{--bg:#F4F6F8;--surface:#FFFFFF;--fg:#141A22;--muted:#566170;--line:#D8DEE6;--accent:#1D5BB8;--pass:#1B7442;--warn:#9A5600;--fail:#B42318;--code:#EBEFF4;--term:#0B0F14;
--sans:"IBM Plex Sans","Segoe UI",system-ui,sans-serif;--mono:"IBM Plex Mono",ui-monospace,Menlo,Consolas,monospace}
@media (prefers-color-scheme:dark){:root{--bg:#0D1116;--surface:#141A21;--fg:#E3E8EE;--muted:#98A3B1;--line:#28313C;--accent:#7DB0FF;--pass:#5DC98C;--warn:#E2A54C;--fail:#FF7A6B;--code:#1A2129;--term:#05080B;color-scheme:dark}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.6 var(--sans)}
.wrap{max-width:1120px;margin:0 auto;padding-block:28px 56px;padding-left:max(16px,env(safe-area-inset-left,0px));padding-right:max(16px,env(safe-area-inset-right,0px));display:grid;gap:40px}
section{display:grid;gap:14px;min-width:0}
h1,h2{font-weight:600;line-height:1.2;text-wrap:balance;margin:0}
h1{font-size:2rem;letter-spacing:-.01em}h2{font-size:1.3rem}
p{margin:0;max-width:72ch}
.eyebrow{font:500 .78rem/1.4 var(--mono);color:var(--muted);letter-spacing:.04em;text-transform:uppercase}
.lede{font-size:1.08rem}.muted{color:var(--muted)}
.links{display:flex;flex-wrap:wrap;gap:8px 18px;font-size:.92rem}
code,.mono{font-family:var(--mono);font-size:.86em}code{background:var(--code);padding:.1em .35em;border-radius:4px;overflow-wrap:anywhere}
a{color:var(--accent)}
.verdicts{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:12px}
.verdict{background:var(--surface);border:1px solid var(--line);border-radius:8px;padding:14px 16px;display:grid;gap:6px;align-content:start}
.verdict .k{font-weight:600;display:flex;justify-content:space-between;gap:8px;align-items:baseline}
.verdict .v{font-family:var(--mono);font-size:.84rem;color:var(--muted);font-variant-numeric:tabular-nums}
.chip{font:600 .72rem/1 var(--mono);letter-spacing:.06em;padding:4px 7px;border-radius:4px;border:1px solid currentColor;white-space:nowrap}
.chip.pass{color:var(--pass)}.chip.warn{color:var(--warn)}.chip.fail{color:var(--fail)}
.term{background:var(--term);border-radius:8px;overflow:hidden;border:1px solid var(--line)}
.player-grid{display:grid;grid-template-columns:minmax(0,1fr) 280px;gap:16px;align-items:start}
@media (max-width:900px){.player-grid{grid-template-columns:minmax(0,1fr)}}
.chapters{list-style:none;margin:0;padding:0;display:grid;gap:2px;max-height:640px;overflow-y:auto}
.chapters button{width:100%;text-align:left;background:none;border:0;border-radius:6px;padding:6px 8px;color:var(--fg);font:.86rem/1.35 var(--sans);cursor:pointer;display:grid;grid-template-columns:64px 1fr;gap:8px}
.chapters button:hover{background:var(--code)}
.chapters button:focus-visible,.zoom:focus-visible,.lb button:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.chapters .t{font-family:var(--mono);color:var(--muted);font-variant-numeric:tabular-nums}
.table-wrap{overflow-x:auto;border:1px solid var(--line);border-radius:8px;background:var(--surface)}
table{border-collapse:collapse;width:100%;font-size:.9rem}
th,td{text-align:left;vertical-align:top;padding:10px 12px;border-bottom:1px solid var(--line)}
tr:last-child td{border-bottom:0}
th{font:500 .75rem/1.3 var(--mono);text-transform:uppercase;letter-spacing:.05em;color:var(--muted);white-space:nowrap}
td small{color:var(--muted);display:block;margin-top:4px}
.num{font-family:var(--mono);font-size:.9em;font-variant-numeric:tabular-nums}
.diagram{overflow-x:auto;border:1px solid var(--line);border-radius:8px;background:var(--surface);padding:12px}
.diagram svg{display:block;width:100%;min-width:680px;height:auto;font:13px var(--sans)}
.diagram .box rect{fill:var(--bg);stroke:var(--line);stroke-width:1.2}.diagram .box.strong rect{stroke:var(--accent);stroke-width:1.6}
.diagram text{fill:var(--fg);font-weight:600}.diagram text.sub,.diagram text.lbl{fill:var(--muted);font-weight:400;font-size:12px}
.diagram .edge{fill:none;stroke:var(--muted);stroke-width:1.4}.diagram .edge.dashed{stroke-dasharray:4 3}.diagram .arrowhead{fill:var(--muted)}
.shots{display:grid;gap:30px}
figure{margin:0;display:grid;gap:8px;min-width:0}
.zoom{position:relative;display:block;padding:0;border:0;background:none;cursor:zoom-in;border-radius:6px}
.zoom img{display:block;width:100%;height:auto;border-radius:6px;border:1px solid var(--line);background:#fff}
.zoom-hint{position:absolute;top:10px;right:10px;background:rgba(20,26,34,.82);color:#fff;font:600 .78rem/1 var(--sans);padding:7px 10px;border-radius:6px;opacity:0;transition:opacity .15s}
.zoom:hover .zoom-hint,.zoom:focus-visible .zoom-hint{opacity:1}
@media (hover:none){.zoom-hint{opacity:1}}
figcaption{font-size:.86rem;color:var(--muted)}figcaption b{color:var(--fg);font-family:var(--mono);font-size:.92em}
.findings{margin:0;padding-left:1.3em;display:grid;gap:14px;max-width:80ch}.findings li::marker{color:var(--muted);font-family:var(--mono)}
pre{margin:0;background:var(--code);border-radius:8px;padding:14px 16px;overflow-x:auto;font:.84rem/1.55 var(--mono)}
details{border-top:1px solid var(--line);padding-top:14px}details summary{cursor:pointer;font-weight:600}
details>div{display:grid;gap:10px;margin-top:12px;max-width:80ch}

/* zoom viewer */
.lb{position:fixed;inset:0;z-index:50;background:#0b0e12;color:#e6e9ee;display:grid;grid-template-rows:auto minmax(0,1fr);font-family:var(--sans)}
.lb[hidden]{display:none}
.lb-top{display:flex;flex-wrap:wrap;gap:8px 16px;align-items:center;justify-content:space-between;padding:10px max(14px,env(safe-area-inset-right,0px)) 10px max(14px,env(safe-area-inset-left,0px));border-bottom:1px solid #2a313b}
.lb-title{font-weight:600;font-size:1rem;min-width:0}.lb-title b{font-family:var(--mono);color:#9aa6b4;margin-right:6px}
.lb-tools{display:flex;gap:6px;align-items:center;flex-wrap:wrap}
.lb button{min-width:36px;height:36px;padding:0 10px;border-radius:6px;border:1px solid #3a4350;background:#1a1f27;color:#e6e9ee;font:600 .86rem/1 var(--sans);cursor:pointer}
.lb button:hover{background:#252c36}
.lb-pct{font:.82rem var(--mono);color:#9aa6b4;min-width:4.2em;text-align:center}
.lb-sep{width:1px;height:24px;background:#3a4350;margin:0 4px}
.lb-body{display:grid;grid-template-columns:minmax(0,1fr) 330px;min-height:0}
.lb-stage{position:relative;overflow:auto;display:flex;touch-action:none;cursor:grab;background:#0b0e12;overscroll-behavior:contain}
.lb-stage.drag{cursor:grabbing}
.lb-canvas{position:relative;margin:auto;flex:none}
.lb-canvas img{display:block;width:100%;height:100%;user-select:none;-webkit-user-drag:none}
.lb-flash{position:absolute;border:3px solid #fff;border-radius:6px;pointer-events:none;opacity:0}
.lb-flash.on{animation:flash 1.3s ease-out}
@keyframes flash{0%{opacity:1;box-shadow:0 0 0 0 rgba(255,255,255,.7)}100%{opacity:0;box-shadow:0 0 0 18px rgba(255,255,255,0)}}
@media (prefers-reduced-motion:reduce){.lb-flash.on{animation:none;opacity:1}}
.lb-side{overflow:auto;padding:16px 18px;border-left:1px solid #2a313b;display:grid;gap:14px;align-content:start}
.lb-prov{font:.8rem/1.45 var(--mono);color:#9aa6b4}
.lb-legend{list-style:none;margin:0;padding:0;display:grid;gap:6px}
.lb-legend button{width:100%;height:auto;min-height:44px;text-align:left;display:grid;grid-template-columns:24px 1fr;gap:10px;align-items:start;padding:9px 10px;font:400 .92rem/1.4 var(--sans)}
.lb-legend button.cur{border-color:#8fa3bb;background:#222a35}
.lb-legend .d{width:24px;height:24px;border-radius:50%;background:var(--c);color:#111;font:700 .8rem/24px var(--sans);text-align:center}
.lb-legend .tag{display:block;font-weight:600;color:#fff;margin-bottom:2px}
.lb-hint{font-size:.8rem;color:#8a95a3;margin:0}
@media (max-width:820px){.lb-body{grid-template-columns:minmax(0,1fr);grid-template-rows:minmax(0,1fr) auto}.lb-side{border-left:0;border-top:1px solid #2a313b;max-height:40vh;padding:12px 14px}.lb-hint{display:none}}
"""

VIEWER = r"""
<div class="lb" id="lb" hidden role="dialog" aria-modal="true" aria-labelledby="lb-title">
  <div class="lb-top">
    <div class="lb-title"><b id="lb-n"></b><span id="lb-title"></span></div>
    <div class="lb-tools">
      <button type="button" data-z="out" aria-label="Zoom out">−</button>
      <span class="lb-pct" id="lb-pct" aria-live="polite"></span>
      <button type="button" data-z="in" aria-label="Zoom in">+</button>
      <button type="button" data-z="fit">Fit</button>
      <button type="button" data-z="1">100%</button>
      <button type="button" data-z="2">200%</button>
      <span class="lb-sep"></span>
      <button type="button" data-nav="-1" aria-label="Previous screenshot">‹</button>
      <button type="button" data-nav="1" aria-label="Next screenshot">›</button>
      <button type="button" data-close aria-label="Close">✕</button>
    </div>
  </div>
  <div class="lb-body">
    <div class="lb-stage" id="lb-stage"><div class="lb-canvas" id="lb-canvas"><img id="lb-img" alt=""><div class="lb-flash" id="lb-flash"></div></div></div>
    <aside class="lb-side">
      <div class="lb-prov" id="lb-prov"></div>
      <ol class="lb-legend" id="lb-legend"></ol>
      <p class="lb-hint">Click a numbered line to zoom to its box. Drag to move. Ctrl+wheel, pinch, + and − zoom; 0 fits; ← → change picture; Esc closes.</p>
    </aside>
  </div>
</div>
<script>
(function () {
  var SHOTS = JSON.parse(document.getElementById("shots-data").textContent);
  var lb = document.getElementById("lb"), stage = document.getElementById("lb-stage"), canvas = document.getElementById("lb-canvas"),
      img = document.getElementById("lb-img"), flash = document.getElementById("lb-flash"), pct = document.getElementById("lb-pct"),
      legend = document.getElementById("lb-legend");
  var cur = -1, z = 1, atFit = true, back = null;
  function size() { var s = SHOTS[cur]; return { w: s.w / 2, h: s.h / 2 }; }            // CSS px at 100%
  function fitZ() { var n = size(); return Math.min((stage.clientWidth - 16) / n.w, (stage.clientHeight - 16) / n.h, 2); }
  function clamp(v) { return Math.max(Math.min(fitZ(), 0.25), Math.min(4, v)); }
  function zoom(nz, cx, cy) {
    var n = size();
    if (cx == null) { cx = stage.clientWidth / 2; cy = stage.clientHeight / 2; }
    var px = (stage.scrollLeft + cx - canvas.offsetLeft) / z, py = (stage.scrollTop + cy - canvas.offsetTop) / z;
    z = clamp(nz); atFit = Math.abs(z - fitZ()) < 0.001;
    canvas.style.width = n.w * z + "px"; canvas.style.height = n.h * z + "px";
    stage.scrollLeft = px * z + canvas.offsetLeft - cx; stage.scrollTop = py * z + canvas.offsetTop - cy;
    pct.textContent = Math.round(z * 100) + "%";
  }
  function fit() { zoom(fitZ()); stage.scrollLeft = 0; stage.scrollTop = 0; atFit = true; }
  function toBox(i) {
    var r = SHOTS[cur].legend[i].rect.map(function (v) { return v / 2; }), n = size();
    zoom(Math.min(3, stage.clientWidth * 0.8 / r[2], stage.clientHeight * 0.7 / r[3]));
    stage.scrollLeft = (r[0] + r[2] / 2) * z + canvas.offsetLeft - stage.clientWidth / 2;
    stage.scrollTop = (r[1] + r[3] / 2) * z + canvas.offsetTop - stage.clientHeight / 2;
    flash.style.cssText = "left:" + (r[0] / n.w * 100) + "%;top:" + (r[1] / n.h * 100) + "%;width:" + (r[2] / n.w * 100) + "%;height:" + (r[3] / n.h * 100) + "%";
    flash.classList.remove("on"); void flash.offsetWidth; flash.classList.add("on");
    legend.querySelectorAll("button").forEach(function (b, k) { b.classList.toggle("cur", k === i); });
  }
  function show(i) {
    cur = (i + SHOTS.length) % SHOTS.length;
    var s = SHOTS[cur], src = document.querySelector('.zoom[data-i="' + cur + '"] img');
    img.src = src.src; img.alt = src.alt;
    document.getElementById("lb-n").textContent = String(s.n).padStart(2, "0");
    document.getElementById("lb-title").textContent = s.title;
    document.getElementById("lb-prov").textContent = s.prov;
    legend.innerHTML = "";
    s.legend.forEach(function (l, k) {
      var li = document.createElement("li"), b = document.createElement("button"), d = document.createElement("span"), t = document.createElement("span"), g = document.createElement("span");
      b.type = "button"; d.className = "d"; d.style.setProperty("--c", l.color); d.textContent = l.n;
      g.className = "tag"; g.textContent = l.tag; t.appendChild(g); t.appendChild(document.createTextNode(l.text));
      b.appendChild(d); b.appendChild(t); b.addEventListener("click", function () { toBox(k); });
      li.appendChild(b); legend.appendChild(li);
    });
    z = 1; fit();
    history.replaceState(null, "", "#shot-" + String(s.n).padStart(2, "0"));
  }
  function open(i) { back = document.activeElement; lb.hidden = false; document.body.style.overflow = "hidden"; show(i); lb.querySelector("[data-close]").focus(); }
  function close() { lb.hidden = true; document.body.style.overflow = ""; history.replaceState(null, "", location.pathname + location.search); if (back) back.focus(); }
  document.querySelectorAll(".zoom").forEach(function (b) { b.addEventListener("click", function () { open(Number(b.dataset.i)); }); });
  lb.querySelector("[data-close]").addEventListener("click", close);
  lb.querySelectorAll("[data-nav]").forEach(function (b) { b.addEventListener("click", function () { show(cur + Number(b.dataset.nav)); }); });
  lb.querySelectorAll("[data-z]").forEach(function (b) { b.addEventListener("click", function () {
    var v = b.dataset.z; if (v === "fit") fit(); else if (v === "in") zoom(z * 1.25); else if (v === "out") zoom(z / 1.25); else zoom(Number(v));
  }); });
  document.addEventListener("keydown", function (e) {
    if (lb.hidden) return;
    var k = e.key;
    if (k === "Escape") close(); else if (k === "ArrowRight") show(cur + 1); else if (k === "ArrowLeft") show(cur - 1);
    else if (k === "+" || k === "=") zoom(z * 1.25); else if (k === "-") zoom(z / 1.25); else if (k === "0") fit(); else if (k === "1") zoom(1); else return;
    e.preventDefault();
  });
  lb.addEventListener("keydown", function (e) {               // keep Tab inside the viewer
    if (e.key !== "Tab") return;
    var f = lb.querySelectorAll("button"), a = f[0], b = f[f.length - 1];
    if (e.shiftKey && document.activeElement === a) { b.focus(); e.preventDefault(); } else if (!e.shiftKey && document.activeElement === b) { a.focus(); e.preventDefault(); }
  });
  stage.addEventListener("wheel", function (e) {
    if (!(e.ctrlKey || e.metaKey)) return;
    e.preventDefault(); var s = stage.getBoundingClientRect(); zoom(z * Math.exp(-e.deltaY * 0.0025), e.clientX - s.left, e.clientY - s.top);
  }, { passive: false });
  var pts = new Map(), pinch = null;
  function dist(a, b) { return Math.hypot(a.x - b.x, a.y - b.y); }
  stage.addEventListener("pointerdown", function (e) {
    if (e.pointerType === "mouse" && e.button !== 0) return;
    stage.setPointerCapture(e.pointerId); pts.set(e.pointerId, { x: e.clientX, y: e.clientY }); stage.classList.add("drag");
    if (pts.size === 2) { var p = Array.from(pts.values()); pinch = { d: dist(p[0], p[1]), z: z }; }
  });
  stage.addEventListener("pointermove", function (e) {
    var p = pts.get(e.pointerId); if (!p) return;
    if (pts.size === 1) { stage.scrollLeft -= e.clientX - p.x; stage.scrollTop -= e.clientY - p.y; }
    p.x = e.clientX; p.y = e.clientY;
    if (pts.size === 2 && pinch) { var q = Array.from(pts.values()), s = stage.getBoundingClientRect();
      zoom(pinch.z * dist(q[0], q[1]) / pinch.d, (q[0].x + q[1].x) / 2 - s.left, (q[0].y + q[1].y) / 2 - s.top); }
  });
  function up(e) { pts.delete(e.pointerId); if (pts.size < 2) pinch = null; if (!pts.size) stage.classList.remove("drag"); }
  stage.addEventListener("pointerup", up); stage.addEventListener("pointercancel", up);
  stage.addEventListener("dblclick", function (e) { var s = stage.getBoundingClientRect(); if (atFit) zoom(Math.max(2, fitZ() * 2), e.clientX - s.left, e.clientY - s.top); else fit(); });
  window.addEventListener("resize", function () { if (!lb.hidden && atFit) fit(); });
  function fromHash() {                                       // #shot-05 opens screenshot 5
    var m = /^#shot-(\d+)$/.exec(location.hash);
    if (m && Number(m[1]) >= 1 && Number(m[1]) <= SHOTS.length) { if (lb.hidden) open(Number(m[1]) - 1); else show(Number(m[1]) - 1); }
  }
  window.addEventListener("hashchange", fromHash); fromHash();
})();
</script>
"""

title = "ac, anywhere autocomplete: end-to-end proof"
page = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{title}</title>
<style>{css}
{player_css}</style></head><body>
<div class="wrap">
  <header style="display:grid;gap:10px">
    <div class="eyebrow">{host} (exe.dev VM, Ubuntu 24.04) · user exedev · 2026-12-06, {t0}–{t1} UTC · carbonscott/ac @ {commit} · one unedited take · single self-contained file</div>
    <h1>{title}</h1>
    <p class="lede">One key, Alt-/, completes the word at the cursor from <code>ac</code>'s own word lists. It works in bash, in Vim and Neovim, and in a throwaway CLI with no completion of its own. Below: one unedited take of all of it in a real tmux, 16 annotated screenshots from that take, a read-back of what each program received, and the test suite here and in CI. <b>Click any screenshot to zoom.</b></p>
    <div class="links"><a href="{repo}">Repository</a><a href="{pages}/mockups/anywhere-autocomplete/">The design mock-up</a><a href="{pages}/proofs/">All proofs</a></div>
  </header>

  <section aria-label="Verdicts"><div class="verdicts">
    <div class="verdict"><div class="k">Test suite <span class="chip pass">PASS</span></div><div class="v">114 of 114 on this host<br>CI: Ubuntu 114 · macOS 110 + bash 4 skip</div></div>
    <div class="verdict"><div class="k">Any CLI, by tmux popup <span class="chip pass">PASS</span></div><div class="v">fuzzy pick · one match · no rule<br>Esc · bottom row · split pane</div></div>
    <div class="verdict"><div class="k">bash <span class="chip pass">PASS</span></div><div class="v">in tmux: popup or direct<br>outside tmux: ac.bash, fzf in line</div></div>
    <div class="verdict"><div class="k">Vim and Neovim <span class="chip pass">PASS</span></div><div class="v">Vim's own menu, with notes<br>Insert mode kept · Normal mode appends</div></div>
    <div class="verdict"><div class="k">Its own store <span class="chip pass">PASS</span></div><div class="v">ac add, and the next Alt-/ offers it<br>no other program's config read</div></div>
    <div class="verdict"><div class="k">Independent read-back <span class="chip pass">PASS</span></div><div class="v">{rb_pass} of {rb_n}, with no ac code<br>history, logs, saved files, TSV</div></div>
    <div class="verdict"><div class="k">Findings <span class="chip warn">4 FIXED</span></div><div class="v">bash line hidden under fzf<br>test race on macOS · 2 doc slips</div></div>
  </div></section>

  <section>
    <h2>Screencast</h2>
    <p class="muted">Recorded with asciinema from a terminal attached to a private tmux. The prompt shows the time and tmux's status line shows the minute (UTC). Keys were sent by <code>run.sh</code> one at a time, as if typed. Pauses are capped at 2 s in playback. Chapters are wall-clock times.</p>
    <div class="player-grid"><div class="term"><div id="player"></div></div><ol class="chapters" aria-label="Chapters">{chapters}</ol></div>
  </section>

  <section>
    <h2>How the pieces connect</h2>
    <div class="diagram">{diagram}</div>
  </section>

  <section>
    <h2>Checks: expected versus measured</h2>
    <p class="muted">The expected column was written into <code>run.sh</code> and <code>readback.py</code> before the take. The example lists are the ground truth: 44 themes, 2 background words, 3 rules.</p>
    <div class="table-wrap"><table><thead><tr><th>Step</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{checks}</tbody></table></div>
  </section>

  <section>
    <h2>Screenshots from the take</h2>
    <p class="muted">Each picture is a <code>tmux capture-pane -e</code> snapshot of the recording terminal, taken at the moment shown. A small renderer (<code>shots.py</code>) drew each cell in the colour tmux reported and added the numbered boxes. It found every box by searching the captured text. Click a picture to zoom; in the viewer, click a numbered line to go to its box.</p>
    <div class="shots">{figs}</div>
  </section>

  <section>
    <h2>Independent read-back</h2>
    <p class="muted">After the take, <code>readback.py</code> (plain Python, run with <code>-I</code>, no ac code) read what each program kept: bash's own history file, the throwaway CLI's log, the files the editors saved, the word list as TSV, <code>~/.tmux.conf</code>, and the installer's links. Screenshot {rb_shot}.</p>
    <div class="table-wrap"><table><thead><tr><th>What</th><th>Read with</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{rb_rows}</tbody></table></div>
  </section>

  <section>
    <h2>Findings</h2>
    <ol class="findings">
      <li><b>bash outside tmux hid the line being completed while fzf was open.</b> Seen in take 2 of this proof. bash clears its line (the recording shows <code>\\r\\e[K</code>) before it runs a <code>bind -x</code> command, and <code>fzf --height</code> draws on that row. Fixed in 01a1d3d: fzf's prompt now shows the text before the word (<code>shell/ac.bash:16</code>–<code>22</code>). The new check “ac.bash: the line being completed stays in view” (<code>test/tmux.sh:169</code>) fails on the old file and passes on the new. Screenshot {outside_shot} shows the fix.</li>
      <li><b>Two end-to-end checks raced fzf on the macOS runner.</b> In the <a href="{ci_first}">first CI run</a>, “the popup shows each word's note” and “bash: a quoted value, picked from two” failed on macOS. The captured screen shows the popup's frame drawn but still empty, so the test read it too early. Fixed in edaeadd: the tests wait for the menu's rows, then for fzf's query line (<code>test/tmux.sh:56</code>, <code>111</code>–<code>112</code>). Both systems have passed in every run since.</li>
      <li><b>The README and the mock-up named versions CI does not run</b> (fzf 0.44, Neovim 0.9 only). Corrected in 01a1d3d from the versions each run prints.</li>
      <li><b>The installer printed <code>run-shell '~/codes/ac/ac.tmux'</code></b> (screenshot {install_shot}), but the line it writes holds the full path. The message was wrong; the file was right. Fixed after the take in {later} (<code>install.sh:85</code>), so screenshot {install_shot} shows the old message.</li>
      <li><b>Found while building, before the first commit.</b> <code>capture-pane</code> drops trailing spaces, so <code>theme </code> lost its space and no rule matched; the row is now padded to the cursor (<code>bin/ac-popup:21</code>). The popup was one row short for short lists (<code>bin/ac-popup:37</code>). The end-to-end checks cover both.</li>
    </ol>
  </section>

  <section>
    <h2>Not covered</h2>
    <ol class="findings">
      <li>ssh inside a tmux pane. The popup reads the screen, so it should work there with the local lists; not run.</li>
      <li>A real macOS terminal. Option must send Meta (see the README); CI drives tmux with <code>send-keys</code>, which needs no keyboard.</li>
      <li>Two clients attached to one session. The popup opens on the client that pressed the key (<code>display-popup -c</code>); only one client was used.</li>
      <li>tmux's status line at the top. <code>ac-popup</code> has an offset for it; no check runs it.</li>
      <li>Wide characters (CJK, emoji) before the cursor, or a word wrapped across two rows. The popup works from screen columns and would misplace or misread them.</li>
      <li>zsh and fish (only bash is supported), and Vim setups that map Alt-/ themselves.</li>
      <li>The user's own tmux and Vim: ac is not installed there yet.</li>
    </ol>
  </section>

  <section>
    <h2>Run it again</h2>
    <p class="muted">Needs tmux 3.2+, fzf, asciinema, Neovim, and Vim as <code>vim.basic</code> (the driver's <code>vim</code> wrapper calls it). The take uses a throwaway home and two private tmux servers, so your own tmux is not touched.</p>
    <pre>git clone {repo} && cd ac
proof/end-to-end/run.sh /tmp/ac-proof         # one take, about 3 minutes: cast, chapters, snapshots, read-back
uv run --with playwright python proof/end-to-end/shots.py /tmp/ac-proof   # set CHROMIUM=/path/to/chrome if Playwright has no browser
python3 proof/end-to-end/build.py /tmp/ac-proof proof.html
test/run.sh                                   # the 114 checks alone</pre>
  </section>

  <details>
    <summary>Audit trail</summary>
    <div>
      <p>One take, {t0}–{t1} UTC, at commit {commit}. asciinema 2.4 recorded a login shell in a terminal of a private tmux server; that shell started a second private server, the one with ac's binding, in a throwaway home. The installer in the take wrote only into that home.</p>
      <p>No person typed during the take. <code>run.sh</code> sent every key with <code>tmux send-keys</code> to the recording terminal, so tmux's key bindings fired as they would for a person. Each step waited for text on the screen, not for a fixed time.</p>
      <p>Two earlier takes were discarded. Take 1 (01:38 UTC) stopped at Neovim: the driver waited for a “[New]” message that Neovim hides by default. Take 2 (01:41 UTC) ran to the end and showed finding 1. The fix and its check went in (01a1d3d) before take 3, the one shown.</p>
      <p>Chapter marks come from wall-clock times that <code>run.sh</code> wrote. In the cast they sit 0.5 s before those times, because asciinema rounds its start time down (the offset was measured as 0.45 s from typed characters).</p>
      <p>Captured outside the recording: the lookup timing and the CI runs. The snapshots were taken during the recording, from the same terminal.</p>
      <p>No redaction was needed. The page shows the VM's host name and user. It was searched for the user's email address and does not contain it.</p>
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
""".format(title=E(title), css=CSS, player_css=read(os.path.join(VENDOR, "asciinema-player.css")), host=HOST, t0=hms(start), t1=hms(end),
           commit=COMMIT, later=LATER, repo=REPO, pages=PAGES, ci_first=CI_FIRST, rb_pass=rb_pass, rb_n=len(rb), chapters=chap_items,
           diagram=DIAGRAM, checks=check_rows, figs="".join(figs), rb_rows=rb_rows, rb_shot=shot("readback"),
           outside_shot=shot("outside"), install_shot=shot("install"), viewer=VIEWER,
           shots_json=json.dumps(data).replace("</", "<\\/"), player_js=read(os.path.join(VENDOR, "asciinema-player.min.js")),
           cast=cast_b64, poster=poster)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
with open(OUT, "w") as f:
    f.write(page)
print("%s: %.1f MB, %d screenshots, %d chapters, poster %s" % (OUT, len(page) / 1e6, len(figs), len(chapters), poster))
