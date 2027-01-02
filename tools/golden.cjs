// Writes what the Godot version is checked against, from the JavaScript rules in rules/.
// node tools/golden.cjs [part ...]   parts: dice content guild floors runs saves. No part means all.
const fs = require('node:fs'), path = require('node:path'), zlib = require('node:zlib');
const U = require('../test/load.cjs');
const out = path.join(__dirname, '../game/tests/golden'), data = path.join(__dirname, '../game/data');
fs.mkdirSync(out, { recursive: true }); fs.mkdirSync(data, { recursive: true });
const write = (name, value, dir = out) => { const file = path.join(dir, name + '.json'); fs.writeFileSync(file, JSON.stringify(value)); console.log(name, fs.statSync(file).size, 'bytes'); };
const parts = {};

parts.dice = () => {
  const { Dice } = U, range = n => Array.from({ length: n }, (_, i) => i);
  write('dice', [1, 2, 7, 1000, 2147483647, 4294967295].map(seed => {
    const d = new Dice(seed), next = range(200).map(() => Math.round(d.next() * 4294967296));
    const below = range(50).map(() => d.below(6)), between = range(50).map(() => d.between(3, 9));
    const shuffled = d.shuffled(range(20)), weights = [1, 0, 5, 2], picks = range(50).map(() => d.pick(range(4), i => weights[i]));
    const plain = range(20).map(() => d.pick(['a', 'b', 'c'])), chance = range(40).map(() => d.chance(0.3));
    return { seed, next, below, between, shuffled, picks, plain, chance, state: d.state };
  }));
};

module.exports = { U, write, parts, out, data, zlib };
if (require.main === module) {
  for (const f of fs.readdirSync(__dirname).filter(f => /^golden-.*\.cjs$/.test(f)).sort()) require('./' + f);
  const want = process.argv.slice(2);
  for (const [name, make] of Object.entries(parts)) if (!want.length || want.includes(name)) make();
}
