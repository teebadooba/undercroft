// The content tables, as the JavaScript constructors leave them, and every text the rules build from them.
const { U, write, parts, data } = require('./golden.cjs');
parts.content = () => {
  const { School, Ability, Skill, Relic, Item, Villain, Region, Check, Kit, Upgrade, Depth, Feat, Tally, Timing, Tempo, Settings, Run, Floor, Player } = U;
  write('content', {
    schools: School.allCases.map(id => ({ id, name: School.name(id), line: School.line(id) })),
    abilities: Ability.allCases,
    strike: Skill.strike, guardUp: Skill.guardUp, skills: Skill.book,
    relics: Relic.all, items: Item.all, villains: Villain.all, regions: Region.all, lastFloor: Region.lastFloor,
    checks: Check.all, kits: Kit.all, training: Upgrade.training, depthRules: Depth.rules,
    feats: Feat.all.map(({ id, name, text, embers }) => ({ id, name, text, embers })),
    tally: Tally(), timing: Timing, tempo: Tempo, settings: Settings(),
    run: { slots: Run.slots, topLevel: Run.topLevel, lampOil: Run.lampOil, lampBonus: Run.lampBonus },
    floor: { width: Floor.width, height: Floor.height }, hands: Player.Hands,
  }, data);
  write('texts', {
    skills: [Skill.strike, Skill.guardUp, ...Skill.book].map(s => ({ id: s.id, isAttack: s.isAttack, texts: [1, 2, 3].map(l => s.text(l)), clamped: [s.text(0), s.text(9)] })),
    abilities: Ability.allCases.map(Ability.name),
    floors: Array.from({ length: Region.lastFloor }, (_, i) => ({ region: Region.at(i + 1).id, name: Region.floorName(i + 1), text: Region.text(i + 1) })),
    counts: { skills: Skill.book.length, relics: Relic.all.length, items: Item.all.length, villains: Villain.all.length, checks: Check.all.length, kits: Kit.all.length, training: Upgrade.training.length, feats: Feat.all.length },
  });
};
