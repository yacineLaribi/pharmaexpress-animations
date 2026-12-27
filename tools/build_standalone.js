// One self-contained animated .svg per state (engine + rig embedded). Open in a browser, or use with <object>/<iframe>.
//   node tools/build_standalone.js
const fs = require('fs'), path = require('path'), root = path.join(__dirname, '..'), dir = root + '/01-svg-mascot/standalone';
const engine = fs.readFileSync(root + '/01-svg-mascot/mascot-engine.js', 'utf8'), base = JSON.parse(fs.readFileSync(root + '/rig/rig.json'));
const { withLook } = require(root + '/01-svg-mascot/mascot-engine.js');
for (const d of ['binoculars', 'open-face']) fs.mkdirSync(`${dir}/${d}`, { recursive: true });
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
for (const [look, sub] of [['glasses', ''], ['binoculars', 'binoculars/'], ['', 'open-face/']]) for (const id in base.states) {
  const rig = withLook(base, look), one = { ...rig, looks: {}, states: { [id]: rig.states[id] } };
  fs.writeFileSync(`${dir}/${sub}${id}.svg`, `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" role="img"><title>${esc(rig.states[id].phrase)}</title><g id="m" stroke-linecap="round" stroke-linejoin="round"/><script><![CDATA[
${engine}
(function(){var E=self.MascotEngine,rig=${JSON.stringify(one)},g=document.getElementById('m'),pool=[],t0=performance.now(),still=matchMedia('(prefers-reduced-motion: reduce)').matches;
function f(now){var ops=E.buildFrame(rig,E.evaluate(rig,'${id}',still?.4:Math.max(0,now-t0)/1000)),i=0;for(;i<ops.length;i++){var o=ops[i],e=pool[i];if(!e){e=pool[i]=document.createElementNS('http://www.w3.org/2000/svg','path');g.appendChild(e)}if(e._p!==o.path){e._p=o.path;e.setAttribute('d',o.path._d||(o.path._d=E.toD(o.path)))}e.setAttribute('transform','matrix('+o.m.map(function(v){return v.toFixed(4)}).join(' ')+')');e.setAttribute('fill',o.fill||'none');e.setAttribute('stroke',o.stroke||'none');e.setAttribute('stroke-width',o.w||0);e.setAttribute('opacity',o.o.toFixed(3));e.style.display=''}for(;i<pool.length;i++)pool[i].style.display='none';if(!still)requestAnimationFrame(f)}
requestAnimationFrame(f)})();
]]></script></svg>`);
}
console.log('standalone:', fs.readdirSync(dir).length, 'entries,', fs.readdirSync(dir + '/open-face').length, 'open-face');
