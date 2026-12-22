// uBlock Origin's scriptlets as adblock-rust resources: node scriptlets.mjs UBLOCK_DIR OUT.json
// uBlock is GPL-3.0: fetched when the app is built (tools/build-adblock.sh), never committed.
import { writeFileSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const [ublock, out] = process.argv.slice(2);
const { builtinScriptlets } = await import(pathToFileURL(path.resolve(ublock, 'src/js/resources/scriptlets.js')));
const resources = builtinScriptlets.map(s => ({
    name: s.name,
    aliases: s.aliases ?? [],
    kind: { mime: s.name.endsWith('.js') ? 'application/javascript' : 'fn/javascript' },
    content: Buffer.from(s.fn.toString()).toString('base64'),
    dependencies: (s.dependencies ?? []).map(d => typeof d === 'string' ? d : d.details.name),
    permission: s.requiresTrust ? 1 : 0,
}));
writeFileSync(out, JSON.stringify(resources));
console.log(`ad blocker: ${resources.length} scriptlet resources`);
