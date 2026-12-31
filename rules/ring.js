// Port of Ring.swift.
(function (U) {
  'use strict';
  const { Run, Fight, Foe, Tempo } = U;
  /** The closing ring that times a hit or a block. */
  class Ring {
    constructor(seconds, width) { this.seconds = seconds; this.good = Math.min(0.17 * width, seconds * 0.6); this.perfect = 0.065 * width; }
    judge(elapsed) { const off = Math.abs(elapsed - this.seconds); return off <= this.perfect ? 'perfect' : off <= this.good ? 'good' : 'miss'; }
    /** Past this the moment is gone, tap or no tap. */
    get end() { return this.seconds + this.good; }
  }
  /** The ring for the hit or the blow that is waiting, or null if a tap cannot change it. */
  Run.prototype.ring = function (slow) {
    const ease = slow ? 1.5 : 1, { swing, blow } = this.fight;
    let tempo;
    if (swing) tempo = swing.left === swing.of ? 0.95 : 0.65; // The first hit of a flurry gives time to find the beat.
    else if (blow && !Foe.next(Fight.foe(this.fight, blow.foe)).heavy) {
      const s = Tempo[Foe.next(Fight.foe(this.fight, blow.foe)).tempo];
      tempo = blow.left === blow.of ? s : Math.max(0.6, s * 0.75);
    } else return null;
    return new Ring(tempo * this.ringPace * ease, this.ringWidth * ease);
  };
  U.Ring = Ring;
})(globalThis.Undercroft ??= {});
