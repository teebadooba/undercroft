// Loads the same scripts, in the same order, as index.html.
const fs = require('node:fs'), path = require('node:path');
const page = fs.readFileSync(path.join(__dirname, '../index.html'), 'utf8');
for (const [, src] of page.matchAll(/<script src="(rules\/[^"]+)"/g)) require('../' + src);
require('../rules/player.js');
module.exports = globalThis.Undercroft;
