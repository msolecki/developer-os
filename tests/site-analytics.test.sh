#!/bin/sh
# Runs site/assets/analytics.js against a stub page: where it may start, what it sends and what it never sends.
# Run from the repository root: sh tests/site-analytics.test.sh
command -v node >/dev/null 2>&1 || { [ -n "${CI:-}" ] && { echo "FAIL site-analytics: node not found" >&2; exit 1; }; echo "SKIP site-analytics: node not found"; exit 0; }
. "$(dirname "$0")/lib.sh" || exit 1
root=$(cd "$(dirname "$0")/.." && pwd) || exit 1
[ -f "$root/site/assets/analytics.js" ] || { echo "FAIL site-analytics: site/assets/analytics.js missing" >&2; exit 1; }
node - "$root/site/assets/analytics.js" "$root/site/assets/site.js" <<'JS'
const fs = require('fs')
const vm = require('vm')
const src = fs.readFileSync(process.argv[2], 'utf8')
const siteJs = fs.readFileSync(process.argv[3], 'utf8')
let failed = 0

// load(options): runs the script on a stub page and returns what it queued for PostHog and its document listeners.
function load(o = {}) {
  const url = new URL(o.url || 'https://msolecki.github.io/developer-os/')
  const listeners = {}, windowListeners = {}, added = [], observers = [], store = Object.assign({}, o.store)
  const element = () => ({ style: {}, setAttribute() {}, appendChild() {} })
  const footer = { appendChild(n) { footer.notice = n } }
  const document = {
    documentElement: { getAttribute: () => o.root || '' },
    head: { appendChild: n => added.push(n) },
    createElement: element,
    querySelector: s => s === '.site-footer .wrap' ? footer : s === '.notfound' && o.notFound ? {} : null,
    querySelectorAll: s => (o.all || {})[s] || [],
    getElementById: id => id === 'skill-filter' && o.filter || null,
    addEventListener: (type, fn) => { (listeners[type] = listeners[type] || []).push(fn) },
  }
  const timers = []
  const window = {
    localStorage: { getItem: k => k in store ? store[k] : null, setItem: (k, v) => { store[k] = v }, removeItem: k => { delete store[k] } },
    getSelection: () => o.selection || '',
    addEventListener: (type, fn) => { windowListeners[type] = fn },
    IntersectionObserver: function (fn) { observers.push(fn); this.observe = this.unobserve = () => {} },
  }
  if (o.storageBlocked) Object.defineProperty(window, 'localStorage', { get() { throw new Error('blocked') } })
  const ctx = { window, document, location: url, navigator: Object.assign({}, o.navigator), URL, URLSearchParams, IntersectionObserver: window.IntersectionObserver,
    setTimeout: fn => { timers.push(fn); return timers.length }, clearTimeout: id => { timers[id - 1] = null } }
  vm.runInNewContext(src, ctx)
  const ph = window.posthog
  return {
    started: !!ph, added, store, footer,
    config: ph && ph._i[0][1], token: ph && ph._i[0][0],
    events: () => ph.filter(c => c[0] === 'capture').map(c => ({ name: c[1], props: c[2], opts: c[3] })),
    runTimers: () => timers.splice(0).forEach(f => f && f()),
    see: entry => observers[0]([entry]), leave: () => windowListeners.pagehide(),
    fire: (type, target) => (listeners[type] || []).forEach(f => f({ target })),
  }
}
// part(extra): an element that keeps its own listeners; on(type) fires them.
const part = extra => { const l = {}; return Object.assign({ addEventListener: (type, fn) => { l[type] = fn }, on: type => l[type]() }, extra) }
// el(matches): an element whose closest() knows the selectors given as keys.
const el = (matches, extra) => Object.assign({ closest: s => matches[s] || null, getAttribute: () => null, textContent: '' }, extra)

function t(name, fn) {
  try { fn(); console.log('ok   site-analytics: ' + name) } catch (e) { failed = 1; console.error('FAIL site-analytics: ' + name + ': ' + e.message) }
}
function eq(got, want, what) {
  const g = JSON.stringify(got), w = JSON.stringify(want)
  if (g !== w) throw new Error(what + ': expected ' + w + ', got ' + g)
}

t('starts on the published site, cookieless, with replay and surveys off', () => {
  const p = load()
  eq([p.started, p.added.length], [true, 1], 'started')
  eq(p.added[0].src, 'https://eu-assets.i.posthog.com/static/array.js', 'script')
  eq([p.config.api_host, p.config.cookieless_mode, p.config.person_profiles], ['https://eu.i.posthog.com', 'always', 'never'], 'config')
  eq([p.config.disable_session_recording, p.config.disable_surveys, p.config.capture_heatmaps], [true, true, false], 'off')
  eq(/^phc_/.test(p.token), true, 'public project token')
})
t('sends nothing off the published site', () => {
  for (const url of ['http://localhost:8000/', 'file:///x/site/index.html', 'https://fork.github.io/developer-os/', 'https://msolecki.github.io/other/']) {
    const p = load({ url })
    eq([p.started, p.added.length], [false, 0], url)
  }
})
t('respects Do Not Track, Global Privacy Control and the saved opt-out', () => {
  for (const o of [{ navigator: { doNotTrack: '1' } }, { navigator: { globalPrivacyControl: true } }, { store: { 'dos-analytics': 'off' } }]) {
    const p = load(o)
    eq([p.started, p.added.length], [false, 0], JSON.stringify(o))
  }
})
t('?analytics=off saves the opt-out and ?analytics=on removes it', () => {
  const off = load({ url: 'https://msolecki.github.io/developer-os/?analytics=off' })
  eq([off.started, off.store['dos-analytics']], [false, 'off'], 'off')
  const on = load({ url: 'https://msolecki.github.io/developer-os/?analytics=on', store: { 'dos-analytics': 'off' } })
  eq([on.started, 'dos-analytics' in on.store], [true, false], 'on')
})
t('every event carries its page type, and token and distinct_id survive', () => {
  const types = {
    '': 'landing', 'index.html': 'landing', 'skills/index.html': 'skills_index', 'skills/': 'skills_index', 'skills/fix-pr.html': 'skill',
    'docs/getting-started.html': 'docs', 'docs/reference/hooks.html': 'docs', 'agents.html': 'overview',
  }
  for (const path in types) {
    const e = load({ url: 'https://msolecki.github.io/developer-os/' + path }).config.before_send({ event: '$pageview', properties: { token: 'phc_x', distinct_id: 'd' } })
    eq(e.properties, { token: 'phc_x', distinct_id: 'd', page_type: types[path] }, path)
  }
})
t('?analytics=off holds where storage is blocked', () => {
  eq(load({ url: 'https://msolecki.github.io/developer-os/?analytics=off', storageBlocked: true }).started, false, 'off')
  eq(load({ storageBlocked: true }).started, true, 'no choice')
})
t('the typed search is masked in the address, the referrer and every other property', () => {
  const c = load({ url: 'https://msolecki.github.io/developer-os/skills/fix-pr.html' }).config
  eq([c.mask_personal_data_properties, c.custom_personal_data_properties], [true, ['q']], 'masking')
  const u = 'https://msolecki.github.io/developer-os/skills/index.html?q=jan+secret&a=1#x'
  const e = c.before_send({ event: '$pageview', properties: { $referrer: u, $current_url: u, $session_entry_url: u, n: 1 }, $set_once: { $initial_referrer: u } })
  eq(/secret/.test(JSON.stringify(e)), false, 'no typed text')
  eq([e.properties.$referrer, e.properties.n], [u.replace('jan+secret', '<masked>'), 1], 'the rest stays')
})
t('the skill filter sends the number of matches, never the text, also when the visitor leaves at once', () => {
  const filter = part({ value: 'secret' })
  const p = load({ url: 'https://msolecki.github.io/developer-os/skills/?q=secret', filter, all: { '.lib li:not([hidden])': [1, 2] } })
  filter.on('input'); filter.on('input'); p.runTimers(); p.leave()
  filter.on('input'); p.leave(); p.runTimers()
  eq(p.events().map(e => [e.name, e.props]), ['address', 'typed', 'typed'].map(source => ['skill_filter_used', { source, results: 2 }]), 'events')
})
t('video stages, opened questions, seen sections and the guard demo', () => {
  const video = part({ duration: 100, currentTime: 0 })
  const item = part({ open: true, querySelector: () => ({ textContent: ' Why? ' }) })
  const p = load({ all: { video: [video], '.faq details': [item], 'main section[id]': [{}] } })
  video.on('play')
  for (const s of [10, 26, 30, 51, 76, 100]) { video.currentTime = s; video.on('timeupdate') }
  video.on('ended')
  item.on('toggle'); item.open = false; item.on('toggle')
  p.see({ target: { id: 'problem' }, isIntersecting: true }); p.see({ target: { id: 'problem' }, isIntersecting: false }); p.runTimers()
  p.see({ target: { id: 'install' }, isIntersecting: true }); p.runTimers()
  const demo = el({}, { getAttribute: () => 'git status' }); demo.closest = s => s === 'button[data-cmd]' ? demo : null
  p.fire('click', demo)
  eq(p.events().map(e => [e.name, ...Object.values(e.props)]), [['video_played'], ['video_progress', 25], ['video_progress', 50], ['video_progress', 75],
    ['video_completed'], ['faq_opened', 'Why?'], ['section_viewed', 'install'], ['guard_demo_used', 'git status']], 'events')
})
t('an unknown address is recorded as page_not_found', () => {
  const p = load({ url: 'https://msolecki.github.io/developer-os/gone', notFound: true })
  eq(p.events().map(e => [e.name, e.props]), [['page_not_found', { path: '/developer-os/gone' }]], 'event')
  eq(p.config.before_send({ event: 'x', properties: {} }).properties.page_type, 'not_found', 'type')
})
t('a copied install command and other copied code are two events, without the text', () => {
  const button = text => { const box = { querySelector: () => ({ textContent: text }) }; const b = el({ 'section[id]': { id: 'install' } }, { parentElement: box }); b.closest = (c => s => s === 'button.copy' ? b : c(s))(b.closest); return b }
  const p = load()
  p.fire('click', button('/plugin marketplace add msolecki/developer-os\n/plugin install developer-os@developer-os'))
  p.fire('click', button('npm test --secret'))
  eq(p.events().map(e => [e.name, e.props]), [['install_command_copied', { method: 'button', area: 'install' }], ['code_copied', { area: 'install' }]], 'events')
})
t('the hero is told apart from the install section', () => {
  const box = { querySelector: () => ({ textContent: '/plugin install developer-os@developer-os' }) }
  const b = el({ '.hero': {} }, { parentElement: box }); b.closest = (c => s => s === 'button.copy' ? b : c(s))(b.closest)
  const p = load()
  p.fire('click', b)
  eq(p.events()[0].props.area, 'hero', 'area')
})
t('an install command copied by selecting it counts, other selections do not', () => {
  const p = load({ selection: '/plugin install developer-os@developer-os' })
  p.fire('copy', el({}))
  eq(p.events().map(e => [e.name, e.props.method]), [['install_command_copied', 'selection']], 'install')
  const q = load({ selection: 'some paragraph' })
  q.fire('copy', el({}))
  eq(q.events(), [], 'other')
})
t('links: GitHub and calls to action are sent before the page unloads', () => {
  const link = (href, matches, text) => { const a = el(matches, { href, textContent: text || '', getAttribute: () => href }); a.closest = (c => s => s === 'a[href]' ? a : c(s))(a.closest); return a }
  const p = load()
  p.fire('click', link('https://github.com/msolecki/developer-os', { header: {} }))
  p.fire('click', link('https://github.com/msolecki/developer-os/issues', { footer: {} }))
  p.fire('click', link('https://github.com/msolecki/developer-os/blob/main/x.md', {}))
  p.fire('click', link('https://msolecki.github.io/developer-os/#install', { '.btn': {}, 'section[id]': null, header: {} }, ' Get started '))
  p.fire('click', link('https://github.com.evil.example/', {}))
  const e = p.events()
  eq(e.map(x => [x.name, x.props]), [
    ['github_clicked', { target: 'repository', area: 'header' }],
    ['github_clicked', { target: 'issues', area: 'footer' }],
    ['github_clicked', { target: 'file', area: 'content' }],
    ['cta_clicked', { cta: 'Get started', area: 'header' }],
  ], 'events')
  eq(e.every(x => x.opts.transport === 'sendBeacon' && x.opts.send_instantly === true), true, 'beacon')
})
t('a visitor sees the notice, also when nothing is sent', () => {
  eq([!!load().footer.notice, !!load({ navigator: { doNotTrack: '1' } }).footer.notice], [true, true], 'notice')
})
t('site.js loads analytics.js on every page', () => eq(/assets\/analytics\.js/.test(siteJs), true, 'loader'))
t('the skills filter finds a skill typed with spaces or hyphens', () => {
  const skills = ['bug-triage', 'pr-cycle', 'code-review'].map(name => ({ textContent: name + 'What it does.', hidden: false }))
  const filter = part({ value: '' }), status = { textContent: '' }
  const document = {
    documentElement: { getAttribute: () => '' }, body: { appendChild() {} },
    createElement: () => ({ setAttribute() {}, pathname: '/' }),
    getElementById: id => id === 'skill-filter' ? filter : id === 'skill-filter-status' ? status : null,
    querySelector: () => null, querySelectorAll: s => s === '.lib li' ? skills : [],
  }
  vm.runInNewContext(siteJs, { document, window: { addEventListener() {} }, location: { pathname: '/', search: '' }, setTimeout() {} })
  for (const [typed, want] of [['bug triage', 'bug-triage'], ['pr cycle', 'pr-cycle'], ['Code   review', 'code-review'], ['code-review', 'code-review']]) {
    filter.value = typed
    filter.on('input')
    eq([skills.filter(s => !s.hidden).map(s => s.textContent.replace('What it does.', '')), status.textContent], [[want], '1 skill matches.'], typed)
  }
})
process.exit(failed)
JS
