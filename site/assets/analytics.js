// Visit statistics of this website (PostHog EU, cookieless), loaded by site.js. The plugin itself sends nothing.
// What is recorded and how to switch it off: docs/workflow.md, "This website". Events: docs/development.md, "Site analytics".
(function () {
  var HOST = 'msolecki.github.io', BASE = '/developer-os/', OPT_OUT = 'dos-analytics';

  var foot = document.querySelector('.site-footer .wrap');
  if (foot) {
    var notice = document.createElement('p');
    var more = document.createElement('a');
    more.href = (document.documentElement.getAttribute('data-root') || '') + 'docs/workflow.html#this-website';
    more.textContent = 'What it records and how to switch it off';
    notice.textContent = 'This website counts visits without cookies. ';
    notice.appendChild(more);
    foot.appendChild(notice);
  }

  if (location.hostname !== HOST || location.pathname.indexOf(BASE) !== 0) return;

  var choice = new URLSearchParams(location.search).get('analytics');
  var off = choice === 'off';
  try {
    if (choice === 'off') window.localStorage.setItem(OPT_OUT, 'off');
    if (choice === 'on') window.localStorage.removeItem(OPT_OUT);
    off = off || window.localStorage.getItem(OPT_OUT) === 'off';
  } catch (e) { /* storage is blocked: the choice holds for this page only */ }
  if (off || navigator.doNotTrack === '1' || navigator.globalPrivacyControl) return;

  var page = location.pathname.slice(BASE.length).replace(/index\.html$/, '');
  var pageType = document.querySelector('.notfound') ? 'not_found' : page === '' ? 'landing' : page === 'skills/' ? 'skills_index'
    : page.indexOf('skills/') === 0 ? 'skill' : page.indexOf('docs/') === 0 ? 'docs' : 'overview';

  // The queue array.js reads when it arrives: _i holds the init calls, the array itself the captures made before that.
  var ph = window.posthog = [];
  // The first value is the project's public, write-only key: PostHog puts it in every page that uses it.
  ph._i = [['phc_AKEHqFH6t7ThCXZeeWLtB6LobugLyzPmNxMrU2Nr9aPV', {
    api_host: 'https://eu.i.posthog.com',
    ui_host: 'https://eu.posthog.com',
    defaults: '2026-08-30',
    cookieless_mode: 'always',
    person_profiles: 'never',
    capture_pageview: true,
    capture_pageleave: true,
    autocapture: true,
    capture_performance: { web_vitals: true },
    capture_exceptions: true,
    capture_heatmaps: false,
    capture_dead_clicks: false,
    disable_session_recording: true,
    disable_surveys: true,
    advanced_disable_feature_flags: true,
    // skills/index.html?q= holds what a visitor typed. The SDK masks it in the page address only; before_send covers the
    // rest, such as $referrer on the next page.
    mask_personal_data_properties: true,
    custom_personal_data_properties: ['q'],
    before_send: function (event) {
      if (!event) return event;
      [event.properties, event.$set, event.$set_once].forEach(function (props) {
        for (var key in props) if (typeof props[key] === 'string') props[key] = props[key].replace(/([?&]q=)[^&#]*/g, '$1<masked>');
      });
      if (event.properties) event.properties.page_type = pageType;
      return event;
    },
  }, 'posthog']];
  ph.__SV = 1;
  ph.people = [];

  var script = document.createElement('script');
  script.async = true;
  script.crossOrigin = 'anonymous';
  script.src = 'https://eu-assets.i.posthog.com/static/array.js';
  document.head.appendChild(script);

  function track(name, props, leaving) {
    var options = leaving ? { transport: 'sendBeacon', send_instantly: true } : {};
    if (window.posthog.capture) window.posthog.capture(name, props, options);
    else window.posthog.push(['capture', name, props, options]);
  }

  function area(el) {
    var section = el.closest('section[id]');
    return section ? section.id : el.closest('.hero') ? 'hero' : el.closest('header') ? 'header' : el.closest('footer') ? 'footer' : el.closest('#sidebar-nav') ? 'sidebar' : 'content';
  }

  function isInstall(text) { return /\/plugin (marketplace add msolecki\/|install )developer-os/.test(text); }

  if (pageType === 'not_found') track('page_not_found', { path: location.pathname });

  document.addEventListener('click', function (e) {
    var el = e.target;
    if (!el || !el.closest) return;

    var copy = el.closest('button.copy');
    if (copy) {
      var code = copy.parentElement.querySelector('code');
      if (code && isInstall(code.textContent)) track('install_command_copied', { method: 'button', area: area(copy) });
      else track('code_copied', { area: area(copy) });
      return;
    }

    var demo = el.closest('button[data-cmd]');
    if (demo) { track('guard_demo_used', { command: demo.getAttribute('data-cmd') }); return; }

    var link = el.closest('a[href]');
    if (!link) return;
    var url = new URL(link.href, location.href);
    if (url.hostname === 'github.com') {
      var path = url.pathname.replace(/\/$/, '');
      var target = path === '/msolecki/developer-os' ? 'repository' : /\/issues(\/|$)/.test(path) ? 'issues' : /\/(blob|tree)\//.test(path) ? 'file' : 'other';
      track('github_clicked', { target: target, area: area(link) }, true);
    } else if (link.closest('.btn')) {
      track('cta_clicked', { cta: link.textContent.trim(), area: area(link) }, true);
    }
  });

  document.addEventListener('copy', function (e) {
    var el = e.target && e.target.closest ? e.target : document.documentElement;
    if (isInstall(String(window.getSelection()))) track('install_command_copied', { method: 'selection', area: area(el) });
  });

  document.querySelectorAll('.faq details').forEach(function (item) {
    item.addEventListener('toggle', function () {
      if (item.open) track('faq_opened', { question: item.querySelector('summary').textContent.trim() });
    });
  });

  document.querySelectorAll('video').forEach(function (video) {
    var reached = 0;
    video.addEventListener('play', function () { track('video_played', {}); }, { once: true });
    video.addEventListener('timeupdate', function () {
      var percent = video.duration ? Math.floor(video.currentTime / video.duration * 4) * 25 : 0;
      if (percent <= reached || percent >= 100) return;
      reached = percent;
      track('video_progress', { percent: percent });
    });
    video.addEventListener('ended', function () { track('video_completed', {}); }, { once: true });
  });

  // A landing section counts as seen after a second in the middle of the screen, so a jump past it does not count.
  var sections = pageType === 'landing' && 'IntersectionObserver' in window ? document.querySelectorAll('main section[id]') : [];
  if (sections.length) {
    var timers = {};
    var seen = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        var id = entry.target.id;
        clearTimeout(timers[id]);
        if (!entry.isIntersecting) return;
        timers[id] = setTimeout(function () { seen.unobserve(entry.target); track('section_viewed', { section: id }); }, 1000);
      });
    }, { rootMargin: '-50% 0px -50% 0px' });
    sections.forEach(function (section) { seen.observe(section); });
  }

  var filter = document.getElementById('skill-filter');
  if (filter) {
    var typing = null;
    var report = function (source, leaving) {
      typing = null;
      if (filter.value.trim()) track('skill_filter_used', { source: source, results: document.querySelectorAll('.lib li:not([hidden])').length }, leaving);
    };
    if (filter.value) report('address');
    filter.addEventListener('input', function () {
      clearTimeout(typing);
      typing = setTimeout(function () { report('typed'); }, 1500);
    });
    // A visitor who opens a match right away leaves before the timer.
    window.addEventListener('pagehide', function () {
      if (!typing) return;
      clearTimeout(typing);
      report('typed', true);
    });
  }
})();
