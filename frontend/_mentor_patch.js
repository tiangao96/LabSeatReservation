/* _mentor_patch.js - mentor query page (v20260913c)
 * Background: the menu table has an iframe_src column, but the menu-to-route converter in
 *      this build whitelists only title/icon/order/component/badge/children, so iframe_src
 *      and link are dropped. This patch therefore adds meta.iframeSrc to the /lab/mentor
 *      route at runtime, so the framework's own IFrameRouterView renders the embedded page.
 * Safety: additive assignment only; if the router cannot be reached it exits silently and
 *      affects no existing behaviour. It also provides an idempotent fallback for the floor-plan mentor highlight (see below).
 */
(function () {
  'use strict';
  var PATH = '/lab/mentor', NAME = 'lab_mentor', SRC = '/mentor.html?v=20260913c';
  var timer = null, tries = 0;

  function apply() {
    try {
      var host = document.querySelector('#app');
      var app = host && host.__vue_app__;
      var cfg = app && app.config;
      var gp = cfg && cfg.globalProperties;
      var router = gp && gp.$router;
      if (!router || typeof router.getRoutes !== 'function') return false;
      var routes = router.getRoutes(), hit = null, i;
      for (i = 0; i < routes.length; i++) {
        var r = routes[i];
        if (r.path === PATH || r.name === NAME) { hit = r; break; }
      }
      if (!hit) return false;
      if (!hit.meta) hit.meta = {};
      if (hit.meta.iframeSrc !== SRC) {
        hit.meta.iframeSrc = SRC;
        if (window.console && console.log) console.log('[mentor] iframeSrc ->', SRC, 'on', hit.path);
      }
      return true;
    } catch (e) { return false; }
  }

  function run(limit) {
    if (timer) return;
    tries = 0;
    timer = setInterval(function () {
      tries++;
      if (apply() || tries > limit) { clearInterval(timer); timer = null; }
    }, 500);
  }

  run(90);                                                   // first run: up to 45s
  window.addEventListener('hashchange', function () { run(40); }); // re-run after a route change

  /* ===================== idempotent fallback for the floor-plan mentor highlight =====================
   * Why: in production the __fpMv2 _hiMentor runs once when the route becomes ready and caches
   * the result in _hiN, then decides 900 ms later whether to switch laboratory. If that single
   * run happens too early (cards not rendered yet / dept not filled in), the highlight is lost for good.
   * Remedy: re-apply it idempotently every 500 ms with exactly the same rule as _hiMentor
   * (.ws-dept === ?m=), writing style only when the value really changes, so the
   * MutationObserver cannot loop. Outside the workstation-view + ?m= case it returns immediately at zero cost.
   */
  var _fpM = null; // null=highlight not active, ''=nothing stored; string=the mentor name currently applied
  function _fpReadM() {
    var h = location.hash || '';
    if (h.indexOf('/lab/workstations/') < 0) return '';
    var i = h.indexOf('?');
    if (i < 0) return '';
    var ps = h.slice(i + 1).split('&');
    for (var j = 0; j < ps.length; j++) {
      var p = ps[j].split('=');
      if (p[0] === 'm' && p[1]) { try { return decodeURIComponent(p[1]); } catch (e) { return p[1]; } }
    }
    return '';
  }
  function _fpTick() {
    var m = _fpReadM();
    if (!m && _fpM === null) return;                      // not this feature's scenario: zero overhead
    var area = document.querySelector('.floor-plan-wrap .canvas-area');
    if (area) {
      var cards = area.querySelectorAll('.ws-card');
      for (var i = 0; i < cards.length; i++) {
        var c = cards[i];
        var dp = c.querySelector('.ws-dept');
        var t = dp ? (dp.innerText || '').trim() : '';
        var keep = !!m && t === m;
        var has = !!(c.style.outline && c.style.outline !== 'none');
        try {
          if (keep && !has) { c.style.outline = '3px solid #2563eb'; c.style.outlineOffset = '-2px'; }
          else if (!keep && has) { c.style.outline = ''; c.style.outlineOffset = ''; }
        } catch (e) {}
      }
    }
    _fpM = m || null;
  }
  setInterval(_fpTick, 500);
})();
