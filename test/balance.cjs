// node test/balance.cjs [runs]: plays seeded runs without a page, with the same seeds as the Swift balance tool.
const U = require('./load.cjs');
const n = Number(process.argv[2] ?? 200);
const { Run, Player, Profile } = U;
function report(name, profile, hands) {
  const all = [], t0 = Date.now(); let steps = 0;
  for (let i = 0; i < n; i++) { const run = new Run(profile, 1000 + i), p = new Player(hands, i + 7); steps = Math.max(steps, p.finish(run)); all.push(run); }
  const mean = f => (all.reduce((a, r) => a + f(r), 0) / n).toFixed(1);
  const reach = Array.from({ length: 9 }, (_, i) => String(Math.trunc(100 * all.filter(r => r.floorNumber > i).length / n)).padStart(3)).join('');
  console.log(name.padEnd(20), `won ${(100 * all.filter(r => r.won).length / n).toFixed(1)}%`, ' mean floor', mean(r => r.floorNumber), ' reach', reach, ' fights', mean(r => r.tally.fights), ' embers', mean(r => r.embers), ' stuck', all.filter(r => r.stage !== 'over').length, ' most acts', steps, ` ${Date.now() - t0} ms`);
}
for (const h of ['poor', 'average', 'skilled']) { report('fresh, ' + h, new Profile(), Player.Hands[h]); report('everything, ' + h, Profile.full, Player.Hands[h]); }
