import { TextDecoder, TextEncoder } from 'text-encoding';
import { readGuitarPro } from '../../web/guitar_pro_worker.mjs';

globalThis.TextDecoder ??= TextDecoder;
globalThis.TextEncoder ??= TextEncoder;

const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
const digits = new Uint8Array(128);
for (let i = 0; i < alphabet.length; i++) {
  digits[alphabet.charCodeAt(i)] = i;
}

globalThis.readOstinatoGuitarPro = (encoded) => {
  const padding = encoded.endsWith('==') ? 2 : encoded.endsWith('=') ? 1 : 0;
  const bytes = new Uint8Array(encoded.length / 4 * 3 - padding);
  for (let source = 0, target = 0; source < encoded.length; source += 4) {
    const word = digits[encoded.charCodeAt(source)] << 18 |
      digits[encoded.charCodeAt(source + 1)] << 12 |
      digits[encoded.charCodeAt(source + 2)] << 6 |
      digits[encoded.charCodeAt(source + 3)];
    bytes[target++] = word >> 16;
    if (target < bytes.length) bytes[target++] = word >> 8;
    if (target < bytes.length) bytes[target++] = word;
  }
  return JSON.stringify(readGuitarPro(bytes));
};
