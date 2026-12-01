/* Deterministic local WebCodecs export: one complete canvas per timestamp. */
(() => {
  'use strict';
  const FPS = 60;
  const resolutions = [[1280,720], [1920,1080], [2560,1440], [3840,2160]];
  function frameTime(index) { return index / FPS; }
  function frameCount(samples, sampleRate) { return Math.ceil(samples * FPS / sampleRate); }
  function validateSize(width, height) {
    if (!resolutions.some(r => r[0] === width && r[1] === height)) throw new Error('Unsupported video resolution.');
  }
  function pcmInfo(wav) {
    const data = new DataView(wav.buffer, wav.byteOffset, wav.byteLength);
    if (wav.length < 44 || data.getUint32(0) !== 0x52494646 || data.getUint32(8) !== 0x57415645 ||
        data.getUint16(20,true) !== 1 || data.getUint16(22,true) !== 1 ||
        data.getUint16(34,true) !== 16 || data.getUint32(24,true) !== 48000 ||
        data.getUint32(40,true) !== wav.length - 44 || (wav.length - 44) % 2) {
      throw new Error('Expected the studio mono PCM16/48 kHz audio buffer.');
    }
    return {sampleRate:48000, samples:(wav.length - 44) / 2};
  }
  if (typeof module !== 'undefined') module.exports = {FPS, resolutions, frameTime, frameCount, validateSize, pcmInfo};
  if (typeof window === 'undefined') return;

  let generation = 0, prepared = null, active = null, library;
  const load = () => library ??= import('./vendor/mediabunny-1.66.5.min.js');
  function supported() {
    return !!(window.isSecureContext && window.VideoEncoder && window.VideoFrame && window.AudioEncoder && window.AudioData);
  }
  function check(token) { if (token !== generation) throw new Error('Export cancelled.'); }
  async function activate(width, height) {
    if (active) throw new Error('A video export is already running.');
    validateSize(width, height);
    if (!supported()) throw new Error('Exact 60 fps export needs WebCodecs video and audio encoders. This browser does not provide them. Try a current Chrome or Edge browser.');
    const token = ++generation;
    prepared = null;
    const m = await load(); check(token);
    const quality = new m.Quality({bitrate:Math.round(8000000 * (width / 1280) ** 2)});
    let codec;
    for (const candidate of ['vp9', 'vp8']) {
      if (await m.canEncodeVideo(candidate, {width, height, frameRate:FPS, quality, latencyMode:'quality', alpha:'discard'})) {
        codec = candidate; break;
      }
      check(token);
    }
    if (!codec) throw new Error(`This browser cannot encode ${width}×${height} at 60 fps. Choose a lower resolution or another browser.`);
    if (!await m.canEncodeAudio('opus', {sampleRate:48000, numberOfChannels:1})) throw new Error('This browser cannot encode the Opus audio track required for video export.');
    check(token); prepared = {token, width, height, codec, quality};
  }
  function cancel() {
    generation++; prepared = null;
    active?.cancel().catch(() => {});
  }
  async function record(json, wav, pages, progress) {
    const cfg = JSON.parse(json), job = prepared;
    if (!job) throw new Error('Video encoder has not been prepared.');
    const {token, width, height, codec, quality} = job;
    check(token); validateSize(cfg.width, cfg.height);
    if (width !== cfg.width || height !== cfg.height || cfg.fps !== FPS) throw new Error('Video settings changed after encoder preparation.');
    const pcm = pcmInfo(wav), count = frameCount(pcm.samples, pcm.sampleRate);
    if (!count || cfg.frames.length !== count) throw new Error('The score timeline does not match the audio duration.');
    const m = await load(); check(token);
    const canvas = new OffscreenCanvas(width, height);
    const ctx = canvas.getContext('2d', {alpha:false});
    const bitmaps = new Map();
    const target = new m.BufferTarget();
    target.on('write', ({end}) => { if (end > 512 * 1024 * 1024) throw new Error('Video exceeded 512 MB. Export a shorter range.'); });
    const output = new m.Output({format:new m.WebMOutputFormat(), target});
    let encodedFrames = 0, finalized = false;
    const video = new m.CanvasSource(canvas, {codec, quality, alpha:'discard', latencyMode:'quality',
      keyFrameInterval:1, onEncodedPacket:() => { encodedFrames++; }});
    const audio = new m.AudioSampleSource({codec:'opus', quality:new m.Quality({bitrate:192000})});
    output.addVideoTrack(video, {frameRate:FPS}); output.addAudioTrack(audio);
    active = output;
    async function bitmap(page) {
      if (!Number.isInteger(page) || !pages[page]) throw new Error('Invalid score page.');
      if (!bitmaps.has(page)) {
        const image = await createImageBitmap(new Blob([pages[page]], {type:'image/png'}));
        if (token !== generation) { image.close(); check(token); }
        if (bitmaps.size >= 2) {
          const oldest = bitmaps.keys().next().value;
          bitmaps.get(oldest).close(); bitmaps.delete(oldest);
        }
        bitmaps.set(page, image);
      }
      return bitmaps.get(page);
    }
    let audioAt = 0;
    async function addAudioUntil(end) {
      while (audioAt < end) {
        check(token);
        const next = Math.min(end, audioAt + 960);
        const sample = new m.AudioSample({data:wav.subarray(44 + audioAt * 2, 44 + next * 2),
          format:'s16', numberOfChannels:1, sampleRate:pcm.sampleRate, timestamp:audioAt / pcm.sampleRate});
        try { await audio.add(sample); } finally { sample.close(); }
        audioAt = next;
      }
    }
    try {
      await output.start();
      for (let i = 0; i < count; i++) {
        check(token);
        const cursor = cfg.frames[i], image = await bitmap(cursor[0]);
        ctx.drawImage(image, 0, 0);
        ctx.strokeStyle = cfg.ink; ctx.globalAlpha = .72;
        ctx.lineWidth = Math.max(2, width / 640);
        ctx.beginPath(); ctx.moveTo(cursor[1], cfg.cursorTop); ctx.lineTo(cursor[1], cfg.cursorBottom); ctx.stroke(); ctx.globalAlpha = 1;
        // add() snapshots the entire frame and propagates encoder backpressure.
        // A slow machine takes longer; it never skips timestamp slots.
        await video.add(frameTime(i), 1 / FPS);
        await addAudioUntil(Math.min(pcm.samples, Math.round((i + 1) * pcm.sampleRate / FPS)));
        if (i % 4 === 0 || i === count - 1) {
          progress((i + 1) / count * .98);
          await new Promise(resolve => setTimeout(resolve, 0));
        }
      }
      video.close(); audio.close();
      await output.finalize(); check(token);
      finalized = true;
      if (encodedFrames !== count) throw new Error(`The encoder returned ${encodedFrames} of ${count} frames. No partial video was saved.`);
      if (!target.buffer?.byteLength) throw new Error('The encoder produced an empty video.');
      progress(1);
      return {bytes:new Uint8Array(target.buffer), mime:'video/webm', extension:'webm'};
    } finally {
      if (!finalized) await output.cancel().catch(() => {});
      bitmaps.forEach(image => image.close());
      canvas.width = canvas.height = 1;
      if (active === output) active = null;
      if (prepared === job) prepared = null;
    }
  }
  window.OstinatoVideoExport = {supported, activate, cancel, record};
})();
