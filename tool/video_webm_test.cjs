const {test} = require('node:test');
const assert = require('node:assert/strict');
const {finish} = require('../web/video_webm.js');
const info = [0x15,0x49,0xa9,0x66,0x87,0x2a,0xd7,0xb1,0x83,0x0f,0x42,0x40];
function duration(data) {
  const at = data.findIndex((v,i) => v === 0x44 && data[i+1] === 0x89);
  assert.ok(at >= 0);
  return new DataView(data.buffer).getFloat64(at + 3);
}
test('unknown-length MediaRecorder segment receives finite millisecond duration', () => {
  const source = new Uint8Array([0x18,0x53,0x80,0x67,0x01,255,255,255,255,255,255,255,...info]);
  const output = finish(source, 2.75);
  assert.equal(output.length, source.length + 11);
  assert.equal(duration(output), 2750);
  assert.deepEqual([...source.slice(4,12)], [...output.slice(4,12)]);
  assert.equal(duration(finish(output, 5)), 5000);
  assert.equal(finish(output, 5).length, output.length);
});
test('finite Segment and Info sizes are rewritten', () => {
  const source = new Uint8Array([0x18,0x53,0x80,0x67,0x80+info.length,...info]);
  const output = finish(source, 1);
  assert.equal(output[4], source[4] + 11);
  assert.equal(output[9], 0x87 + 11);
  assert.equal(duration(output), 1000);
});
test('invalid data is rejected instead of delivering a corrupt file', () => {
  assert.throws(() => finish(new Uint8Array([0]), 1));
});
