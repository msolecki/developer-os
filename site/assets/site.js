// Every page sets <html data-root="../"> (the path back to site/); links below are relative to site/.
(function () {
  var NAV = [
    ['Start', [
      ['index.html', 'Home'],
      ['docs/index.html', 'Documentation index'],
      ['docs/readme.html', 'README'],
      ['docs/getting-started.html', 'Your first 30 minutes'],
      ['docs/workflow.html', 'How to work: brain + code'],
      ['workflow.html', 'Workflow at a glance'],
    ]],
    ['Product', [
      ['docs/product/overview.html', 'Product overview'],
      ['docs/product/functional-spec.html', 'Functional specification'],
      ['docs/product/decisions.html', 'Decisions'],
    ]],
    ['Architecture and reference', [
      ['docs/architecture/overview.html', 'Architecture overview'],
      ['docs/reference/hooks.html', 'Hooks reference'],
      ['docs/reference/configuration.html', 'Configuration reference'],
      ['docs/reference/skills.html', 'Skills reference'],
      ['docs/reference/agents.html', 'Agents reference'],
      ['docs/reference/output-styles.html', 'Output styles reference'],
      ['docs/reference/rules.html', 'Rules reference'],
      ['docs/reference/templates.html', 'Templates reference'],
      ['docs/reference/conventions.html', 'Conventions'],
      ['docs/glossary.html', 'Glossary'],
    ]],
    ['Components', [
      ['skills/index.html', 'Skills'],
      ['agents.html', 'Agents'],
      ['output-styles.html', 'Output styles'],
    ]],
    ['Contribute', [
      ['docs/development.html', 'Development guide'],
      ['docs/pitfalls.html', 'Pitfalls'],
      ['docs/contributing.html', 'Contributing'],
      ['docs/security.html', 'Security'],
    ]],
    ['Status', [
      ['docs/changelog.html', 'Changelog'],
      ['docs/CURRENT-STATE.html', 'Current state'],
    ]],
  ];

  var root = document.documentElement.getAttribute('data-root') || '';
  var here = location.pathname.replace(/index\.html$/, '');

  function resolvePath(href) {
    var a = document.createElement('a');
    a.href = root + href;
    return a.pathname.replace(/index\.html$/, '');
  }

  var home = resolvePath('index.html');

  // The one test both menus use. With inSection, a section's index page (docs/index.html, skills/index.html) stands for every
  // page below its folder; the site's own index.html never does, or it would be current everywhere.
  function isCurrent(href, inSection) {
    var p = resolvePath(href);
    if (p === here) return true;
    return !!inSection && p !== home && p.charAt(p.length - 1) === '/' && here.indexOf(p) === 0;
  }

  var side = document.getElementById('sidebar-nav');
  if (side) {
    var html = '';
    NAV.forEach(function (group, gi) {
      // Plain text titles, not headings: the menu comes before the page's h1, and the list is named by its title.
      html += '<p class="nav-title" id="nav-title-' + gi + '">' + group[0] + '</p><ul aria-labelledby="nav-title-' + gi + '">';
      group[1].forEach(function (item) {
        var cur = isCurrent(item[0], item[0] === 'skills/index.html') ? ' aria-current="page"' : '';
        html += '<li><a href="' + root + item[0] + '"' + cur + '>' + item[1] + '</a></li>';
      });
      html += '</ul>';
    });
    side.innerHTML = html;
    var details = side.closest('details');
    if (details) {
      details.classList.add('scripted');
      var wide = window.matchMedia('(min-width: 861px)');
      if (wide.matches) details.open = true;
      // Crossing the breakpoint after load: open at the wide layout, where the summary is hidden, closed below it.
      wide.addEventListener('change', function () { details.open = wide.matches; });
    }
  }

  document.querySelectorAll('.site-nav a').forEach(function (a) {
    var h = a.getAttribute('href');
    if (h && h.charAt(0) !== '#' && h.indexOf(':') < 0 && isCurrent(h.slice(root.length), true)) a.setAttribute('aria-current', 'page');
  });

  var article = document.querySelector('.prose');
  var heads = article ? article.querySelectorAll('h2[id], h3[id]') : [];
  heads.forEach(function (h) {
    var a = document.createElement('a');
    a.className = 'anchor';
    a.href = '#' + h.id;
    a.setAttribute('aria-label', 'Link to this section');
    a.textContent = '#';
    // The heading is named by its own text, not by the link inside it.
    var label = document.createElement('span');
    label.id = h.id + '-label';
    while (h.firstChild) label.appendChild(h.firstChild);
    h.appendChild(label);
    h.setAttribute('aria-labelledby', label.id);
    h.appendChild(a);
  });

  var toc = document.getElementById('toc');
  if (toc && heads.length > 1) {
    var list = '<p>On this page</p><ul>';
    heads.forEach(function (h) {
      var copy = h.cloneNode(true);
      copy.querySelectorAll('.anchor').forEach(function (a) { a.remove(); });
      var text = copy.textContent;
      list += '<li class="' + h.tagName.toLowerCase() + '"><a href="#' + h.id + '">' + text.replace(/</g, '&lt;') + '</a></li>';
    });
    toc.innerHTML = list + '</ul>';
    if ('IntersectionObserver' in window) {
      var links = toc.querySelectorAll('a');
      var io = new IntersectionObserver(function (entries) {
        entries.forEach(function (e) {
          if (!e.isIntersecting) return;
          links.forEach(function (l) { l.classList.toggle('active', l.getAttribute('href') === '#' + e.target.id); });
        });
      }, { rootMargin: '0px 0px -75% 0px' });
      heads.forEach(function (h) { io.observe(h); });
    }
  } else if (toc) {
    toc.remove();
  }

  // One status region says the result of a copy: a live region on the button itself is often not announced when only its text changes.
  var copyStatus = document.createElement('div');
  copyStatus.className = 'sr-only';
  copyStatus.setAttribute('role', 'status');
  document.body.appendChild(copyStatus);
  function say(msg) { copyStatus.textContent = ''; setTimeout(function () { copyStatus.textContent = msg; }, 50); }

  var copyCount = 0;
  document.querySelectorAll('pre, .install-line').forEach(function (pre) {
    // A code block scrolls sideways, so its scroll box takes focus; an install line wraps its command and has nothing to scroll.
    var box = pre.tagName === 'PRE' ? pre.querySelector('code') || pre : null;
    if (box && !box.hasAttribute('tabindex')) box.setAttribute('tabindex', '0');
    copyCount += 1;
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'copy';
    btn.textContent = 'Copy';
    btn.setAttribute('aria-label', pre.getAttribute('data-copy-label') || 'Copy code block ' + copyCount);
    btn.addEventListener('click', function () {
      var code = pre.querySelector('code') || pre;
      if (!navigator.clipboard) { btn.textContent = 'Select and copy'; say('Copying is not available here; select the text and copy it'); return; }
      navigator.clipboard.writeText(code.textContent.replace(/\n$/, '')).then(function () {
        btn.textContent = 'Copied'; say('Copied');
        setTimeout(function () { btn.textContent = 'Copy'; }, 1600);
      }, function () { btn.textContent = 'Select and copy'; say('Copying failed; select the text and copy it'); });
    });
    pre.appendChild(btn);
  });

  // A box that scrolls sideways takes focus and has a name, so the keyboard can scroll it and a screen reader says what it holds.
  var scrollBoxes = document.querySelectorAll('.table-wrap, .wf-scroll');
  function scrollName(box) {
    for (var n = box; n && n.nodeType === 1 && n !== document.body; n = n.parentElement) {
      for (var e = n.previousElementSibling; e; e = e.previousElementSibling) {
        if (/^H[1-4]$/.test(e.tagName)) {
          var copy = e.cloneNode(true);
          copy.querySelectorAll('.anchor').forEach(function (a) { a.remove(); });
          return copy.textContent.trim();
        }
      }
    }
    return box.querySelector('table') ? 'Table' : 'Diagram';
  }
  function markScrollBoxes() {
    scrollBoxes.forEach(function (box) {
      if (box.scrollWidth > box.clientWidth + 1) {
        if (box.hasAttribute('data-scroll-set') || !box.hasAttribute('tabindex')) {
          box.setAttribute('tabindex', '0'); box.setAttribute('data-scroll-set', '');
          box.setAttribute('role', 'region'); box.setAttribute('aria-label', scrollName(box));
        }
      } else if (box.hasAttribute('data-scroll-set')) {
        ['tabindex', 'role', 'aria-label', 'data-scroll-set'].forEach(function (a) { box.removeAttribute(a); });
      }
    });
  }
  markScrollBoxes();
  window.addEventListener('load', markScrollBoxes);
  window.addEventListener('resize', markScrollBoxes);

  // The on-page contents step aside while a wide diagram passes them.
  var figs = document.querySelectorAll('.table-wrap.wide-fig');
  if (figs.length) {
    var dlg = null, figHome = null, figOpener = null;
    var figTitle = function (wrap) {
      for (var e = wrap.previousElementSibling; e; e = e.previousElementSibling) {
        if (/^H[1-4]$/.test(e.tagName)) {
          var copy = e.cloneNode(true);
          copy.querySelectorAll('.anchor').forEach(function (a) { a.remove(); });
          return copy.textContent;
        }
      }
      return 'Diagram';
    };
    var openFig = function (wrap, btn) {
      var svg = wrap.querySelector('svg');
      if (!svg) return;
      if (!dlg) {
        dlg = document.createElement('dialog');
        dlg.className = 'fig-dialog';
        dlg.innerHTML = '<div class="fig-bar"><span></span><button type="button" class="wf-btn">Close</button></div><div class="fig-body" tabindex="0"></div>';
        document.body.appendChild(dlg);
        dlg.querySelector('button').addEventListener('click', function () { dlg.close(); });
        // Escape closes a modal dialog by itself; either way the diagram goes back and focus returns to its button.
        dlg.addEventListener('close', function () {
          var moved = dlg.querySelector('.fig-body svg');
          if (moved && figHome) figHome.appendChild(moved);
          if (figHome) figHome.style.minHeight = '';
          document.documentElement.classList.remove('fig-lock');
          if (figOpener) figOpener.focus();
        });
      }
      figHome = wrap; figOpener = btn;
      var title = figTitle(wrap);
      dlg.setAttribute('aria-label', title + ', full size');
      dlg.querySelector('.fig-bar span').textContent = title;
      wrap.style.minHeight = wrap.offsetHeight + 'px';
      dlg.querySelector('.fig-body').appendChild(svg);
      document.documentElement.classList.add('fig-lock');
      dlg.showModal();
    };
    if (window.HTMLDialogElement) {
      figs.forEach(function (wrap) {
        var p = document.createElement('p');
        p.className = 'fig-tools';
        var btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'wf-btn';
        btn.textContent = 'Open full size';
        btn.setAttribute('aria-label', 'Open full size: ' + figTitle(wrap));
        btn.addEventListener('click', function () { openFig(wrap, btn); });
        p.appendChild(btn);
        wrap.insertAdjacentElement('afterend', p);
      });
    }
    if (toc && toc.isConnected) {
      var asked = false;
      var clearToc = function () {
        asked = false;
        var t = toc.getBoundingClientRect(), hit = false;
        if (t.width) {
          figs.forEach(function (f) {
            var r = f.getBoundingClientRect();
            if (r.right > t.left - 8 && r.bottom > t.top - 8 && r.top < t.bottom + 8) hit = true;
          });
        }
        toc.classList.toggle('is-covered', hit);
      };
      var askClear = function () { if (!asked) { asked = true; requestAnimationFrame(clearToc); } };
      window.addEventListener('scroll', askClear, { passive: true });
      window.addEventListener('resize', askClear);
      clearToc();
    }
  }

  // 404.html sets <base>, so a "#id" link there would lead to the base URL: move within the page instead.
  if (document.querySelector('base')) {
    document.querySelectorAll('a[href^="#"]').forEach(function (a) {
      a.addEventListener('click', function (e) {
        var target = document.getElementById(a.getAttribute('href').slice(1));
        if (!target) return;
        e.preventDefault();
        if (!target.hasAttribute('tabindex')) target.setAttribute('tabindex', '-1');
        target.focus();
        target.scrollIntoView();
      });
    });
  }

  document.querySelectorAll('[data-needs-script]').forEach(function (el) { el.hidden = false; });

  var filter = document.getElementById('skill-filter');
  if (filter) {
    // The count goes to a role="status" element, so a screen reader hears how many skills the filter left.
    var status = document.getElementById('skill-filter-status');
    // Skill names are hyphenated, and a visitor types them with spaces.
    var plain = function (s) { return s.toLowerCase().replace(/[-\s]+/g, ' ').trim(); };
    filter.addEventListener('input', function () {
      var q = plain(filter.value);
      var shown = 0;
      document.querySelectorAll('.lib li').forEach(function (li) {
        li.hidden = q && plain(li.textContent).indexOf(q) < 0;
        if (!li.hidden) shown++;
      });
      document.querySelectorAll('.lib-group').forEach(function (g) {
        g.hidden = !g.querySelector('.lib li:not([hidden])');
      });
      if (status) status.textContent = !q ? '' : shown === 0 ? 'No skill matches.' : shown === 1 ? '1 skill matches.' : shown + ' skills match.';
    });
    // skills/index.html?q=review arrives filtered: the form on 404.html sends its query this way.
    var asked0 = window.URLSearchParams ? new URLSearchParams(location.search).get('q') : '';
    if (asked0) {
      filter.value = asked0;
      filter.dispatchEvent(new Event('input'));
    }
  }

  // Visit statistics; last, so the page above works when a blocker stops them.
  var stats = document.createElement('script');
  stats.src = root + 'assets/analytics.js';
  document.body.appendChild(stats);
})();
