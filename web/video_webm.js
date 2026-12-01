/* Finalise MediaRecorder's finite WebM duration without re-encoding media.
   EBML IDs/layout: RFC 8794 and the Matroska Segment Info specification. */
(() => {
  'use strict';
  function element(data, at) {
    function width(first, max) {
      for (let n = 1; n <= max; n++) if (first & (1 << (8 - n))) return n;
      throw new Error('Invalid EBML element.');
    }
    const idWidth = width(data[at], 4);
    let id = 0;
    for (let i = 0; i < idWidth; i++) id = id * 256 + data[at + i];
    const sizeAt = at + idWidth, sizeWidth = width(data[sizeAt], 8);
    let size = data[sizeAt] & ((1 << (8 - sizeWidth)) - 1);
    let unknown = size === ((1 << (8 - sizeWidth)) - 1);
    for (let i = 1; i < sizeWidth; i++) {
      size = size * 256 + data[sizeAt + i]; unknown = unknown && data[sizeAt + i] === 255;
    }
    const start = sizeAt + sizeWidth;
    return {id, at, sizeAt, sizeWidth, start, size, unknown, end: unknown ? data.length : start + size};
  }
  function children(data, start, end) {
    const result = [];
    for (let at = start; at < end;) {
      const e = element(data, at);
      if (e.end > end || e.end <= at) throw new Error('Invalid WebM element extent.');
      result.push(e); at = e.end;
    }
    return result;
  }
  function sizeBytes(value, width) {
    if (value >= 2 ** (7 * width) - 1) throw new Error('WebM header size overflow.');
    const out = new Uint8Array(width);
    for (let i = width - 1; i >= 0; i--) { out[i] = value % 256; value = Math.floor(value / 256); }
    out[0] |= 1 << (8 - width); return out;
  }
  function finish(data, seconds) {
    const segment = children(data, 0, data.length).find(e => e.id === 0x18538067);
    if (!segment) throw new Error('Missing WebM segment.');
    const top = children(data, segment.start, segment.end);
    const info = top.find(e => e.id === 0x1549a966);
    if (!info) throw new Error('Missing WebM information.');
    const fields = children(data, info.start, info.end);
    const scale = fields.find(e => e.id === 0x2ad7b1);
    let units = 1000000;
    if (scale) { units = 0; for (let i = scale.start; i < scale.end; i++) units = units * 256 + data[i]; }
    const duration = fields.find(e => e.id === 0x4489);
    if (duration) {
      const out = data.slice(), view = new DataView(out.buffer);
      if (duration.size === 8) view.setFloat64(duration.start, seconds * 1e9 / units);
      else if (duration.size === 4) view.setFloat32(duration.start, seconds * 1e9 / units);
      else throw new Error('Invalid WebM duration field.');
      return out;
    }
    const extra = new Uint8Array(11);
    extra.set([0x44, 0x89, 0x88]); new DataView(extra.buffer).setFloat64(3, seconds * 1e9 / units);
    const patched = data.slice();
    // Keep existing seek/cue offsets correct if the browser supplied an index.
    function shiftPosition(e) {
      let n = 0;
      for (let i = e.start; i < e.end; i++) n = n * 256 + patched[i];
      if (n < info.end - segment.start) return;
      n += extra.length;
      if (n >= 2 ** (8 * e.size)) throw new Error('WebM seek index overflow.');
      for (let i = e.end - 1; i >= e.start; i--) { patched[i] = n % 256; n = Math.floor(n / 256); }
    }
    const containers = new Set([0x114d9b74, 0x4dbb, 0x1c53bb6b, 0xbb, 0xb7]);
    function walk(items) {
      for (const e of items) {
        if (e.id === 0x53ac || e.id === 0xf1) shiftPosition(e);
        else if (containers.has(e.id)) walk(children(patched, e.start, e.end));
      }
    }
    walk(top);
    patched.set(sizeBytes(info.size + extra.length, info.sizeWidth), info.sizeAt);
    if (!segment.unknown) patched.set(sizeBytes(segment.size + extra.length, segment.sizeWidth), segment.sizeAt);
    const out = new Uint8Array(data.length + extra.length);
    out.set(patched.subarray(0, info.end)); out.set(extra, info.end);
    out.set(patched.subarray(info.end), info.end + extra.length);
    return out;
  }
  if (typeof module !== 'undefined') module.exports = {finish};
  else window.OstinatoWebm = {finish};
})();
