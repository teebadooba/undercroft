// Sound effects, made by the page itself. Nothing is created until the player turns sound on.
(function (U) {
  'use strict';
  let ac = null, out = null, noise = null, on = false, volume = 0.5;
  function wake() {
    if (!ac) {
      const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return false;
      ac = new AC(); out = ac.createGain(); const limit = ac.createDynamicsCompressor(); out.connect(limit); limit.connect(ac.destination);
      noise = ac.createBuffer(1, ac.sampleRate / 2, ac.sampleRate); const d = noise.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    }
    out.gain.value = volume * 0.6; if (ac.state === 'suspended') ac.resume(); return true;
  }
  function shape(at, length, loud) { const g = ac.createGain(); g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(loud, at + 0.006); g.gain.exponentialRampToValueAtTime(0.0001, at + length); g.connect(out); return g; }
  function tone(from, to, start, length, loud, type = 'square') { const at = ac.currentTime + start, o = ac.createOscillator(); o.type = type; o.frequency.setValueAtTime(from, at); o.frequency.exponentialRampToValueAtTime(to, at + length); o.connect(shape(at, length, loud)); o.start(at); o.stop(at + length + 0.02); }
  function hiss(freq, start, length, loud, type = 'lowpass') { const at = ac.currentTime + start, s = ac.createBufferSource(), f = ac.createBiquadFilter(); s.buffer = noise; s.loop = true; f.type = type; f.frequency.value = freq; s.connect(f); f.connect(shape(at, length, loud)); s.start(at); s.stop(at + length + 0.02); }
  const sounds = {
    step: () => hiss(420 + Math.random() * 160, 0, 0.06, 0.35),
    door: () => { hiss(300, 0, 0.3, 0.5); tone(92, 58, 0, 0.32, 0.35, 'triangle'); hiss(1200, 0.26, 0.06, 0.25); },
    hit: () => { hiss(1500, 0, 0.09, 0.5); tone(210, 85, 0, 0.12, 0.3); },
    perfect: () => { hiss(2400, 0, 0.08, 0.4); tone(587, 590, 0, 0.09, 0.22); tone(880, 884, 0.07, 0.22, 0.22, 'triangle'); },
    block: () => { tone(340, 300, 0, 0.13, 0.25, 'triangle'); hiss(3200, 0, 0.05, 0.3, 'highpass'); },
    miss: () => tone(190, 120, 0, 0.16, 0.18, 'sawtooth'),
    hurt: () => { tone(150, 48, 0, 0.24, 0.4, 'sawtooth'); hiss(700, 0, 0.14, 0.45); },
    down: () => { tone(260, 50, 0, 0.38, 0.28); hiss(500, 0.1, 0.25, 0.3); },
    break: () => { hiss(2600, 0, 0.22, 0.45, 'bandpass'); tone(130, 60, 0.03, 0.25, 0.35); },
    burn: () => hiss(1900, 0, 0.26, 0.3, 'bandpass'),
    ward: () => tone(262, 392, 0, 0.18, 0.2, 'triangle'),
    heal: () => { tone(392, 396, 0, 0.12, 0.2, 'triangle'); tone(494, 498, 0.1, 0.2, 0.2, 'triangle'); },
    coin: () => { tone(740, 744, 0, 0.06, 0.16); tone(622, 626, 0.06, 0.07, 0.16); tone(932, 936, 0.13, 0.16, 0.16); },
    descend: () => [330, 294, 247, 196].forEach((f, i) => { tone(f, f * 0.98, i * 0.13, 0.14, 0.22, 'triangle'); hiss(380, i * 0.13, 0.06, 0.3); }),
    dice: () => [0, 0.09, 0.2, 0.34].forEach(t => hiss(1800, t, 0.03, 0.4, 'bandpass')),
    menu: () => tone(480, 520, 0, 0.05, 0.12, 'triangle'),
    death: () => [294, 277, 220, 147].forEach((f, i) => tone(f, f * 0.96, i * 0.26, 0.34, 0.28, 'triangle')),
    victory: () => [[294, 0], [370, 0.14], [440, 0.28], [370, 0.42], [494, 0.56], [587, 0.76]].forEach(([f, t], i) => { tone(f, f * 1.002, t, i === 5 ? 0.7 : 0.18, 0.2); tone(f / 2, f / 2, t, i === 5 ? 0.7 : 0.18, 0.2, 'triangle'); }),
  };
  U.Sfx = {
    names: Object.keys(sounds), played: 0,
    set(isOn, loud = volume) { on = isOn; volume = loud; if (ac) out.gain.value = volume * 0.6; },
    get on() { return on; },
    get awake() { return !!ac; },
    play(name) { if (!on || !sounds[name]) return false; try { if (!wake()) return false; sounds[name](); this.played += 1; return true; } catch { return false; } },
  };
})(globalThis.Undercroft);
