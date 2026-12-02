import { importer } from './vendor/alphatab-1.9.0.core.min.mjs';

export function readGuitarPro(bytes) {
  const magic = new TextDecoder().decode(bytes.subarray(0, 40));
  const zip = bytes[0] === 80 && bytes[1] === 75 && bytes[2] === 3 && bytes[3] === 4;
  if (!zip && !magic.startsWith('BCFS') && !magic.startsWith('BCFZ') &&
      !magic.slice(1).startsWith('FICHIER GUITAR PRO')) {
    throw new Error('Unrecognized Guitar Pro file.');
  }
  if (zip) {
    const name = new TextEncoder().encode('Content/score.gpif');
    let found = false;
    for (let i = 0; i + name.length <= bytes.length; i++) {
      if (bytes[i] === name[0] && name.every((b, j) => bytes[i+j] === b)) {
        found = true; break;
      }
    }
    if (!found) throw new Error('The archive does not contain a Guitar Pro score.');
  }
  const score = importer.ScoreLoader.loadScoreFromBytes(bytes);
  if (score.masterBars.length > 2000) throw new Error('Guitar Pro score has too many measures.');
  const tracks = [];
  let beatCount = 0, noteCount = 0;
  for (const track of score.tracks) {
    for (const staff of track.staves) {
      if (!staff.isPercussion) continue;
      if (tracks.length >= 32) throw new Error('Too many percussion tracks.');
      tracks.push({
        name: track.name,
        bars: score.masterBars.map((master, index) => {
          const bar = staff.bars[index];
          return {
            top: master.timeSignatureNumerator, bottom: master.timeSignatureDenominator,
            tempo: master.tempoAutomations.map(a => [a.ratioPosition, a.value, a.isLinear]),
            feel: master.tripletFeel,
            section: master.section?.text?.trim() || master.section?.marker?.trim() || null,
            pickup: master.isAnacrusis,
            repeat: Boolean(master.isRepeatStart || master.repeatCount > 0 || master.alternateEndings),
            voices: (bar?.voices ?? []).map(v =>
              v.beats.filter(b => !b.isEmpty).map(b => {
                if (++beatCount > 200000) throw new Error('Guitar Pro score has too many beats.');
                return {
                  value: b.duration, dots: b.dots, actual: b.tupletNumerator,
                  normal: b.tupletDenominator, grace: b.graceType, beam: b.beamingMode,
                  stem: b.preferredBeamDirection, tremolo: b.tremoloSpeed,
                  displayStart: b.displayStart, playbackStart: b.playbackStart,
                  text: b.text,
                  rest: b.isRest,
                  hits: b.notes.map(n => {
                    if (++noteCount > 300000) throw new Error('Guitar Pro score has too many notes.');
                    const a = track.percussionArticulations[n.percussionArticulation];
                    return {
                      code: n.percussionArticulation, midi: a?.outputMidiNumber ?? null,
                      element: a?.elementType ?? null, line: a?.staffLine ?? null,
                      ghost: n.isGhost, accent: n.accentuated, dynamic: n.dynamics,
                      continuation: n.isTieDestination, tie: n.isTieOrigin,
                    };
                  }),
                };
              })),
          };
        }),
      });
    }
  }
  return {title: score.title, tempo: score.tempo, tracks};
}

if (typeof WorkerGlobalScope !== 'undefined' && self instanceof WorkerGlobalScope) {
  self.onmessage = ({data}) => {
    try { self.postMessage({score: JSON.stringify(readGuitarPro(new Uint8Array(data)))}); }
    catch (error) { self.postMessage({error: String(error.message || error)}); }
  };
}
