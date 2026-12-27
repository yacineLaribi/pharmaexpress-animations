/*
 * <pharma-mascot state="search"></pharma-mascot>
 *
 * Renders the rig to live inline SVG. Needs mascot-engine.js and rig.js loaded first.
 * Attributes: state, look ("glasses" by default, the official one, "binoculars" or "open-face"), paused, speed. Property: .state. Event: "statechange".
 * Respects prefers-reduced-motion (shows a still, representative pose of each state).
 */
(function () {
  'use strict';
  const NS = 'http://www.w3.org/2000/svg', E = window.MascotEngine;
  // the most telling moment of each loop, used when motion is reduced
  const STILL = { idle: 0, start: .4, search: .2, verify: 2.4, effort: 1.2, extend: .5, empty: 1.4, offline: 3.2, found: .4 };

  class SvgPainter {
    constructor(svg) { this.svg = svg; this.pool = []; this.cache = new WeakMap(); }
    draw(ops) {
      const { pool, cache, svg } = this;
      for (let i = 0; i < ops.length; i++) {
        const o = ops[i]; let s = pool[i];
        if (!s) { s = pool[i] = { el: document.createElementNS(NS, 'path') }; s.el.setAttribute('stroke-linecap', 'round'); s.el.setAttribute('stroke-linejoin', 'round'); svg.appendChild(s.el); }
        const el = s.el, set = (k, v) => { if (s[k] !== v) { s[k] = v; el.setAttribute(k, v); } };
        if (s.path !== o.path) { s.path = o.path; let d = cache.get(o.path); if (!d) { d = E.toD(o.path); cache.set(o.path, d); } set('d', d); }
        const m = o.m; set('transform', `matrix(${m[0].toFixed(4)} ${m[1].toFixed(4)} ${m[2].toFixed(4)} ${m[3].toFixed(4)} ${m[4].toFixed(2)} ${m[5].toFixed(2)})`);
        set('fill', o.fill || 'none'); set('stroke', o.stroke || 'none'); set('stroke-width', o.w || 0); set('opacity', o.o >= .999 ? '1' : o.o.toFixed(3));
        if (s.off) { s.off = false; el.style.display = ''; }
      }
      for (let i = ops.length; i < pool.length; i++) if (!pool[i].off) { pool[i].off = true; pool[i].el.style.display = 'none'; }
    }
  }

  class PharmaMascot extends HTMLElement {
    static get observedAttributes() { return ['state', 'look']; }
    connectedCallback() {
      if (this.svg) { this._run(); return; }
      this.rig = this._look();
      this.svg = document.createElementNS(NS, 'svg'); this.svg.setAttribute('viewBox', '0 0 1024 1024'); this.svg.setAttribute('role', 'img');
      this.svg.style.cssText = 'display:block;width:100%;height:100%;overflow:hidden';
      this.appendChild(this.svg); this.style.display = this.style.display || 'block';
      this.painter = new SvgPainter(this.svg);
      const id = this.rig.states[this.getAttribute('state')] ? this.getAttribute('state') : 'idle';
      this.player = new E.Player(this.rig, id); this._label(id);
      this.reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
      this._run();
    }
    _look() { const k = this.getAttribute('look') || 'glasses', c = PharmaMascot.looks || (PharmaMascot.looks = {}); return c[k] || (c[k] = E.withLook(window.PHARMA_RIG, k)); }
    disconnectedCallback() { cancelAnimationFrame(this.raf); }
    attributeChangedCallback(n, a, b) {
      if (!this.player || a === b) return;
      if (n === 'look') { this.rig = this._look(); this.player.set(this.player.id, this.rig); } else this.state = b;
    }
    get state() { return this.player ? this.player.id : this.getAttribute('state'); }
    set state(id) {
      if (!this.rig || !this.rig.states[id]) return;
      this.player.set(id, this.rig); this._label(id); if (this.getAttribute('state') !== id) this.setAttribute('state', id);
      this.dispatchEvent(new CustomEvent('statechange', { detail: { state: id, phrase: this.rig.states[id].phrase } }));
    }
    _label(id) { this.svg.setAttribute('aria-label', this.rig.states[id].phrase); }
    _run() {
      let last = performance.now();
      const step = (now) => {
        const dt = Math.min(.1, (now - last) / 1000); last = now;
        if (this.reduced.matches) this.painter.draw(E.buildFrame(this.rig, E.evaluate(this.rig, this.player.id, STILL[this.player.id] || 0)));
        else if (!this.hasAttribute('paused')) { this.player.tick(dt * (+this.getAttribute('speed') || 1)); const t = performance.now(); this.painter.draw(E.buildFrame(this.rig, this.player.pose())); this.cost = performance.now() - t; }
        this.raf = requestAnimationFrame(step);
      };
      cancelAnimationFrame(this.raf); this.raf = requestAnimationFrame(step);
    }
  }
  if (!customElements.get('pharma-mascot')) customElements.define('pharma-mascot', PharmaMascot);
})();
