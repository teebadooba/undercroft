// Save files exactly as the browser version writes them, each with how the bot plays on from it,
// so the Godot version can show that a browser save loads and carries on the same.
const { U, write, parts } = require('./golden.cjs');
const { digest, sum } = require('./golden-runs.cjs');
parts.saves = () => {
  const { Session, Store, MemoryBox, Player, Profile, Run, Upgrade } = U;
  const make = (name, { full = false, seed = 4, until = () => true, settings = null, guild = null } = {}) => {
    const s = new Session(new Store(new MemoryBox())), bot = new Player(Player.Hands.average, 3);
    s.change(p => { p.embers = 77; if (full) { Object.assign(p.ranks, Profile.full.ranks); p.deepest = 8; p.depth = 8; p.kit = 'flame'; } if (guild) guild(p); });
    if (settings) s.set(settings);
    if (seed !== null) { s.begin(seed); let n = 0; while (!until(s.run) && n < 5000) { s.act(r => bot.act(r)); s.turnPage(); n += 1; } if (!until(s.run)) throw new Error('never reached: ' + name); }
    const text = s.exportText(), saved = JSON.parse(text).run, sums = [];
    if (saved) { const run = Run.from(saved), next = new Player(Player.Hands.average, 11); sums.push(sum(digest(run))); for (let n = 0; n < 300 && run.stage !== 'over'; n++) { next.act(run); sums.push(sum(digest(run))); } }
    return { name, text, page: s.page, stage: s.run ? s.run.stage : null, sums };
  };
  write('saves', [
    make('the Guild, no run', { seed: null, guild: p => { p.buy(Upgrade.find('health')); p.runs = 3; p.wins = 1; p.feats = ['down1']; }, settings: { timing: false, slow: true } }),
    make('the map, first step'),
    make('a blow on its way', { full: true, seed: 9, until: r => r.stage === 'fight' && !!r.fight.blow && r.fight.turn >= 2 }),
    make('a hit part way', { seed: 12, until: r => r.stage === 'fight' && !!r.fight.swing }),
    make('a fight, your turn, floor 4', { full: true, seed: 21, until: r => r.stage === 'fight' && U.Fight.isYours(r.fight) && r.floorNumber >= 4 }),
    make('a check, rolled', { seed: 5, until: r => r.stage === 'check' && !!r.check.result }),
    make('a check, not yet tried', { full: true, seed: 6, until: r => r.stage === 'check' && !r.check.result }),
    make('a reward', { seed: 7, until: r => r.stage === 'reward' && r.floorNumber >= 2 }),
    make('two rewards waiting', { full: true, seed: 8, until: r => r.stage === 'reward' && r.rewards.length >= 2 }),
  ]);
};
