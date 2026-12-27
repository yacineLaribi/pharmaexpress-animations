// Records what the JS engine draws, so the Dart tests can prove both engines agree.
//   node tools/make_parity_fixture.js
const fs = require('fs'), path = require('path'), root = path.join(__dirname, '..');
const E = require(root + '/01-svg-mascot/mascot-engine.js'), rig = JSON.parse(fs.readFileSync(root + '/rig/rig.json'));
const hex = (s) => parseInt(s.length === 4 ? s.slice(1).replace(/./g, '$&$&') : s.slice(1), 16), r = (x) => +x.toFixed(6);
// per op: colour, stroke width, opacity, matrix, number of coordinates, position-weighted checksum of the path
const pack = (ops) => ops.map((o) => [hex(o.fill || o.stroke), o.w || 0, r(o.o), ...o.m.map(r), o.path.p.length, r(o.path.p.reduce((a, v, i) => a + v * (1 + i % 7), 0))]);
const out = { poses: [], runs: [] }, looks = { '': rig, binoculars: E.withLook(rig, 'binoculars'), glasses: E.withLook(rig, 'glasses') };
for (const look in looks) for (const id in rig.states) for (const f of [0, .13, .37, .5, .71, .94]) { const t = r(rig.states[id].dur * f); out.poses.push({ look, id, t, ops: pack(E.buildFrame(looks[look], E.evaluate(looks[look], id, t))) }); }
const script = [['start', 40, 'glasses'], ['search', 9, 'glasses'], ['verify', 70, 'glasses'], ['verify', 25, 'binoculars'], ['idle', 12, 'binoculars'], ['search', 30, ''], ['offline', 150, ''], ['extend', 5, 'binoculars'], ['effort', 60, 'glasses'], ['found', 33, ''], ['empty', 80, 'binoculars'], ['idle', 20, 'glasses']];
const p = new E.Player(rig, 'idle');
for (const [id, frames, look] of script) { p.set(id, looks[look]); for (let i = 0; i < frames; i++) { p.tick(1 / 60); if (i === frames - 1 || i === 3) out.runs.push({ id, i, ops: pack(E.buildFrame(rig, p.pose())) }); } }
out.script = script;
fs.writeFileSync(root + '/02-flutter-mascot/test/parity_fixture.json', JSON.stringify(out));
console.log(out.poses.length, 'poses,', out.runs.length, 'transition frames');
