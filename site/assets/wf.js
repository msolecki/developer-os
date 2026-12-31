/* Each block starts only when all of its elements are on the page, so each diagram lives on one page. */
(function () {
  var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var NS = 'http://www.w3.org/2000/svg';
  function $(id) { return document.getElementById(id); }
  function svg(tag, attrs) { var e = document.createElementNS(NS, tag); for (var k in attrs) e.setAttribute(k, attrs[k]); return e; }
  function tint(node, c, s) { node.style.setProperty('--c', 'var(' + c + ')'); if (s) node.style.setProperty('--soft', 'var(' + s + ')'); }

  /* The text of the steps, the hook cards and the life of a note is in the HTML; each block below enhances it. */
  (function loop() {
    var ring = $('wf-ring'), list = $('wf-steps');
    if (!ring || !list) return;
    var items = Array.prototype.slice.call(list.children);
    var STEPS = items.map(function (li) { return { c: li.getAttribute('data-c'), s: li.getAttribute('data-s') }; });
    var R = 110, CX = 150, CY = 150, segs = [], span = (Math.PI * 2) / STEPS.length, gap = 0.06;
    function polar(a, r) { return [CX + r * Math.cos(a), CY + r * Math.sin(a)]; }
    list.classList.add('live');
    var controls = $('wf-loop-controls'); if (controls) controls.hidden = false;
    STEPS.forEach(function (st, i) {
      var a0 = -Math.PI / 2 + i * span + gap / 2, a1 = a0 + span - gap, p0 = polar(a0, R), p1 = polar(a1, R);
      var seg = svg('path', { d: 'M' + p0[0] + ' ' + p0[1] + ' A' + R + ' ' + R + ' 0 0 1 ' + p1[0] + ' ' + p1[1], 'class': 'seg' });
      tint(seg, st.c); ring.appendChild(seg); segs.push(seg);
      var lp = polar((a0 + a1) / 2, R + 26), tx = svg('text', { x: lp[0], y: lp[1] + 4, 'text-anchor': 'middle' });
      tx.textContent = i + 1; ring.appendChild(tx);
      // The list item's own text moves into a button, so the step is one control with the same words.
      var li = items[i]; tint(li, st.c, st.s);
      var b = document.createElement('button'); b.type = 'button';
      while (li.firstChild) b.appendChild(li.firstChild);
      b.addEventListener('click', function () { go(i); stop(); });
      li.appendChild(b);
    });
    var c1 = svg('text', { x: CX, y: CY - 4, 'text-anchor': 'middle', 'class': 'center-t' }); c1.textContent = 'the loop'; ring.appendChild(c1);
    var c2 = svg('text', { x: CX, y: CY + 16, 'text-anchor': 'middle' }); c2.textContent = 'session → vault → session'; ring.appendChild(c2);
    var marker = svg('circle', { r: 9, fill: 'var(--ink)' }); ring.appendChild(marker);
    var cur = 0, timer = null, held = false, play = $('wf-play'), pos = $('wf-pos');
    function go(i) {
      cur = i;
      segs.forEach(function (s, k) { s.classList.toggle('on', k === i); });
      Array.prototype.forEach.call(list.children, function (li, k) {
        li.classList.toggle('on', k === i); li.firstChild.setAttribute('aria-current', k === i ? 'step' : 'false');
      });
      var p = polar(-Math.PI / 2 + (i + 0.5) * span, R); marker.setAttribute('cx', p[0]); marker.setAttribute('cy', p[1]);
      if (pos) pos.textContent = 'step ' + (i + 1) + ' of ' + STEPS.length;
    }
    function start() { if (timer || reduce) return; timer = setInterval(function () { if (!held) go((cur + 1) % STEPS.length); }, 3400); if (play) { play.textContent = 'Pause'; } }
    function stop() { clearInterval(timer); timer = null; if (play) { play.textContent = 'Play'; } }
    if (play) play.addEventListener('click', function () { if (timer) stop(); else start(); });
    // The text under the reader's cursor or focus does not change while they read it.
    ['mouseenter', 'focusin'].forEach(function (e) { list.addEventListener(e, function () { held = true; }); });
    ['mouseleave', 'focusout'].forEach(function (e) { list.addEventListener(e, function () { held = false; }); });
    // Only one step's text is open, so the list is held at its tallest state: a tick never moves the page below it.
    function level() {
      var tall = 0;
      list.classList.add('measuring');
      list.style.minHeight = '';
      items.forEach(function (open) {
        items.forEach(function (li) { li.classList.toggle('on', li === open); });
        tall = Math.max(tall, list.offsetHeight);
      });
      go(cur);
      list.style.minHeight = tall + 'px';
      list.classList.remove('measuring');
    }
    go(0);
    level();
    window.addEventListener('resize', level);
    if (document.fonts) document.fonts.ready.then(level);
    if (reduce) { stop(); if (play) play.hidden = true; } else start();
  })();

  (function flow() {
    var btn = $('wf-flow-pause'), map = document.querySelector('.wf-svg');
    // The button ships hidden: it shows only where the dots move and can be paused.
    if (!btn || !map || reduce || typeof map.pauseAnimations !== 'function') return;
    btn.hidden = false;
    var paused = false;
    btn.addEventListener('click', function () {
      paused = !paused;
      if (paused) map.pauseAnimations(); else map.unpauseAnimations();
      // The label names the action, so it carries the state; aria-pressed would say it twice.
      btn.textContent = paused ? 'Play the moving dots' : 'Pause the moving dots';
    });
  })();

  (function life() {
    var note = $('wf-note'), noteSt = $('wf-note-st'), cap = $('wf-cap'), old = $('wf-old'), oldSt = $('wf-old-st'), oldSb = $('wf-old-sb');
    if (!note || !noteSt || !cap || !old || !oldSt || !oldSb) return;
    // What each decision says is in the HTML list #wf-outcomes, which stays visible without scripts; the buttons and the caption replace it.
    var ACTS = {
      capture: { col: 0, s: 'inbox', c: '--ask', old: 'active' },
      keep: { col: 1, s: 'active', c: '--ok', old: 'active' },
      merge: { col: 2, s: 'archived', c: '--muted', old: 'active' },
      reject: { col: 2, s: 'archived', c: '--muted', old: 'active' },
      supersede: { col: 1, s: 'active', c: '--ok', old: 'superseded' }
    };
    var outcomes = $('wf-outcomes'), actions = document.querySelector('.wf-actions');
    for (var key in ACTS) {
      var li = outcomes && outcomes.querySelector('[data-a="' + key + '"]');
      if (!li) return;
      ACTS[key].txt = li.textContent.trim();
    }
    outcomes.hidden = true; cap.hidden = false; if (actions) actions.hidden = false;
    var btns = document.querySelectorAll('.wf-actions .wf-btn');
    function act(k) {
      var a = ACTS[k], sup = a.old === 'superseded';
      note.setAttribute('data-col', a.col);
      note.style.setProperty('--nc', 'var(' + a.c + ')'); noteSt.textContent = a.s;
      oldSt.textContent = a.old; oldSb.innerHTML = sup ? '<br>superseded_by: "[[queue-kafka]]"' : '';
      old.style.setProperty('--nc', sup ? 'var(--muted)' : 'var(--ok)'); old.classList.toggle('superseded', sup);
      cap.textContent = a.txt;
      btns.forEach(function (b) { b.setAttribute('aria-pressed', b.getAttribute('data-a') === k ? 'true' : 'false'); });
    }
    btns.forEach(function (b) { b.addEventListener('click', function () { act(b.getAttribute('data-a')); }); });
    act('capture');
  })();

  (function hooks() {
    var track = $('wf-track'), fill = $('wf-fill'), cards = $('wf-hooks');
    if (!track || !fill || !cards) return;
    // The cards are in the HTML with their text; the timeline and its play button are added here.
    var cs = Array.prototype.slice.call(cards.children), evs = [];
    var HOOKS = cs.map(function (c) { return { at: +c.getAttribute('data-at') }; });
    track.hidden = false;
    cs.forEach(function (c, i) {
      var h = HOOKS[i];
      var e = document.createElement('div'); e.className = 'wf-ev'; e.style.left = h.at + '%'; tint(e, c.getAttribute('data-c'));
      var sp = document.createElement('span'); sp.textContent = c.getAttribute('data-lbl'); e.appendChild(sp); track.appendChild(e); evs.push(e);
      tint(c, c.getAttribute('data-c'), c.getAttribute('data-s'));
    });
    function paint(pct) {
      fill.style.width = pct + '%';
      HOOKS.forEach(function (h, i) { var lit = pct >= h.at && pct < h.at + 12; evs[i].classList.toggle('lit', lit); cs[i].classList.toggle('lit', lit); });
    }
    var btn = $('wf-hooks-play');
    function rest() { fill.style.width = '100%'; evs.forEach(function (e) { e.classList.add('lit'); }); cs.forEach(function (c) { c.classList.remove('lit'); }); }
    if (reduce) { rest(); return; }
    // One pass, started when the timeline is on screen; the button pauses, resumes and replays it.
    var DUR = 14000, elapsed = 0, last = null, running = false, started = false, frameId = null;
    function label(t) { if (btn) btn.textContent = t; }
    function frame(ts) {
      if (last !== null) elapsed += ts - last;
      last = ts;
      paint(Math.min(elapsed / DUR * 100, 100));
      if (elapsed >= DUR) { running = false; rest(); label('Replay'); return; }
      frameId = requestAnimationFrame(frame);
    }
    function run() { running = true; started = true; last = null; label('Pause'); frameId = requestAnimationFrame(frame); }
    // The page starts it once; a reader who already pressed the button keeps what they chose.
    function begin() { if (!started) run(); }
    label('Play'); if (btn) btn.hidden = false;
    function pause() { running = false; cancelAnimationFrame(frameId); label('Resume'); }
    if (btn) btn.addEventListener('click', function () {
      if (running) pause();
      else { if (elapsed >= DUR) { elapsed = 0; evs.forEach(function (e) { e.classList.remove('lit'); }); } run(); }
    });
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(function (es, o) { if (es[0].isIntersecting) { begin(); o.disconnect(); } }, { threshold: 0.4 }).observe(track);
    } else begin();
  })();

  /* The hook and skill lines quote the plugin's own wording; the task is an example. */
  var SESSION = [
    { ch: 'Session starts', lane: 0, lines: [
      ['cmd', '$ claude'],
      ['hook', 'SessionStart · Vault: 3 inbox notes older than 7 days. ' + /*quote:plugin/hooks/notices.py*/ 'Ask for brain-review.']
    ] },
    { ch: 'Asks before risk', lane: 1, lines: [
      ['you', '> Add retries with backoff to the webhook handler'],
      ['cmd', '$ pnpm add p-retry'],
      ['ask', 'guard asks · ' + /*quote:plugin/hooks/guard_core.py*/ 'Dependency install, update or removal rewrites dependencies and the lockfile.'],
      ['you', '  Allow? yes']
    ] },
    { ch: 'Stops a retry loop', lane: 2, lines: [
      ['cmd', '$ pnpm test webhooks   ✗ failed (third time)'],
      ['hook', 'PostToolUseFailure · ' + /*quote:plugin/hooks/repeat-failure.py fill=Bash,3*/ 'developer-os: this exact Bash call has failed 3 times, each within 10 minutes of the last. If nothing changed between the runs, do not run it again unchanged: read the error, find the cause, then change the approach or ask the user.']
    ] },
    { ch: 'A second agent reviews', lane: 2, lines: [
      ['you', '> review my changes'],
      ['dim', '  code-review · developer-os:code-reviewer, an agent that did not write this code'],
      ['out', 'Verdict: REQUEST_CHANGES'],
      ['ask', 'P1 src/webhooks/retry.ts:42  a retried event skips the stored result and is processed twice'],
      ['out', 'P3 src/webhooks/retry.ts:18  name the 16000 ms ceiling'],
      ['ask', /*quote:plugin/skills/code-review/SKILL.md*/ 'A) fix every finding, P3 included (recommended) B) fix the P0, P1 and P2 findings C) fix the P0 and P1 findings D) stop here'],
      ['you', '  A'],
      ['ok', 'Fixed both; pnpm test webhooks: 18 passed']
    ] },
    { ch: 'Commits with a check', lane: 3, lines: [
      ['cmd', '$ git commit -m "fix: back off webhook retries"'],
      ['hook', 'PreToolUse · ' + /*quote:plugin/hooks/guard_core.py*/ 'If the fast check did not pass before this commit, run it now and fix in a new commit (core rules).']
    ] },
    { ch: 'Keeps a decision (vault)', lane: 4, lines: [
      ['you', '> capture the decision: retries back off at 1, 4 and 16 seconds'],
      ['dim', '  _inbox/retry-backoff-schedule.md · type: decision · summary: "Webhook retries back off at 1, 4 and 16 seconds."'],
      ['ask', 'Write this note? yes / inbox / no'],
      ['you', '  inbox'],
      ['out', 'Wrote _inbox/retry-backoff-schedule.md (status: inbox)']
    ] },
    { ch: 'You decide what stays', lane: 5, lines: [
      ['ok', 'Done: retry backoff; fast check green (lint, types, 18 tests)'],
      ['ask', 'Not done: the e2e retry test, blocked on a staging key'],
      ['acc', 'Needs you: approve the push of fix/webhook-retries'],
      ['hook', 'Stop · ' + /*quote:plugin/hooks/capture-nudge.py fill=34*/ 'developer-os: this session made 34 tool calls. Run the developer-os:session-retro skill: propose the wrap-up to the user and apply only what they approve. If nothing qualifies, end your turn with no output.'],
      ['out', '1. Promote _inbox/retry-backoff-schedule.md after review   2. Delete the finished plan'],
      ['you', '> 2']
    ] }
  ];
  (function term() {
    var out = $('wf-term'), chips = $('wf-term-steps'), btn = $('wf-term-play');
    if (!out || !chips) return;
    // The whole transcript is in the HTML for a reader without scripts; the chips and the play button ship hidden and show here.
    chips.hidden = false; if (btn && btn.parentNode) btn.parentNode.hidden = false;
    var chipEls = [], ops = [], idx = 0, k = 0, cur = null, timer = null, paused = false, started = false;
    function line(kind, text) {
      // Follow the newest line only while the reader is already at the bottom.
      var follow = out.scrollHeight - out.scrollTop - out.clientHeight < 40;
      var d = document.createElement('div'); d.className = 'tl-' + kind; d.textContent = text; out.appendChild(d);
      if (follow) out.scrollTop = out.scrollHeight;
      return d;
    }
    var lanes = document.querySelectorAll('#sysmap .lane');
    // The hero map's lane for the playing chapter carries .cur, so the two read as one session.
    function mark(i) {
      chipEls.forEach(function (c, j) { c.setAttribute('aria-current', j === i ? 'step' : 'false'); });
      Array.prototype.forEach.call(lanes, function (l) { l.classList.toggle('cur', started && +l.getAttribute('data-ch') === SESSION[i].lane); });
    }
    function renderUpTo(n) { out.textContent = ''; for (var i = 0; i < n; i++) SESSION[i].lines.forEach(function (l) { line(l[0], l[1]); }); }
    function label(t) { if (btn) btn.textContent = t; }
    // One queue and one timer, so pause, resume and jump never leave a stray timeout behind.
    function tick() {
      timer = null;
      if (paused) return;
      var op = ops[idx];
      if (!op) { label('Replay'); return; }
      if (op.chap !== undefined) { mark(op.chap); idx++; return later(0); }
      if (op.wait) { idx++; return later(op.wait); }
      if (op.typed) {
        if (k === 0) cur = line(op.kind, '');
        cur.textContent = op.text.slice(0, ++k);
        if (k < op.text.length) return later(24);
        k = 0; idx++; return later(450);
      }
      line(op.kind, op.text); idx++; later(650);
    }
    function later(ms) { timer = setTimeout(tick, ms); }
    function playFrom(i) {
      started = true; clearTimeout(timer); renderUpTo(i);
      ops = []; idx = 0; k = 0; paused = false;
      for (var c = i; c < SESSION.length; c++) {
        ops.push({ chap: c });
        SESSION[c].lines.forEach(function (l) { ops.push({ kind: l[0], text: l[1], typed: l[0] === 'cmd' || l[0] === 'you' }); });
        ops.push({ wait: 1100 });
      }
      label('Pause'); tick();
    }
    SESSION.forEach(function (s, i) {
      var b = document.createElement('button'); b.type = 'button'; b.textContent = s.ch;
      b.addEventListener('click', function () { if (reduce) { renderUpTo(i + 1); mark(i); } else playFrom(i); });
      chips.appendChild(b); chipEls.push(b);
    });
    if (btn) btn.addEventListener('click', function () {
      if (!ops[idx]) return playFrom(0);
      paused = !paused; label(paused ? 'Resume' : 'Pause');
      if (!paused && !timer) tick();
    });
    if (reduce) { renderUpTo(SESSION.length); mark(SESSION.length - 1); if (btn) btn.hidden = true; return; }
    renderUpTo(1); mark(0); label('Play');
    function begin() { if (!started) playFrom(1); }
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(function (es, o) { if (es[0].isIntersecting) { begin(); o.disconnect(); } }, { threshold: 0.3 }).observe(out);
    } else begin();
  })();

  (function sysmap() {
    var map = $('sysmap');
    if (!map || reduce) return;
    var lanes = map.querySelectorAll('.lane'), prompt = map.querySelector('.lane-prompt'), i = -1;
    function step() {
      if (i >= 0) lanes[i].classList.remove('lit');
      i++;
      if (i >= lanes.length) { map.classList.remove('playing'); if (prompt) prompt.textContent = ''; return; }
      lanes[i].classList.add('lit');
      if (prompt && lanes[i].contains(prompt)) {
        prompt.textContent = 'Allow?';
        setTimeout(function () { prompt.textContent = 'Allow? yes'; }, 700);
        return setTimeout(step, 1700);
      }
      setTimeout(step, 650);
    }
    function play() { map.classList.add('playing'); setTimeout(step, 300); }
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(function (es, o) { if (es[0].isIntersecting) { play(); o.disconnect(); } }, { threshold: 0.6 }).observe(map);
    } else play();
  })();

  /* Each reason quotes REASONS in plugin/hooks/guard_core.py, with the suffix the guard adds. */
  (function tryGuard() {
    var out = $('try-out'), box = $('try-guard');
    if (!out || !box) return;
    box.hidden = false;
    var REASONS = {
      push: /*quote:plugin/hooks/guard_core.py*/ 'Force push can overwrite others\' commits; use --force-with-lease alone.',
      destroy: /*quote:plugin/hooks/guard_core.py*/ 'This deletes files outside a temp directory or discards uncommitted work; git cannot bring back uncommitted changes or untracked files.',
      install: /*quote:plugin/hooks/guard_core.py*/ 'Dependency install, update or removal rewrites dependencies and the lockfile.',
      infra: /*quote:plugin/hooks/guard_core.py*/ 'This destroys infrastructure or data, or deploys to production; git cannot bring it back.'
    };
    var btns = box.querySelectorAll('button[data-cmd]'), timer = null;
    function line(kind, text) { var d = document.createElement('div'); d.className = 'tl-' + kind; d.textContent = text; out.appendChild(d); return d; }
    function rest(rule) {
      if (rule) {
        line('ask', 'guard asks · ' + REASONS[rule] + ' [guard:' + rule + '; quiet: add "' + rule + '" to "quiet" in ~/.claude/developer-os-guard.json]');
        line('you', '  Allow? yes / no');
        out.scrollTop = out.scrollHeight;
      } else {
        line('dim', '  No question: the command is on none of the guard\'s lists, so Claude Code\'s own permission rules decide.');
      }
    }
    function run(b) {
      clearTimeout(timer); out.textContent = '';
      Array.prototype.forEach.call(btns, function (x) { x.setAttribute('aria-pressed', x === b ? 'true' : 'false'); });
      var cmd = '$ ' + b.getAttribute('data-cmd'), rule = b.getAttribute('data-rule');
      if (reduce) { line('cmd', cmd); return rest(rule); }
      // The live region stays busy while the command types, so a screen reader announces the whole result once.
      var el = line('cmd', ''), k = 0;
      out.setAttribute('aria-busy', 'true');
      (function type() {
        el.textContent = cmd.slice(0, ++k);
        timer = setTimeout(k < cmd.length ? type : function () { rest(rule); out.setAttribute('aria-busy', 'false'); }, k < cmd.length ? 22 : 350);
      })();
    }
    Array.prototype.forEach.call(btns, function (b) { b.setAttribute('aria-pressed', 'false'); b.addEventListener('click', function () { run(b); }); });
  })();
})();
