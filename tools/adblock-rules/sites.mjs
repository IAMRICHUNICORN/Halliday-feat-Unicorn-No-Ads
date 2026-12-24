// The site rules at build time: node sites.mjs OUT_DIR RESOURCES.json[,MORE.json] LIST.txt...
// Lists named ubo-* and brave-* are trusted. Writes OUT_DIR/sites.js and OUT_DIR/popups.json,
// with the same code the app runs when it updates the lists (app/Resources/adblock-update).
import { readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import '../../app/Resources/adblock-update/site-rules.js';

const [out, resourceFiles, ...inputs] = process.argv.slice(2);
const resources = resourceFiles.split(',').flatMap(f => JSON.parse(readFileSync(f, 'utf8')));
const lists = inputs.map(f => ({ text: readFileSync(f, 'utf8'), trusted: /^(ubo|brave)-/.test(path.basename(f)) }));
const made = globalThis.hallidaySiteRules(lists, resources);
if (!made.script) throw new Error('no site scriptlets in these lists');
writeFileSync(path.join(out, 'sites.js'), made.script);
writeFileSync(path.join(out, 'popups.json'), JSON.stringify(made.popups));
console.log(`ad blocker: scripts for ${made.hosts} sites (${Math.round(made.script.length / 1024)} KB), ${made.popups.length} pop-up hosts`);
