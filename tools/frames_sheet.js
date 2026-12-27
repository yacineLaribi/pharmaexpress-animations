// node tools/frames_sheet.js <state> <fps> <cell px> <columns> <out.svg> [look]   -> all frames of one loop on a transparent sheet
const fs = require('fs'), path = require('path'), root = path.join(__dirname, '..');
const E = require(root + '/01-svg-mascot/mascot-engine.js'), base = JSON.parse(fs.readFileSync(root + '/rig/rig.json'));
const [id, fps, cell, cols, out, look] = process.argv.slice(2), rig = E.withLook(base, look || 'glasses'), n = Math.round(rig.states[id].dur * fps), rows = Math.ceil(n / cols);
let s = `<svg xmlns="http://www.w3.org/2000/svg" width="${cols * cell}" height="${rows * cell}">`;
for (let i = 0; i < n; i++) s += `<svg x="${(i % cols) * cell}" y="${Math.floor(i / cols) * cell}" width="${cell}" height="${cell}" viewBox="0 0 1024 1024">` + E.buildFrame(rig, E.evaluate(rig, id, i / fps)).map((o) => `<path transform="matrix(${o.m.map((v) => +v.toFixed(4))})" d="${E.toD(o.path)}" ${o.fill ? `fill="${o.fill}"` : `fill="none" stroke="${o.stroke}" stroke-width="${o.w}" stroke-linecap="round"`} opacity="${+o.o.toFixed(3)}"/>`).join('') + '</svg>';
fs.writeFileSync(out, s + '</svg>'); console.log(n, cols * cell, rows * cell);
