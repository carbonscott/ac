#!/usr/bin/env python3
"""Draw the annotated screenshots from the pane snapshots run.sh took.

    uv run --with playwright python shots.py RUN_DIR

Another proof can import this file, set SHOTS and RUN, and call main().

Reads RUN_DIR/shots/NAME.ansi (tmux capture-pane -e) and NAME.meta (epoch,
wall-clock time, cursor x y). Each box is found by searching the captured
text, never by pixel position. Writes RUN_DIR/png/NAME.png at 2x, and
RUN_DIR/shots.json: titles, legends and each box's place in the image, which
the proof page's zoom viewer uses."""
import html, json, os, re, socket, sys

RUN = sys.argv[1]
HOST = socket.gethostname()
COLOURS = ["#ffb020", "#ff4f9a", "#35c8ff", "#5ee08a"]

# Each shot: what it proves, and boxes found by text. A box is the row with
# `find` (the last one if last=True), down to the next row with `to`; it spans
# the rows' text, from the match if from_match, or only the match if span.
# popup=True boxes the first popup frame (┌ to └) instead.
SHOTS = [
    dict(id="install", crop=True, where="throwaway home, before tmux",
         title="One command installs it, and says what it did",
         boxes=[dict(find="ac: linked", to="ac-popup: linked", tag="on PATH",
                     text="ac and ac-popup are linked into ~/.local/bin."),
                dict(find="created ~/.config/ac", tag="ac's own store",
                     text="The word store is ac's own folder, ~/.config/ac, filled with the example lists."),
                dict(find="added run-shell", to="running servers need", tag="one tmux line",
                     text="One run-shell line goes into ~/.tmux.conf; it binds Alt-/."),
                dict(find="Neovim plugin: linked", to="Vim plugin: linked", tag="editor plugin",
                     text="The editor plugin is linked for Neovim and for Vim.")]),
    dict(id="store", where="tmux, bash",
         title="The word lists are edited with ac itself",
         boxes=[dict(find="$ ac rules", to="BG_COLOR=", tag="rules",
                     text="Three rules say which list to offer after which text."),
                dict(find="$ ac ls", to="themes              44", tag="lists",
                     text="Two lists: 2 background words and 44 themes."),
                dict(find="$ ac add themes", to="added harbour-night", tag="ac add",
                     text="ac add appends a theme with its colour and a note; no file is opened by hand."),
                dict(find="WORD                COLOUR", to="harbour-night       #225588", tag="stored",
                     text="The new row is in the list at once.")]),
    dict(id="bash-one", where="tmux, bash",
         title="bash in tmux: one match is typed at once, with no menu",
         boxes=[dict(find="export TERM_THEME=harbour-night", tag="harb → harbour-night",
                     text="Typed 'harb' and pressed Alt-/: the only match, the theme added a moment ago, was typed in."),
                dict(find="0:bash*", span=True, tag="pane runs bash",
                     text="The pane runs bash, so tmux ran ac-popup; with one match it types the rest without a popup.")]),
    dict(id="bash-popup", where="tmux, bash",
         title="bash in tmux: two matches open a popup under the word",
         boxes=[dict(find='export BG_COLOR="', tag="after a quote",
                     text="The word starts after an opening quote; the BG_COLOR= rule still applies."),
                dict(popup=True, tag="popup with notes",
                     text="tmux draws an fzf popup with its query under the word; each word has its note.")]),
    dict(id="tool-popup", where="tmux, a throwaway Python CLI",
         title="A CLI with no completion of its own: the popup opens under the word",
         boxes=[dict(find="# A throwaway", to="import os", tag="throwaway CLI",
                     text="mytool.py is a plain Python input() loop; it knows nothing about completion."),
                dict(find="mytool> theme", tag="rule 2",
                     text="'theme ' matches the rule for the theme command, so the themes list is offered."),
                dict(popup=True, tag="44 themes",
                     text="The popup lists all 44 themes with colour chips and notes, 8 rows at a time.")]),
    dict(id="tool-fuzzy", where="tmux, a throwaway Python CLI",
         title="Typing narrows the menu, and it searches the notes too",
         boxes=[dict(find="> light coa", span=True, tag="query",
                     text="Typed 'light coa': fzf matches both terms anywhere in the row, notes included."),
                dict(find="coastal-linen", to="terracotta-noon", from_match=True, tag="5 left",
                     text="Five light themes remain, coastal-linen first.")]),
    dict(id="tool-typed", where="tmux, a throwaway Python CLI",
         title="The pick is typed into the CLI, which reads it as typed input",
         boxes=[dict(find="mytool> theme coastal-linen", tag="typed in",
                     text="Enter in the popup typed the rest of the word into mytool's line."),
                dict(find="mytool received: 'theme coastal-linen'", tag="the CLI read it",
                     text="After Enter, mytool printed the line it read from its input.")]),
    dict(id="tool-norule", where="tmux, a throwaway Python CLI",
         title="Text no rule covers: a short message, and nothing is typed",
         boxes=[dict(find="mytool> theme sonoran-dusk", to="received: 'theme sonoran-dusk'", tag="one match",
                     text="Just before: 'theme sonoran-d' had one match, typed at once."),
                dict(find="mytool> hello", tag="no rule",
                     text="No rule covers 'hello', so nothing is typed after it."),
                dict(find="ac: nothing to complete here", span=True, tag="message",
                     text="tmux shows a message on the status line for two seconds.")]),
    dict(id="tool-bottom", where="tmux, a throwaway Python CLI",
         title="At the bottom of the pane, the popup opens above the cursor",
         boxes=[dict(find="mytool> theme", last=True, tag="last row",
                     text="The cursor is on the pane's last row."),
                dict(popup=True, tag="opens above",
                     text="There is no room below, so the popup opens above, still at the word's column.")]),
    dict(id="split", where="tmux, two panes side by side",
         title="In a split pane, the popup is placed under the word in that pane",
         boxes=[dict(find="mytool> theme mer", from_match=True, tag="right pane",
                     text="mytool runs in the right-hand pane of a split window."),
                dict(popup=True, tag="under the word",
                     text="The popup starts at the word's column in that pane; the fuzzy query 'merlight' finds merino-light.")]),
    dict(id="nvim-menu", where="tmux, Neovim 0.9.5",
         title="Neovim: tmux passes Alt-/ to the editor, and Vim's own menu opens",
         boxes=[dict(find="merino-dark  dark", to="merino-light light", from_match=True, tag="Vim's menu",
                     text="Neovim's own completion menu, with each word's note beside it."),
                dict(find="-- INSERT --", span=True, tag="still Insert mode",
                     text="The editor stays in Insert mode while the menu is open."),
                dict(find="0:nvim*", span=True, tag="pane runs nvim",
                     text="The pane runs nvim, so tmux sent the key to the editor instead of opening a popup.")]),
    dict(id="nvim-normal", where="tmux, Neovim 0.9.5",
         title="Neovim, Normal mode: Alt-/ appends after the cursor, then completes",
         boxes=[dict(find="export TERM_THEME=merino-light", tag="second pick",
                     text="Ctrl-N in the menu picked the second match, merino-light."),
                dict(find="export BG_COLOR=light", tag="from Normal mode",
                     text="Typed 'l', pressed Esc, then Alt-/: the one match, 'light', went in after the cursor."),
                dict(find="-- INSERT --", span=True, tag="Insert mode",
                     text="Alt-/ in Normal mode enters Insert mode first, as 'a' does, so nothing runs as a command.")]),
    dict(id="vim-menu", where="tmux, Vim 9.1 (vim.basic)",
         title="Vim 9.1: the same plugin and the same menu",
         boxes=[dict(find="silver-point-dark  dark", to="silver-point-light light", from_match=True, tag="Vim's menu",
                     text="Vim's own completion menu, with notes."),
                dict(find="export TERM_THEME=silver-point-light", tag="Ctrl-N",
                     text="Ctrl-N selected the second match, and Vim put it in the line."),
                dict(find="0:vim.basic*", span=True, tag="real Vim",
                     text="The pane runs vim.basic, Vim 9.1, not Neovim.")]),
    dict(id="outside", crop=True, where="bash, no tmux",
         title="bash outside tmux: shell/ac.bash opens fzf in place of the prompt",
         boxes=[dict(find="tmux -L acdemo ls", to="demo: 1 windows", tag="detached",
                     text="This shell is outside tmux; the demo session goes on running, detached."),
                dict(find="source ~/codes/ac/shell/ac.bash", tag="ac.bash",
                     text="Sourcing shell/ac.bash binds Alt-/ in bash's own line editor."),
                dict(find="export TERM_THEME=silver-point-l", to="silver-point-light  light", tag="fzf in the line",
                     text="fzf opens where the prompt was, and its input line shows the line being completed (finding 1).")]),
    dict(id="readback", crop=True, where="bash, no tmux",
         title="Read-back with no ac code: 13 of 13 match",
         boxes=[dict(find="bash ran: export TERM_THEME=harbour", to="bash ran: export TERM_THEME=silver", tag="bash history",
                     text="bash's own history file holds the three completed commands."),
                dict(find="mytool received, in order", to="them", tag="the CLI's log",
                     text="mytool's log holds the six lines it read, in order."),
                dict(find="Neovim saved", to="Vim saved", tag="saved files",
                     text="The files Neovim and Vim saved hold the completed words."),
                dict(find="store row added by ac add", to="link ~/.vim/pack", tag="store and install",
                     text="The TSV holds the added row (45 words); one tmux.conf line; four links into the repo.")]),
    dict(id="suite", crop=True, where="bash, no tmux",
         title="The full test suite on this host: 114 checks, all pass",
         boxes=[dict(find="# cli.sh:", to="# install.sh:", tag="67 + 19",
                     text="67 checks of the ac command and its editing; 19 of the installer, in a throwaway home."),
                dict(find="# tmux 3.4", to="# VIM - Vi", tag="versions",
                     text="The versions of tmux, fzf, bash, Neovim and Vim it ran with."),
                dict(find="# nvim mode line", to="# tmux.sh:", tag="28 end to end",
                     text="28 checks through a real tmux, typed as keys; Vim's mode line is read during the menu."),
                dict(find="# all passed", span=True, tag="all passed",
                     text="Nothing failed and nothing was skipped.")]),
]

# --- capture-pane -e to cells ---------------------------------------------------
FG, BG = "#d4d7dd", "#121417"
BASE16 = ["#1d1f24", "#e05561", "#8cc265", "#d18f52", "#4aa5f0", "#c162de", "#42b3c2", "#d7dae0",
          "#5c6370", "#ff616e", "#a5e075", "#f0a45d", "#4dc4ff", "#de73ff", "#4cd1e0", "#ffffff"]

def xterm(n):
    if n < 16:
        return BASE16[n]
    if n < 232:
        n -= 16; lv = [0, 95, 135, 175, 215, 255]
        return "#%02x%02x%02x" % (lv[n // 36], lv[n // 6 % 6], lv[n % 6])
    g = 8 + 10 * (n - 232)
    return "#%02x%02x%02x" % (g, g, g)

TOKEN = re.compile(r"\x1b\[([0-9;:?]*)([A-Za-z])|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b.|([^\x1b])", re.S)

def sgr(st, params):
    ps = params.split(";") if params else ["0"]
    i = 0
    while i < len(ps):
        p = ps[i]
        if ":" in p:                                  # 38:2::r:g:b or 4:3
            sub = [int(x) if x else 0 for x in p.split(":")]
            if sub[0] in (38, 48):
                c = xterm(sub[2]) if sub[1] == 5 else "#%02x%02x%02x" % tuple(sub[-3:])
                st["fg" if sub[0] == 38 else "bg"] = c
            elif sub[0] == 4:
                st["u"] = sub[1] != 0
            i += 1; continue
        n = int(p or 0)
        if n == 0: st.update(fg=None, bg=None, b=0, d=0, i=0, u=0, r=0)
        elif n == 1: st["b"] = 1
        elif n == 2: st["d"] = 1
        elif n == 3: st["i"] = 1
        elif n == 4: st["u"] = 1
        elif n == 7: st["r"] = 1
        elif n == 22: st["b"] = st["d"] = 0
        elif n == 23: st["i"] = 0
        elif n == 24: st["u"] = 0
        elif n == 27: st["r"] = 0
        elif 30 <= n <= 37: st["fg"] = xterm(n - 30)
        elif 90 <= n <= 97: st["fg"] = xterm(n - 82)
        elif 40 <= n <= 47: st["bg"] = xterm(n - 40)
        elif 100 <= n <= 107: st["bg"] = xterm(n - 92)
        elif n == 39: st["fg"] = None
        elif n == 49: st["bg"] = None
        elif n in (38, 48) and i + 1 < len(ps):
            key = "fg" if n == 38 else "bg"
            if ps[i + 1] == "5":
                st[key] = xterm(int(ps[i + 2])); i += 2
            elif ps[i + 1] == "2":
                st[key] = "#%02x%02x%02x" % tuple(int(x or 0) for x in ps[i + 2:i + 5]); i += 4
        i += 1

def cells(path, width):
    text = open(path, encoding="utf-8", errors="replace").read()
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    st = dict(fg=None, bg=None, b=0, d=0, i=0, u=0, r=0)   # tmux carries state across lines
    grid = []
    for line in lines:
        row = []
        for m in TOKEN.finditer(line):
            if m.group(2) == "m":
                sgr(st, m.group(1))
            elif m.group(3) is not None:
                row.append((m.group(3), dict(st)))
        row = row[:width]
        row += [(" ", dict(fg=None, bg=None, b=0, d=0, i=0, u=0, r=0))] * (width - len(row))
        grid.append(row)
    return grid

def mix(a, b, t):
    a, b = [int(a[i:i + 2], 16) for i in (1, 3, 5)], [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#%02x%02x%02x" % tuple(round(x * t + y * (1 - t)) for x, y in zip(a, b))

def style(s):
    fg, bg = s["fg"] or FG, s["bg"]
    if s["r"]:
        fg, bg = bg or BG, fg
    if s["d"]:
        fg = mix(fg, bg or BG, 0.55)
    css = "color:%s" % fg
    if bg: css += ";background:%s" % bg
    if s["b"]: css += ";font-weight:700"
    if s["i"]: css += ";font-style:italic"
    if s["u"]: css += ";text-decoration:underline"
    return css

def row_html(row):
    out, run, cur = [], [], None
    def flush():
        if run:
            cls = ' class="bx"' if "\u2500" <= run[0] <= "\u259f" else ""
            out.append('<span%s style="%s">%s</span>' % (cls, cur[0], html.escape("".join(run))))
    for ch, s in row:
        key = (style(s), "\u2500" <= ch <= "\u259f")
        if key != cur:
            flush(); run = []
        cur = key; run.append(ch)
    flush()
    return "".join(out)

# --- finding boxes by text ------------------------------------------------------
def locate(b, text, sid):
    rows = [r.rstrip() for r in text]
    def find(needle, start=0, last=False):
        hits = [i for i in range(start, len(rows)) if needle in rows[i]]
        if not hits:
            sys.exit("shots.py: %s: no row contains %r" % (sid, needle))
        return hits[-1] if last else hits[0]
    if b.get("popup"):
        r0 = find("┌"); r1 = find("└", r0 + 1)
        return r0, r1, rows[r0].index("┌"), max(rows[r0].rindex("┐"), rows[r1].rindex("┘"))
    r0 = find(b["find"], 0, b.get("last", False))
    r1 = find(b["to"], r0 + 1) if b.get("to") else r0
    c = rows[r0].index(b["find"])
    if b.get("span"):
        return r0, r0, c, c + len(b["find"]) - 1
    c0 = c if b.get("from_match") else min(len(r) - len(r.lstrip()) for r in rows[r0:r1 + 1] if r.strip())
    return r0, r1, c0, max(len(r) for r in rows[r0:r1 + 1]) - 1

# --- page -----------------------------------------------------------------------
CSS = """
body{margin:0;background:#666;font-family:"IBM Plex Sans",sans-serif}
.card{width:max-content;background:#fff;margin:0 0 40px}
.bar{display:flex;flex-wrap:wrap;justify-content:space-between;align-items:baseline;gap:4px 24px;background:#1b1f26;color:#fff;padding:13px 18px 12px}
.bar .t{font-weight:600;font-size:21px;letter-spacing:-.005em}
.bar .p{font:13.5px "DejaVu Sans Mono",monospace;color:#a7b0bc;white-space:nowrap}
.tw{position:relative;background:#121417;padding:14px 22px 14px 44px}
.term{font:15px/22px "DejaVu Sans Mono",monospace;white-space:pre;color:#d4d7dd;margin:0}
.term div{height:22px}
.term span{display:inline-block;height:22px;vertical-align:top}
.term span.bx{transform:scaleY(1.27)}   /* box-drawing glyphs fill the 22px row, as in a terminal */
.box{position:absolute;border:2px solid var(--c);border-radius:5px;box-shadow:0 0 0 1px rgba(0,0,0,.55)}
.dot,.ldot{width:21px;height:21px;border-radius:50%;background:var(--c);color:#111;font:700 13.5px/21px "IBM Plex Sans",sans-serif;text-align:center}
.ldot{width:23px;height:23px;line-height:23px;font-size:14px;margin-top:1px}
.dot{position:absolute;box-shadow:0 0 0 2px #121417}
.tag{position:absolute;background:var(--c);color:#111;font:600 13.5px/1 "IBM Plex Sans",sans-serif;padding:3px 7px 4px;border-radius:5px;white-space:nowrap;box-shadow:0 1px 0 rgba(0,0,0,.4)}
.cur{position:absolute;background:rgba(212,215,221,.78)}
.legend{list-style:none;margin:0;padding:14px 22px 16px;display:grid;gap:9px;color:#1b1f26;font-size:17px;line-height:1.35}
.legend li{display:grid;grid-template-columns:23px 1fr;gap:12px;align-items:start;max-width:1000px}
"""

JS = r"""
(() => {
  const out = {};
  for (const card of document.querySelectorAll('.card')) {
    const tw = card.querySelector('.tw'), term = card.querySelector('.term');
    const probe = document.createElement('span'); probe.textContent = 'M'.repeat(100); term.appendChild(probe);
    const cw = probe.getBoundingClientRect().width / 100; probe.remove();
    card.style.width = Math.ceil(110 * cw + 44 + 22) + 'px';      // the terminal's width; titles wrap
    const lh = 22, padL = 44, padT = 14;
    const spec = JSON.parse(card.dataset.spec), text = JSON.parse(card.dataset.text);
    const W = tw.clientWidth, H = tw.clientHeight;
    const taken = [];
    const hit = (a, b) => a.x < b.x + b.w - 3 && b.x < a.x + a.w - 3 && a.y < b.y + b.h - 3 && b.y < a.y + a.h - 3;
    const coversText = r => {
      const r0 = Math.floor((r.y + 3 - padT) / lh), r1 = Math.floor((r.y + r.h - 4 - padT) / lh);
      const c0 = Math.floor((r.x - padL) / cw), c1 = Math.floor((r.x + r.w - 1 - padL) / cw);
      for (let i = Math.max(0, r0); i <= Math.min(text.length - 1, r1); i++)
        if (text[i].slice(Math.max(0, c0), Math.max(0, c1 + 1)).trim()) return true;
      return false;
    };
    const boxes = spec.boxes.map(b => ({x: padL + b.c0 * cw - 5, y: padT + b.r0 * lh + 0.5, w: (b.c1 - b.c0 + 1) * cw + 10, h: (b.r1 - b.r0 + 1) * lh - 1}));
    boxes.forEach((r, i) => {
      const b = spec.boxes[i];
      const el = document.createElement('div'); el.className = 'box'; el.style.cssText = `--c:${b.color};left:${r.x}px;top:${r.y}px;width:${r.w}px;height:${r.h}px`; tw.appendChild(el);
      taken.push(r);
    });
    boxes.forEach((r, i) => {                 // the number: left of the box, else on its top-left corner
      const b = spec.boxes[i], c = [];
      for (let k = 0; k < (b.r1 - b.r0 + 1); k++) c.push({x: r.x - 28, y: r.y + k * lh + lh / 2 - 11, w: 21, h: 21});
      c.push({x: 12, y: r.y + lh / 2 - 11, w: 21, h: 21}, {x: r.x - 10, y: r.y - 10.5, w: 21, h: 21});
      const others = taken.filter(q => q !== r), ok = p => p.x >= 2 && !others.some(q => hit(p, q));
      const p = c.find(p => ok(p) && !coversText(p)) || c.find(ok) || c[0];
      const d = document.createElement('div'); d.className = 'dot'; d.textContent = b.n;
      d.style.cssText = `--c:${b.color};left:${p.x}px;top:${p.y}px`; tw.appendChild(d);
      taken.push(p);
    });
    spec.boxes.forEach((b, i) => {
      const r = boxes[i], t = document.createElement('div'); t.className = 'tag'; t.textContent = b.tag; t.style.setProperty('--c', b.color);
      t.style.left = '0px'; t.style.top = '0px'; tw.appendChild(t);
      const tw_ = t.offsetWidth, th = t.offsetHeight, c = [];
      for (let k = 0; k < (b.r1 - b.r0 + 1); k++) c.push({x: r.x + r.w + 8, y: r.y + k * lh + (lh - th) / 2});
      c.push({x: r.x + r.w - tw_, y: r.y - th - 3}, {x: r.x, y: r.y - th - 3}, {x: r.x + r.w - tw_, y: r.y + r.h + 3}, {x: r.x, y: r.y + r.h + 3}, {x: r.x + r.w - tw_ - 6, y: r.y + 3});
      const inside = p => p.x >= 4 && p.y >= 2 && p.x + tw_ <= W - 4 && p.y + th <= H - 2;
      const cand = c.map(p => ({...p, w: tw_, h: th})).filter(inside);
      const free = p => !taken.some(q => hit(p, q));
      const pick = cand.find(p => free(p) && !coversText(p)) || cand.find(free) || cand[0] || {x: r.x, y: r.y, w: tw_, h: th};
      t.style.left = pick.x + 'px'; t.style.top = pick.y + 'px'; taken.push(pick);
    });
    if (spec.cursor) {
      const [cx, cy] = spec.cursor;
      if (cy < text.length) { const c = document.createElement('div'); c.className = 'cur';
        c.style.cssText = `left:${padL + cx * cw}px;top:${padT + cy * lh}px;width:${cw}px;height:${lh}px`; tw.insertBefore(c, tw.firstChild); }
    }
    const cr = card.getBoundingClientRect(), tr = tw.getBoundingClientRect();
    out[card.id.slice(5)] = {w: cr.width, h: cr.height, boxes: boxes.map(r => ({x: r.x + tr.left - cr.left, y: r.y + tr.top - cr.top, w: r.w, h: r.h}))};
  }
  return out;
})()
"""

def main():
    os.makedirs(os.path.join(RUN, "png"), exist_ok=True)
    cards, meta = [], []
    for s in SHOTS:
        base = os.path.join(RUN, "shots", s["id"])
        grid = cells(base + ".ansi", 110)
        text = ["".join(ch for ch, _ in row) for row in grid]
        if s.get("crop"):                             # outside tmux: drop the empty rows below
            last = max(i for i, r in enumerate(text) if r.strip())
            grid, text = grid[:last + 2], text[:last + 2]
        epoch, hhmmss, zone, cx, cy = open(base + ".meta").read().split()
        boxes = []
        for n, b in enumerate(s["boxes"], 1):
            r0, r1, c0, c1 = locate(b, text, s["id"])
            boxes.append(dict(n=n, color=COLOURS[n - 1], tag=b["tag"], text=b["text"], r0=r0, r1=r1, c0=c0, c1=c1))
        prov = "%s · %s %s · %s" % (HOST, hhmmss, zone, s["where"])
        spec = dict(boxes=boxes, cursor=[int(cx), int(cy)])
        legend = "".join('<li><span class="ldot" style="--c:%s">%d</span><span>%s</span></li>' % (b["color"], b["n"], html.escape(b["text"])) for b in boxes)
        cards.append('<div class="card" id="shot-%s" data-spec="%s" data-text="%s"><div class="bar"><div class="t">%s</div><div class="p">%s</div></div>'
                     '<div class="tw"><pre class="term">%s</pre></div><ol class="legend">%s</ol></div>' % (
                         s["id"], html.escape(json.dumps(spec)), html.escape(json.dumps(text)), html.escape(s["title"]), html.escape(prov),
                         "".join("<div>%s</div>" % row_html(r) for r in grid), legend))
        meta.append(dict(id=s["id"], title=s["title"], prov=prov, epoch=int(epoch), time="%s %s" % (hhmmss, zone),
                         legend=[dict(n=b["n"], color=b["color"], tag=b["tag"], text=b["text"]) for b in boxes]))
    page = "<!DOCTYPE html><meta charset=utf-8><style>%s</style>%s" % (CSS, "".join(cards))
    with open(os.path.join(RUN, "shots.html"), "w") as f:
        f.write(page)
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        br = p.chromium.launch(executable_path=os.environ.get("CHROMIUM") or None)   # any local Chromium
        pg = br.new_page(device_scale_factor=2, viewport={"width": 1200, "height": 900})
        pg.goto("file://" + os.path.abspath(os.path.join(RUN, "shots.html")))
        pg.evaluate("document.fonts.ready")
        geo = pg.evaluate(JS)
        for m in meta:
            pg.locator("#shot-" + m["id"]).screenshot(path=os.path.join(RUN, "png", m["id"] + ".png"))
            g = geo[m["id"]]
            m["w"], m["h"] = round(g["w"] * 2), round(g["h"] * 2)   # image pixels, at 2x
            for item, r in zip(m["legend"], g["boxes"]):
                item["rect"] = [round(v * 2) for v in (r["x"], r["y"], r["w"], r["h"])]
        br.close()
    with open(os.path.join(RUN, "shots.json"), "w") as f:
        json.dump(meta, f, indent=1)
    print("%d screenshots in %s" % (len(meta), os.path.join(RUN, "png")))

if __name__ == "__main__":       # proof/text-snippets/shots.py imports this file
    main()
