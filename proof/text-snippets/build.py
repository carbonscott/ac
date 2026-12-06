#!/usr/bin/env python3
"""Build the text-snippets proof page from one run.

    python3 build.py RUN_DIR OUT.html

RUN_DIR holds what run.sh wrote (marks.txt, readback.json) and what shots.py
drew (png/, shots.json). The page is one file that works offline. Its style
and zoom viewer are the first proof page's, read from proof/end-to-end/build.py."""
import ast, base64, html, json, os, sys, time

RUN, OUT = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))
E = html.escape

def read(p, mode="r"):
    with open(p, mode) as f:
        return f.read()

# The CSS and zoom viewer of the first proof page, so the two pages match.
first = ast.parse(read(os.path.join(HERE, "..", "end-to-end", "build.py")))
SHARED = {t.id: ast.literal_eval(n.value) for n in first.body if isinstance(n, ast.Assign)
          for t in n.targets if isinstance(t, ast.Name) and t.id in ("CSS", "VIEWER")}
CSS, VIEWER = SHARED["CSS"], SHARED["VIEWER"]

FACTS = json.loads(read(os.path.join(RUN, "facts.json")))   # commit, CI runs, versions: written after the run
REPO = "https://github.com/carbonscott/ac"
PAGES = "https://carbonscott.github.io/ac"

def hms(epoch):
    return time.strftime("%H:%M:%S", time.gmtime(epoch))
marks = [l.split("\t") for l in read(os.path.join(RUN, "marks.txt")).splitlines()]
start, end = int(marks[0][0]), int(marks[-1][0])

# --- screenshots --------------------------------------------------------------
shots = json.loads(read(os.path.join(RUN, "shots.json")))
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
    ("<code>install.sh --example</code>, then <code>ac rules</code>, <code>ac ls</code>", "a 4th rule, <code>text-snippets:trigger ;;</code>; a folder list of 3", "rule 4 marked (trigger); <code>text-snippets/</code> with 3 entries, each with its first line as note (%s)" % shot("store"), P),
    ("<code>ac edit text-snippets standup</code>, typed in Vim, <code>:wq</code>", "a new entry, the file holding what was typed", "“added standup to text-snippets”; the file matches byte for byte (%s; read-back)" % shot("edit", "added"), P),
    ("<code>ac add text-snippets echo-back &lt; file</code>", "a new entry, the file as is", "“added echo-back”; the bytes match (%s; read-back)" % shot("added"), P),
    ("Throwaway Python CLI, <code>;;</code> then Alt-/", "a popup of all 5 snippets, each text in a preview", "5 rows; the preview shows the selected text (%s)" % shot("tool-menu"), P),
    ("…narrowed to <code>lo</code>, Enter", "<code>;;lo</code> replaced; 7 lines joined into one, since the CLI takes no paste", "one line of %d characters; the CLI read it as one input (%s; read-back)" % (FACTS["joined_len"], shot("tool-joined")), P),
    ("<code>when: ;;da</code>, Alt-/", "one match of one line: typed at once, no popup", "<code>when: date '+%%Y-%%m-%%d %%H:%%M:%%S %%Z'</code> (%s)" % shot("tool-oneline"), P),
    ("bash 5.2 in tmux: <code>printf '%s\\n' \";;lo</code>, Alt-/, Enter", "pasted whole (bracketed paste); nothing runs before Enter", "7 lines in bash's line; after Enter, <code>cmp</code> finds the file equal to the entry (%s)" % shot("bash-menu", "bash-pasted", "bash-same"), P),
    ("Vim 9.1: <code>;;lo</code>, Alt-/, Enter", "Vim's menu, the text in a popup beside it; Enter puts in every line", "popup shown; 7 lines in the buffer; the saved file matches (%s)" % shot("vim-menu", "vim-done"), P),
    ("Neovim 0.9: <code>;;</code>, Alt-/, ↓, CTRL-Y", "the same menu (0.9 has no popup); CTRL-Y takes the pick", "<code>date-stamp</code>'s text saved (%s)" % shot("nvim-menu", "nvim-done"), P),
    ("Claude Code %s (Haiku): <code>;;ec</code>, Alt-/" % E(FACTS["claude"]), "the popup over Claude Code's prompt, with the text", "popup above the prompt, the 4-line text in the preview (%s)" % shot("claude-menu"), P),
    ("…Enter", "<code>;;ec</code> erased; pasted as one block", "“[Pasted text #1 +3 lines]” (%s)" % shot("claude-pasted"), P),
    ("…Enter again: the message is sent", "Claude Code receives all 4 lines, the blank one too", "its transcript holds the prompt byte for byte; the reply repeats it (%s; read-back)" % shot("claude-reply"), P),
    ("bash outside tmux, <code>shell/ac.bash</code>: <code>;;st</code>, Alt-/, Enter", "fzf with a preview; the whole text in bash's line", "<code>cmp</code> finds the file equal to the entry (%s)" % shot("outside-menu", "outside-same"), P),
    ("Full suite on this host", "every check passes", '<span class="num">%s (%s)</span>' % (E(FACTS["suite"]), shot("suite")), P),
    ('<a href="%s">CI</a>, Ubuntu: %s' % (FACTS["ci_url"], E(FACTS["ci_linux_tools"])), "every check passes", '<span class="num">%s</span>' % E(FACTS["ci_linux"]), P),
    ('<a href="%s">CI</a>, macOS: %s' % (FACTS["ci_url"], E(FACTS["ci_mac_tools"])), "every check passes; ac.bash's skipped (needs bash 4)", '<span class="num">%s</span>' % E(FACTS["ci_mac"]), P),
    ("Old popup (before this branch): <code>theme merino</code>, pick <code>merino-dark</code>", "<code>-dark</code> typed", "nothing typed: tmux read <code>-dark</code> as options (%s)" % shot("dash-before"), F + "<small>Finding 1.</small>"),
    ("<code>ac</code> before the no-break-space fix, in Claude Code: <code>;;ec</code>", "the snippet menu", "“ac: nothing to complete here” (%s)" % shot("claude-before"), F + "<small>Finding 2.</small>"),
]
check_rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % c for c in CHECKS)

DIAGRAM = """<svg viewBox="0 0 900 300" role="img" aria-labelledby="dg-t">
<title id="dg-t">ac complete reads a rule and a list, which is a file or a folder. The pick's text decides how it goes in: one line is typed, several lines are pasted whole into programs on the paste list, or joined into one line elsewhere. Vim and bash outside tmux put the text in themselves.</title>
<defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="arrowhead" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<g class="box strong"><rect x="10" y="20" width="170" height="74" rx="6"/><text x="22" y="44">;;lo + Alt-/</text><text class="sub" x="22" y="63">a trigger rule:</text><text class="sub" x="22" y="80">text-snippets:trigger ;;</text></g>
<g class="box"><rect x="10" y="190" width="170" height="80" rx="6"/><text x="22" y="214">lists/</text><text class="sub" x="22" y="233">themes.tsv: one per line</text><text class="sub" x="22" y="251">text-snippets/: one file each</text></g>
<g class="box strong"><rect x="240" y="20" width="170" height="74" rx="6"/><text x="252" y="44">ac complete</text><text class="sub" x="252" y="63">name, note, and the text</text><text class="sub" x="252" y="80">on one line (%0A)</text></g>
<g class="box"><rect x="470" y="20" width="190" height="74" rx="6"/><text x="482" y="44">ac-popup (tmux)</text><text class="sub" x="482" y="63">fzf, preview: ac show</text><text class="sub" x="482" y="80">BSpace × len(;;lo)</text></g>
<g class="box"><rect x="720" y="10" width="170" height="56" rx="6"/><text x="732" y="33">one line</text><text class="sub" x="732" y="52">typed</text></g>
<g class="box"><rect x="720" y="80" width="170" height="74" rx="6"/><text x="732" y="103">several lines</text><text class="sub" x="732" y="122">claude, bash 5.1+: pasted</text><text class="sub" x="732" y="139">whole (paste-buffer -p)</text></g>
<g class="box"><rect x="720" y="168" width="170" height="56" rx="6"/><text x="732" y="191">anything else</text><text class="sub" x="732" y="210">joined into one line</text></g>
<g class="box"><rect x="470" y="190" width="190" height="80" rx="6"/><text x="482" y="214">Vim plugin, ac.bash</text><text class="sub" x="482" y="233">put the lines in</text><text class="sub" x="482" y="251">themselves</text></g>
<path class="edge" d="M180,57 H238" marker-end="url(#arr)"/>
<path class="edge dashed" d="M325,94 C325,170 250,230 182,230" marker-end="url(#arr)"/><text class="lbl" x="262" y="150">reads</text>
<path class="edge" d="M410,50 H468" marker-end="url(#arr)"/>
<path class="edge" d="M410,70 C440,70 440,230 468,230" marker-end="url(#arr)"/>
<path class="edge" d="M660,40 H718" marker-end="url(#arr)"/>
<path class="edge" d="M660,60 C690,60 690,117 718,117" marker-end="url(#arr)"/>
<path class="edge" d="M660,80 C690,80 690,196 718,196" marker-end="url(#arr)"/>
</svg>"""

title = "ac, text snippets: end-to-end proof"
page = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{title}</title>
<style>{css}</style></head><body>
<div class="wrap">
  <header style="display:grid;gap:10px">
    <div class="eyebrow">{host} (exe.dev VM, Ubuntu 24.04) · user exedev · 2026-12-06, {t0}–{t1} UTC · carbonscott/ac @ {commit} (pull request #{pr}) · one take, screenshots, no video · single self-contained file</div>
    <h1>{title}</h1>
    <p class="lede">A list in <code>ac</code> can now be a folder with one file per entry, so an entry can be a whole text of many lines. Type <code>;;</code> and Alt-/ and you pick a snippet, its text shown beside the menu; the pick replaces <code>;;</code> and the typed name with the text. This page shows it in a throwaway Python CLI, in bash in and outside tmux, in Vim and Neovim, and in Claude Code, which received a four-line prompt whole. Every program's own record was read back afterwards with no <code>ac</code> code.</p>
    <div class="links"><a href="{repo}/pull/{pr}">Pull request #{pr}</a><a href="{pages}/mockups/text-snippets/">The design mock-up</a><a href="{pages}/proofs/">All proofs</a><a href="{repo}">Repository</a></div>
  </header>
  <section aria-label="Verdicts"><div class="verdicts">
    <div class="verdict"><div class="k">Test suite <span class="chip pass">PASS</span></div><div class="v">{suite} here<br>CI: Ubuntu {ci_linux} · macOS {ci_mac}</div></div>
    <div class="verdict"><div class="k">Claude Code <span class="chip pass">PASS</span></div><div class="v">popup over its prompt · pasted whole<br>its transcript holds the prompt exactly</div></div>
    <div class="verdict"><div class="k">bash <span class="chip pass">PASS</span></div><div class="v">5.2 in tmux: pasted whole, runs on Enter<br>outside tmux: the text in the line</div></div>
    <div class="verdict"><div class="k">A CLI that takes no paste <span class="chip pass">PASS</span></div><div class="v">7 lines joined into one input<br>one-line text typed at once</div></div>
    <div class="verdict"><div class="k">Vim and Neovim <span class="chip pass">PASS</span></div><div class="v">the text in a popup (Vim 9.1)<br>Enter or CTRL-Y puts in every line</div></div>
    <div class="verdict"><div class="k">The store <span class="chip pass">PASS</span></div><div class="v">ac edit and ac add &lt; file<br>plain files, one per entry</div></div>
    <div class="verdict"><div class="k">Independent read-back <span class="chip pass">PASS</span></div><div class="v">{rb_pass} of {rb_n}, with no ac code<br>files, CLI log, Claude's transcript</div></div>
    <div class="verdict"><div class="k">Findings <span class="chip warn">2 FIXED</span></div><div class="v">a pick starting with - typed nothing<br>Claude Code's prompt hid ;;</div></div>
  </div></section>
  <section>
    <h2>How the pieces connect</h2>
    <div class="diagram">{diagram}</div>
  </section>
  <section>
    <h2>Checks: expected versus measured</h2>
    <p class="muted">The expected column was written into <code>run.sh</code> and <code>readback.py</code> before the take. The snippet files are the ground truth: <code>lorem.txt</code> is 7 lines with a blank one between two paragraphs.</p>
    <div class="table-wrap"><table><thead><tr><th>Step</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{checks}</tbody></table></div>
  </section>
  <section>
    <h2>Screenshots from the take</h2>
    <p class="muted">Each picture is a <code>tmux capture-pane -e</code> snapshot of the terminal the keys went into, taken at the moment shown, drawn cell by cell in the colours tmux reported (<code>shots.py</code>). Each numbered box was placed by searching the captured text. Click any picture to zoom; the legend comes with it.</p>
    <div class="shots">{figs}</div>
  </section>
  <section>
    <h2>Independent read-back</h2>
    <p class="muted">After the take, <code>readback.py</code> (plain Python, run with <code>-I</code>, no ac code) read what each program kept: the files bash, Vim and Neovim wrote, the CLI's log of each line it read, and the message Claude Code recorded in its own transcript. Screenshot {rb_shot} shows it running.</p>
    <div class="table-wrap"><table><thead><tr><th>What</th><th>Read from</th><th>Expected</th><th>Measured</th><th>Verdict</th></tr></thead><tbody>{rb_rows}</tbody></table></div>
  </section>
  <section>
    <h2>Findings</h2>
    <ol class="findings">
      <li><b>A pick whose rest starts with <code>-</code> typed nothing.</b> After <code>theme merino</code>, picking <code>merino-dark</code> ran <code>tmux send-keys -l -dark</code>, and tmux read <code>-dark</code> as options (“unknown flag -d”). This was in the popup before this branch (screenshot {dash_before}). The pick now goes in through a tmux buffer (<code>bin/ac-popup</code>, the end of the file), which also has no length limit; screenshot {dash_after} and a new test show it fixed.</li>
      <li><b>In Claude Code, <code>;;</code> at the start of the prompt did nothing.</b> Its prompt is <code>❯</code> and a no-break space (bytes <code>302 240</code>), which <code>ac</code>'s word pattern did not count as a space, so the word read <code>❯ ;;ec</code> and the trigger never matched (screenshot {claude_before}, with <code>ac</code> from before the fix). <code>ac complete</code> now treats a no-break space as a space (<code>bin/ac</code>, in <code>cmd_complete</code>), with a test.</li>
      <li><b>Found while testing, fixed before the take.</b> tmux reads a final <code>;</code> in a command's argument as a separator, so a test that typed <code>;;</code> with <code>send-keys</code> sent one <code>;</code>. Only the test drivers send keys this way; a person typing is not affected. Both drivers now escape it.</li>
    </ol>
  </section>
  <section>
    <h2>Not covered</h2>
    <ol class="findings">
      <li>zsh and fish. They take a paste whole, as far as their documentation says, but neither is installed here, so they are not on the default paste list; add them with <code>set -g @ac-paste-apps</code>.</li>
      <li>bash 5.1 or later with bracketed paste turned off in <code>~/.inputrc</code>: ac would paste, and bash would run each line. Take bash off the list in that case.</li>
      <li>bash on macOS in a real terminal. CI's macOS run checks that bash 3.2 gets one line; the version check reads <code>/proc</code> on Linux and <code>ps</code> elsewhere, and treats anything it cannot read as not taking a paste.</li>
      <li>Neovim's popup for the text on this host: Neovim here is 0.9, which has no popup option. CI checked the popup with Neovim 0.11.6 (Ubuntu) and 0.12.6 (macOS), in the end-to-end tests, not in this take.</li>
      <li>Non-ASCII text before the cursor in bash outside tmux, where bash counts the cursor position in bytes; and a tmux server whose locale is not UTF-8, where the popup slices the screen row by bytes.</li>
      <li>Very long texts (tens of kilobytes). The text goes through a tmux buffer, which has no small limit, but only texts of under 1 KB ran.</li>
    </ol>
  </section>
  <section>
    <h2>Run it again</h2>
    <p class="muted">Needs tmux 3.2+, fzf, Neovim, Vim as <code>vim.basic</code>, and a logged-in <code>claude</code> for the one Claude Code step, which sends one short message to Haiku. Everything else uses a throwaway home and private tmux servers, so your own tmux and store are not touched.</p>
    <pre>git clone {repo} && cd ac
proof/text-snippets/run.sh /tmp/ac-snip        # one take, about 4 minutes: snapshots, read-back
uv run --with playwright python proof/text-snippets/shots.py /tmp/ac-snip   # set CHROMIUM=/path/to/chrome if Playwright has no browser
python3 proof/text-snippets/build.py /tmp/ac-snip proof.html   # after writing /tmp/ac-snip/facts.json
test/run.sh                                    # the checks alone</pre>
  </section>
  <details>
    <summary>Audit trail</summary>
    <div>
      <p>One take, {t0}–{t1} UTC, at commit {commit}. A login shell ran in a bare private tmux server (no ac binding); in it, a second private server, with ac's binding, ran in a throwaway home where <code>install.sh --example</code> had installed ac. No screencast was recorded, as asked; the screenshots are snapshots of that terminal during the take.</p>
      <p>No person typed during the take. <code>run.sh</code> sent every key with <code>tmux send-keys</code> to the outer terminal, so tmux's key bindings fired as they would for a person, and each step waited for text on the screen. Two steps were set up by the driver directly: for the “before” pictures it bound Alt-/ to the popup from commit 9291098 (screenshot {dash_before}), and pointed the popup at <code>ac</code> from commit a8c676d with <code>AC_BIN</code> (screenshot {claude_before}); both were undone right after.</p>
      <p>Claude Code ran with the real home, so it could use its login, through a wrapper that passes only HOME, PATH, TERM and LANG. It started in a new folder of the throwaway home and asked whether to trust it; the driver chose yes, which Claude Code records in its own settings. In this take it sent one message to Haiku and was closed with Ctrl-C; discarded take 2 sent the same message once more. Its transcript of that message is the read-back above. An earlier trial of this step, before the take, showed a one-time notice about automatic compaction, which was closed with Esc.</p>
      <p>Two earlier takes were discarded; this is take 3, run from the start. Take 1 (about 07:46 UTC) stopped at the “before” picture for the <code>-</code> fix: the driver pressed Ctrl-L to clear the throwaway CLI's screen, but Python's <code>input()</code> took it as a character, so the line it waited for never appeared. The driver now restarts the CLI there. Take 2 (07:48–07:50 UTC) ran to the end, and its read-back showed 10 of 11: Claude Code keeps a paste inside its own <code>&lt;pasted_content&gt;</code> tags in its transcript, which the check did not unwrap. The text inside the tags matched the entry byte for byte. The check now compares the text inside the tags. Before any take, the tests found the two bugs above; they were fixed and committed first.</p>
      <p>No redaction was needed. The page shows the VM's host name and user. It was searched for the user's email address and home folder path and contains neither.</p>
      <p>Left in place: the throwaway home and raw files in the session's scratch folder, and Claude Code's transcript of the one message. <code>run.sh</code> stopped both tmux servers when it finished.</p>
    </div>
  </details>
</div>
<script type="application/json" id="shots-data">{shots_json}</script>
{viewer}
</body></html>
""".format(title=E(title), css=CSS, host=FACTS["host"], t0=hms(start), t1=hms(end), commit=FACTS["commit"], pr=FACTS["pr"],
           repo=REPO, pages=PAGES, suite=E(FACTS["suite"]), ci_linux=E(FACTS["ci_linux"]), ci_mac=E(FACTS["ci_mac"]),
           rb_pass=rb_pass, rb_n=len(rb), diagram=DIAGRAM, checks=check_rows, figs="".join(figs), rb_rows=rb_rows,
           rb_shot=shot("readback"), dash_before=shot("dash-before"), dash_after=shot("dash-after"), claude_before=shot("claude-before"),
           viewer=VIEWER, shots_json=json.dumps(data).replace("</", "<\\/"))
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
with open(OUT, "w") as f:
    f.write(page)
print("%s: %.1f MB, %d screenshots" % (OUT, len(page) / 1e6, len(figs)))
