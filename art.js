// Every picture in the game, drawn from the rows of letters below. One letter is one pixel, one palette for all.
// A row half as wide as the picture is mirrored. Screen pixels per picture pixel are always a whole number.
(function (U) {
  'use strict';
  const palette = { k: '#12161d', s: '#2b2b3d', g: '#5b6078', G: '#9aa5b5', w: '#f5eddb', b: '#cbb98d', r: '#94302f', R: '#f0685c', o: '#e08a3c', y: '#ffc752', n: '#57392a', N: '#94663f', t: '#1f5560', T: '#3f9aa0', c: '#9be0e0', m: '#356030', M: '#7dc778', p: '#47306a', P: '#a579d6', f: '#d9a07a', u: '#3d6596', v: '#78bde6' };
  const art = {
    // Heroes, one for each kit
    'hero-hook': '....kkkkkk......|...kGGGGGGk.....|...kGwGGGGk.....|...kGkkkkGk.....|...kGGkkGGk.....|...kGGkkGGk.....|..kkkGkkGkkk....|.kkkkkkkrrrrk...|kNNbNNkrrrrrkkk.|kbbbbbkRrrrrkGk.|kNNbNNkRRrrrkyyk|kbbbbbkRRrrrkwyk|kNNbNNkRRrrrkyyk|.kNbNkkRrrrrkkk.|..kkkkkkkkkkk...|....kggkkggk....',
    'hero-flame': '............kkkk|....kkkkkk..kyyk|...kNNNNNNk.kwyk|.kkNNNNNNNNkkyyk|.kkkkkkkkkkkkkkk|....kcfckk...kNk|...kwffffwk..kNk|...kwwwwwwk..kNk|....kwwwwk.kkkNk|..kkoowwookTTfNk|.kTkooooookTkkNk|.kTkoNNNNok..kNk|.kfkoNNNNok..kNk|..kkooooook..kNk|...kooooook..kNk|...kkkkkkkk..kkk',
    'hero-bell': '.......kk.......|.....kknnkk..kk.|....knnnnnnkkNk.|....knffffnkyyk.|....kfkffkfkyyyk|....kffkkffkyyyk|.....kffffkkkkk.|....kkrrrrkwwk..|..kwwkrrkwwwk...|.kwwkwwwwwkk....|.kfkkwwwwwwk....|kkkk.kwwbwwk....|kyyk.kwwbwwk....|kwyk.kwwbwwwk...|kyykkwwwbwwwk...|kkkkkkkkkkkkk...',
    'hero-shadow': '....kkkkkk......|..kkyyyyyyk.....|.kyyyyyyyyyk....|kkyyykkkkkyk....|.kkykwkkwkyk....|.krkykkkkkyk..kk|krrkkyyyyyk..kGk|kkk.kkkkkk..kGk.|...kyyyyyyk.kGk.|..kyyyyyyyykGk..|kkkyyyyyyyyfNk..|kyykyyyyyykkk...|kwykyyyyyyk.....|kyykkykkyykk....|kkkkuuk.kuuk....|..kkkk..kkkk....',
    // The Cisterns
    nipper: '........|..kk....|..kuk...|..kvuk..|..kuuukk|.kuuuuuu|.kuwwuuu|kkuwkwuu|.kuwwwuu|wwukkkkk|.kukwkwk|wwukrrrr|.kukwkwk|..kukkkk|...kuuuu|....kkkk',
    spitter: '........|........|..kkkk..|.kyyyyk.|.kykkyk.|.kkyykkk|kMMkkMMM|kMMMMMMM|kmMkkkkk|kMkbbbbc|kMMkbbbc|kmMMkkkc|kMmMMbbb|kMMkMbbb|kMMMkkkk|kkkkkkkk',
    reader: '.......c|.......c|..kkkkkc|..kNcccc|...kNNNN|...kukkk|...kuuuu|....kuuk|....kuck|....kukk|.....kuu|.....kuv|.....kuv|....kuuv|....kuuv|....kkkk',
    hound: '................|...kkkk.........|..kbbbnk........|.kbkbbnnk.......|kkbbbbnnk.....kk|kkbbbbnNk....kNk|.kkkkbNyk...kNk.|....kyyNNkkkkNk.|....kNNNNNNNNNk.|....kNbbNNNNNNk.|....kNbbbkNNNNk.|....kNkkNNkkNNk.|....kNk.kc.kNNk.|....kbk....kNkk.|...kbbk...kbbk..|...kkkk...kkkk..',
    thief: '...kk...........|..kPk..kk...kkk.|..kPPkkPk...kNk.|..kPfkPPk..kkkk.|..kPPPPPkkk.kwk.|.kPPwwPPPkkwyyyk|kpPPwkPPPkkyyyyk|.kkPPPPpkykyyyyk|..kkPkkpykkoyyok|.kk.kPPykk.kook.|kPPPPPyPPkk.kk..|.kk.kPPPPPk.....|kPkkkPpPPPk.....|.k..kPkkPPk.kk..|...kPPkkPPkkPk..|...kkkkkkkkkkk..',
    eel: '.......kkkkkk...|......kbbbwyk...|...kkkbbbbkwbbk.|..kwwwwbbbbbbbk.|...kwrrkkbbbbbk.|....kkkkkkNbbbk.|........kNbbbk..|..kkkkkkNbbbNkk.|.kbbNbbNbbNbbNbk|kbNbbNbbNbbNbbNk|kbbkkkkkkkkkkbbk|kNbk.......kkNbk|kbbNkkkkkkkkNbbk|.kNbbNbbNbbNbbk.|..kkbNbbNbbNkk..|....kkkkkkkk....',
    bailiff: '................|.....kkkkkk.....|....kGGGGMMk....|....kGkGGkGk....|..kkkgGGGggkkk..|.kMMGyGGGGyGGgk.|.kMGGgyGGygGGgk.|kGMGGGgyygGGGggk|kGGkGGGyyGGgkGgk|kGGkGGGooGGgkGgk|kGgkGGGGGGGgkMgk|kGgkMGGGGGggkMgk|kkkkgggkkgggkkkk|...kgGgkkgGgk...|..kgGGgkkgGggk..|..kkkkkkkkkkkk..',
    penstock: '....kkkkkkk.....|...kMMMMMMMk.kkk|..kMMmmmMMMMkNNk|.kkMmffffmMmkkgk|kRkMfkffkfMmkGGk|kRkMfyffyfMmkGk.|krkMffffffMmkGkk|kRkMmfkkfmMmkGGk|kRkMmmffmmMmkkGk|krkMkmMMmkMkffGk|kRkkmMmmMmkkfkGk|kRkkMmMMmMkkkkGk|krkmMmMMmMmk..k.|kRkmMmMMmMmkkk..|kkkmmmmmmmmkkk..|..kkkkkkkkkk....',
    // The Ossuary
    choir: '......kkkk......|.....kwwwwk.....|.kkk.kwwwwk.kkk.|kwwwkkwkkwkkwwwk|kkwkkkwkkwkkkwkk|kwwwkkwwwwkkwwwk|kwrwkkwrrwkkwrwk|kwrwkkwrrwkkwrwk|kwwwkkwwwwkkwwwk|kkkkkkkkkkkkkkkk|kwbwkkbwwbkkwbwk|kwbwkkbwwbkkwbwk|kkkkkkkkkkkkkkkk|kwbwkkbwwbkkwbwk|kwbwkkbwwbkkwbwk|kkkkkkkkkkkkkkkk',
    notary: '.........kkkk.kk|....kkkkk...kkPk|....kwwwwwk.kPPk|...kwkkwkkwkPPk.|...kwkcwckwkPk..|...kwwwwwwwkk...|....kkwwwkbk....|.kkkkkkkkkbbk...|kwwkkbbbbbbkwk..|kwwk.kbbNbbk....|kkkk.kbbNbbbk...|....kbbbNbbbk...|....kbNbNbNbbk..|...kbbkbbkbbkbk.|...kkk.kkk.kkkk.|..b..bb..b..b...',
    goose: '......kkk.......|.....kwwwk......|....kwwkwk......|..kkoowwwk......|..kooowwwk....kk|...kkkkwwk..kkGk|......kwwk.kGwGk|......kwwkkGwGwk|.....kwwwwkwGwGk|....kwwwwwwkGwk.|....kwwwwwwwkkk.|....kwwwwwwGGk..|.....kGwwwGGk...|......kkkkkk....|.......ok.ok....|......ooo.ooo...',
    fletcher: '..kk....kkkkk...|.kwk...kmmmmmk..|.wkw..kmmkkkmmk.|kwk.w.kmkwwwkmk.|kwk..wkmkkwkkmk.|kwk..wkmkwwwkmk.|kwk...wkmkkkmk..|NNNNNNNNNbbkk...|kwk...wkwwwwk...|kwk..wkkkkkkwk..|kwk..w.kwwwkkwk.|kwk.w..kkkkk.kk.|.wkw...kwwwk....|.kwk...kwkwk....|..kk...kwkwk....|.......kkkkk....',
    sleeper: '..........PPPP..|............P...|...........P....|..........PPPP..|................|..kkkkk.........|.kbbbbbkkkkkkkk.|kbNbbNbkbNbbNbbk|kbkkkbbkbNbbNbbk|kkyykkbkbNbbNbbk|kbkkkbbkbbNbbNbk|.kkkkkkkkkkkkkkk|kPPPPPPPPPPPPPPk|kkkkkwbkkkkkkkkk|.kppkwwkk..kppk.|.kkkkw.w...kkkk.',
    sexton: '....kkkkk....kk.|....kuuuuk..kGGk|....kuuuuk..kGGk|....kyyyyk..kGGk|.kkkkkkkkkkk.kNk|.kuuuuuuuuuk.kNk|..kkkffffkk..kNk|...kfkffkfk..kNk|...kwwwwwwkkkkNk|..kukwwwwkuuufNk|.kuuukwwkuuukkNk|.kukuuyuuuk..kNk|kyykuuuuuuk..kNk|kyykuuyuuuk..kNk|kkkkuuuuuuuk.kNk|...kkkkkkkkk.kkk',
    kindly: '.....kkk|....kyk.|.....kyy|...kkyyy|..kyyyyy|...kkkkk|...kMwMw|...kMwkw|...kMwkw|...kMwww|...kMkww|....kMkk|....kyyy|.....kkk|....M..M|...M...M',
    porter: '......kkkkkkkk..|.....kNNNNNNNNk.|....kNnnnynnnNNk|....kNnnyyynnnNk|..kkkkNnnynnnnNk|.kGGGGkNnynnnnNk|kGGGGGGkkynnnnNk|kGywGywkGkknnnNk|kGGGGGGkGGGknNk.|.kgGGGkGNGGGkNk.|kkkkkkGGGNGNGkk.|kGGkGGGGGGNGGGk.|kGGkGGGGGNGNGGGk|kGGkgGGGGGGGkGGk|kkkkggkkkkggkkkk|...kkkk..kkkk...',
    registrar: '....kkkkkkkk....|..kkPPPPPPPPkk..|...kkkkkkkkkky..|....kwwwwwwk.y..|.kk.kwywwywk.y..|kNNkkwkwwkwk....|.kNkkwwwwwwk....|.kNkPkwkkwkPkk..|kRRkPPkwwkPPPPPk|kkkkpNNNNNNpkkPk|.kPPkNNyyNNkkrrk|..kkkkkkkkkkrrrk|...kpNNyyNNprywk|...kpkkkkkkprrrk|..kPPNNyyNNPkkkk|..kkkkkkkkkkkk..',
    // The Foundry
    mite: '........|...N....|....N...|.....kkk|....kyyn|.kk.knnn|N.kkonno|...knoon|kk.knnoy|N.kkooyn|...knnon|kk.knnoo|N.kkonno|.k..knno|N....kkk|........',
    bellows: '............kk..|...........kNNk.|..........kNNk..|...kkkkkkkNNk...|..kNNNNNNNNk....|kkkrRRRrRRrRk...|GGkRwwRwwRrRrk..|kGkRwkRkwRRrRrk.|GGkRRRRRRrRrRrk.|kkkrRkkRRRrRrk..|..kNNNNNNNNkk...|...kkkkkkkNNk...|...kNk..kNkNNk..|...kNk..kNk.kNk.|...kkk..kkk..kk.|................',
    slinger: '............kkk.|..kkkkkkk..koyok|.kNkkkkkkkNkoook|kNkNNNNNkNk.kkk.|kk.kkkkkkk......|..kccgcckk......|..kcckcckffk....|..kkffffkkfk....|...kffffkkfk....|.kkkkkkkkffk....|kffNbbNbbkk.....|kfkkbbbbk.......|kNk.koNok.......|kNk.kukkuk......|....kukkuuk.....|...kkkk.kkkk....',
    hoist: 'kkkkkkkkkkkkkkkk|yykkyykkyykkyykk|kyykkyykkyykkyyk|kkkkkkkkkkkkkkkk|..kGk.kyrk..kGk.|.kGk..kyyk...kGk|kGk....kGk....kG|kGkk..kGGk...kGk|.kkGk..kGk..kGk.|......kGGk......|.......kGk......|...kk..kGGk.....|..kGGk...kGGk...|..kGGk....kGGk..|...kGGkkkkGGk...|....kkGGGGkk....',
    mould: '......kkkk......|.....kooGGk.....|.....kokGkk.....|.....kooGGk.....|......kyGk......|...kkkkokkkkk...|..kbbbboyGGGGk..|.kbbkbbyoGGkGGk.|.kbk.kboyGGkkGGk|.kbk.kbyoGGk.kGk|.kbk.kboyGGk.kGk|kbbbkkbyoGGk.kkk|kbkbk.kNkgk.....|kkkkk.kNkgk.....|.....kNNkggk....|.....kkkkkkk....',
    triphammer: '....kkk.........|...kGGGk........|..kGGGGGk.......|.kGGGggGkk......|..kGggGkNNk.....|...kkGkkkNNk....|....kkk..kNNk...|..........kNyk..|kkkkkkkkkkkkykk.|kGGGGGGGGGGGGGGk|.kkgkkkkkkkggkk.|..kgkwkkwkkgk...|...kkkwkwwkk....|...kggkkkkggk...|..kggggkkggggk..|..kkkkkkkkkkkk..',
    hauler: '....kkkkkkkkkk..|...kyyyyyyyyyyk.|..koyywwwwyyyyok|...kGGgggggggGk.|...kGGGgggggggk.|....kGGGggggkuuk|..kkkkkgggkkuuk.|.kssssskkkuuuuk.|.kkffffkuuuuuuk.|.kfkfkfkuuuuuuk.|.kffffkuuuuuuuk.|kkkffkuuNNNuuuk.|kyykkuuuNNNuuuk.|kyykuuuuNNNuuuk.|kkkkkkggkkkggkkk|.....kkkkkkkkkk.',
    foreman: '....kkkkkk......|...kyyyyyykkkkkk|..kyyyyyyyykGGGk|..kkkkkkkkkkGGgk|...ktTcTtk.kGGgk|...ktTcTtk.kkNkk|...ktTTTtk..kNk.|..kkkkkkkkk.kNk.|.kNoooooooNkkNk.|kNkNNNNNNNkfkNk.|kNkNNnnnNNkNfNk.|kNkNNnnnNNkkfNk.|kfkNNNNNNNk.kNk.|.kkkNNkNNkk.kNk.|..kggkkggkkkkNk.|..kkkkkkkkk.kkk.',
    // Things on the map
    check: '................|....kkkkkkkk....|...kPPPPPPPPk...|..kPPPwwwwPPPk..|..kPPwwPPwwPPk..|..kPPwwPPwwPPk..|..kPPPPPPwwPPk..|..kPPPPPwwPPPk..|..kPPPPwwPPPPk..|..kPPPPwwPPPPk..|..kPPPPPPPPPPk..|..kPPPPwwPPPPk..|..kppppwwppppk..|.kkkkkkkkkkkkkk.|.kGggggggggggGk.|.kkkkkkkkkkkkkk.',
    chest: '........|........|........|..kkkkkk|.kNNNNNN|kNNNNNNN|kNNNNNNN|kyyyyyyy|kkkkkkky|kNNnNNky|kNNnNNkk|kNNnNNNk|kNNnNNNN|kyyyyyyy|kkkkkkkk|........',
    item: '........|......kk|.....kNk|.....kkk|....kbbb|...kbbbb|..kNNNNN|..kbbbbb|.kbbbbbb|.kbbbbbb|.kbbbbbb|.kbbbbbb|.kNNNNNN|..kNNNNN|...kkkkk|........',
    lamp: '......kk|.....kGk|....kkkk|...kGGGG|...kkkkk|....kstt|....kstt|....kstt|....kstt|....kstt|...kkkkk|...kGGGG|....kkkk|......kG|.....kGG|....kkkk',
    lit: '......kk|.....kyk|....kkkk|...kyyyy|...kkkkk|....koyy|....koyw|....koyw|....koyw|....koyy|...kkkkk|...kyyyy|....kkkk|......ky|.....kyy|....kkkk',
    // Tiles
    wall: 'gggggggkgggggggk|gsssssskgsssssgk|gsssssskgssssssk|kkkkkkkkkkkkkkkk|gggkgggggggkgggg|ssskgsssssskgsss|ssskgsssssskgsss|kkkkkkkkkkkkkkkk|gggggggkgggggggk|gsssssskgssssssk|gsssssskgsssssgk|kkkkkkkkkkkkkkkk|gggkgggggggkgggg|ssskgsssssskgsss|ssskgsssgsskgsss|kkkkkkkkkkkkkkkk',
    stairs: 'kkkkkkkkkkkkkkkk|kvvvvvvvvvvvvvvk|kvvvvvvvvvvvvvvk|kkkkkkkkkkkkkkkk|kkkuuuuuuuuuuuuk|kkkuuuuuuuuuuuuk|kkkkkkkkkkkkkkkk|kkkkkkttttttttkk|kkkkkkttttttttkk|kkkkkkkkkkkkkkkk|kkkkkkkkkssssskk|kkkkkkkkkssssskk|kkkkkkkkkkkkkkkk|kvvvvkkkkkkkkkkk|kkvvkkkkkkkkkkkk|kkkkkkkkkkkkkkkk',
    door: '...kkkkk|..kggggg|.kggkkkk|.kgkNNNk|kggkNNNk|kgkkkkkk|kgkNNNNk|kgkNNNNk|kgkNNNNk|kgkkkkkk|kgkNNNNk|kgkNNNNk|kgkNNNNk|kgkNNNNk|kgkkkkkk|kkkkkkkk',
  };
  // Twelve pixels wide
  const small = {
    loaf: '............|............|...kkkkkk...|..kNoooNNk..|.kNobooobNk.|kNoobooobook|kooooooooook|kNooooooooNk|.kNNNNNNNNk.|..kkkkkkkk..|............|............',
    tonic: '....kk|....kN|....kk|....ku|...kuu|..kvuu|..kvPP|..kvPP|..kPPP|..kPPP|..kkkk|......',
    linen: '......|.kkkkk|kwwwww|kwbbbb|kwwwww|kkkkkk|kwwwwR|kwwwRR|kwwwwR|kbbbbb|kkkkkk|......',
    flask: '....kk|....kN|....kk|...kyy|..kyyy|..kywy|..kyww|..kyww|..koyy|..kooo|...kkk|......',
    firejar: '.....y|....oy|....yw|..kkkk|..krrr|.krRRR|.krRoo|.krRoy|.krRoy|..krRo|...kkk|......',
    shot: '............|............|...kkkkkk...|..kGGgggsk..|.kGwGggggsk.|.kGGggggssk.|.kggggggssk.|.kgggggsssk.|..kgggsssk..|...kkkkkk...|............|............',
    sandbag: '....kkk.....|...kNbk.....|...kkkk.....|...kGGGk....|...kRRRk....|...kGGGk....|...kGGGkkk..|...kGGGGGGk.|...kGGGGGRk.|....kGGGGRk.|.....kkkkk..|............',
    crackbell: '.....k|....kN|....kk|...kyy|...kyy|..kyyk|..kyky|..kyyk|.kyyyy|.kkkkk|.....y|.....k',
    chalk: '............|........kkk.|.......kwwwk|......kwwwGk|.....kwwwGk.|....kwwwGk..|...kwwwGk...|..kwwwGk....|..kwwGk.....|..kkkk......|v.v.v.......|............',
    stub: '.....o|.....y|.....y|.....k|...kkk|...kww|...kbw|...kww|...kww|.kkkkk|.kyyyy|..kkkk',
    shawl: '......|..kkkk|.kGGkk|kGGGGk|kGgGGG|kGgGGG|kGgGGg|kGgGGg|kGgGGg|kkkkkk|k.k.k.|......',
    map: '............|kkkkkkkkkkkk|kbbbkbbbbkbk|kbRbkbbNbkbk|kbbNkNNbbkbk|kbbNkbbbbkbk|kbbbNbbbNkbk|kbbbkbbbNkbk|kbbbkbvbNkbk|kbbbkbbbbkbk|kkkkkkkkkkkk|............',
    relic: '.k........k.|..k......k..|...k....k...|....kkkk....|...kyyyyk...|..kykkkkyk..|..kykvvkyk..|..kykvwkyk..|..kykkkkyk..|...kyyyyk...|....kkkk....|............',
    strike: '..........kk|.........kwk|........kwGk|.......kwGk.|......kwGk..|.....kwGk...|.k..kwGk....|.kkkwGk.....|..kykk......|.kNkyk......|kNk.kk......|kk..........',
    guard: '.kkkkk|kGGGGG|kGuuuu|kGuuuy|kGuuuy|kGuyyy|kGuuuy|kGuuuy|.kGuuy|..kGuu|...kGG|....kk',
    hook: '......kkkk..|.....kvvvvk.|....kvvkkvvk|....kkk..kvk|.........kvk|........kvvk|.......kvvk.|......kvvk..|..kkkkvvk...|.kvvvvvk....|..kkkkkk....|............',
    flame: '.....R|.....o|....oo|....oy|...ooy|.o.oyy|.oooyy|.ooyyw|.ooyww|..oyww|...ooy|......',
    bell: '.....k|....kM|....kk|...kMM|...kMw|..kMMw|..kMMM|..kMMM|.kMMMM|.kkkkk|.....M|.....k',
    shadow: '....PPPP....|...PPP......|..PPP.......|.PPP........|.PPP....PP..|.PPP........|.PPP........|.PPPP.....P.|..PPPP...PP.|...PPPPPPP..|.....PPPP...|............',
    heart: '............|.kkk..|kRRRkk|kRwRRR|kRwRRR|kRRRRR|kRRRRR|.kRRRR|..kRRR|...kRR|....kR|.....k',
  };
  const cache = new Map(), sizes = {};
  for (const [set, wide] of [[art, 16], [small, 12]]) for (const [name, text] of Object.entries(set)) {
    const id = set === small && art[name] ? name + '-small' : name, rows = text.split('|').map(r => r.length === wide / 2 ? r + [...r].reverse().join('') : r);
    sizes[id] = wide; cache.set(id, rows);
  }
  U.artFaults = () => [...cache].filter(([id, rows]) => Array.isArray(rows) && (rows.length !== sizes[id] || rows.some(r => r.length !== sizes[id]))).map(([id, rows]) => `${id}: ${rows.length} rows, widths ${rows.map(r => r.length)}`);
  const pictures = new Map();
  /** The picture at one canvas pixel per picture pixel. */
  function picture(id) {
    if (pictures.has(id)) return pictures.get(id);
    const rows = cache.get(id); if (!rows) return null;
    const c = document.createElement('canvas'), n = sizes[id]; c.width = c.height = n;
    const g = c.getContext('2d');
    rows.forEach((r, y) => [...r].forEach((ch, x) => { if (palette[ch]) { g.fillStyle = palette[ch]; g.fillRect(x, y, 1, 1); } }));
    pictures.set(id, c); return c;
  }
  const rem = () => parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
  /** A canvas showing one picture, about `tall` rem high, at a whole number of screen pixels for each picture pixel. */
  function sprite(id, tall, label) {
    const from = picture(id) ?? picture('check'), c = document.createElement('canvas'), n = from.width, dpr = devicePixelRatio || 1;
    const k = Math.max(1, Math.round(tall * rem() * dpr / n));
    c.width = c.height = n; c.className = 'px'; c.style.width = c.style.height = `${n * k / dpr}px`;
    if (label) { c.setAttribute('role', 'img'); c.setAttribute('aria-label', label); } else c.setAttribute('aria-hidden', 'true');
    c.getContext('2d').drawImage(from, 0, 0); return c;
  }
  /** Floor stones, a little different from tile to tile but always the same for the same tile. */
  function stones(g, x, y) {
    g.fillStyle = '#73664f'; g.fillRect(x, y, 16, 16);
    g.fillStyle = '#5f5443'; g.fillRect(x, y + 15, 16, 1); g.fillRect(x + 15, y, 1, 16); g.fillRect(x, y + 7, 16, 1); g.fillRect(x + ((x + y) / 16 % 2 ? 5 : 9), y, 1, 7); g.fillRect(x + ((x + y) / 16 % 2 ? 11 : 4), y + 8, 1, 7);
    g.fillStyle = '#857659'; const s = (x * 7 + y * 13) / 16; g.fillRect(x + 2 + s % 5, y + 2 + s % 3, 2, 1); g.fillRect(x + 7 + s % 6, y + 10 + s % 4, 1, 1);
  }
  function fog(g, x, y) {
    g.fillStyle = '#0a0d13'; g.fillRect(x, y, 16, 16); g.fillStyle = '#141a24';
    for (let i = 0; i < 6; i++) { const s = (x * 3 + y * 5) / 16 + i * 7; g.fillRect(x + s * 5 % 15, y + s * 11 % 15, 2, 1); }
  }
  U.Art = { picture, sprite, stones, fog, palette, rem };
})(globalThis.Undercroft);
