const {test} = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const {FPS, resolutions, frameTime, frameCount, validateSize, pcmInfo} = require('../web/notation_video.js');
test('all four 16:9 sizes include native UHD', () => {
  assert.equal(FPS, 60);
  assert.deepEqual(resolutions.at(-1), [3840,2160]);
  for (const [w,h] of resolutions) assert.doesNotThrow(() => validateSize(w,h));
  assert.throws(() => validateSize(3840,1080));
});
test('60 fps timeline has no dropped slots or cumulative timestamp drift', () => {
  const count = frameCount(48000 * 600, 48000);
  assert.equal(count, 36000);
  for (let i=1;i<count;i++) {
    assert.ok(Math.abs((frameTime(i)-frameTime(i-1))-1/60)<1e-12);
  }
  assert.equal(frameTime(60), 1);
  assert.equal(frameCount(48001,48000),61);
});
test('only the final partial video frame may extend beyond audio', () => {
  for (const samples of [1,800,801,64000,128000,128001]) {
    const count=frameCount(samples,48000);
    assert.ok(frameTime(count)>=samples/48000);
    assert.ok(frameTime(count)-samples/48000<1/60+1e-12);
  }
});
test('PCM input keeps its original sample clock', () => {
  const wav=new Uint8Array(44+1600), v=new DataView(wav.buffer);
  v.setUint32(0,0x52494646); v.setUint32(8,0x57415645);
  v.setUint16(20,1,true); v.setUint16(22,1,true); v.setUint16(34,16,true);
  v.setUint32(24,48000,true); v.setUint32(40,1600,true);
  assert.deepEqual(pcmInfo(wav), {sampleRate:48000,samples:800});
  v.setUint32(24,44100,true); assert.throws(()=>pcmInfo(wav));
});
test('unsupported browsers are rejected explicitly with no recorder fallback', async () => {
  const sandbox = {window:{isSecureContext:true}};
  vm.runInNewContext(fs.readFileSync(require.resolve('../web/notation_video.js'),'utf8'), sandbox);
  assert.equal(sandbox.window.OstinatoVideoExport.supported(), false);
  await assert.rejects(sandbox.window.OstinatoVideoExport.activate(3840,2160), /WebCodecs/);
});
