// Build the minimap texture from the approved master. No conversion at runtime.
const {execFileSync} = require('child_process');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const source = path.join(root, 'artwork/launcher/MinimapButton.png');
const dest = path.join(root, 'PahnsCodex/Media/MinimapButton.blp');
const size = 128, samples = 1024;
const square = n => n + 'x' + n;
const clamp = n => Math.max(0, Math.min(1, n));
function ramp(low, high, x) {
    const t = clamp((x - low) / (high - low));
    return t * t * (3 - 2 * t);
}
function magick(args, input) {
    return execFileSync('magick', ['-limit', 'thread', '2', '-seed', '42', ...args],
        {input, maxBuffer: 8 * 1024 * 1024});
}
function index(u, v, n = samples) {
    const pos = x => Math.min(n - 1, Math.floor(clamp(x + .5) * n));
    return 4 * (pos(v) * n + pos(u));
}
const master = magick([source, '-resize', square(samples), '-depth', '8', 'rgba:-']);
const pixels = Buffer.alloc(master.length);
// Fade the black disc under the native ring. Omit the ring from the source.
const radius = .425, inside = .393, crop = 17 / 24;

// Preserve the letter outline and black counter while reducing the contrast
// of the tiny ivy shadows. Keep both flames blue and clear of the ring.
function emblem(u, v, distance) {
    const i = index(u / 1.035, v / 1.035);
    const r = master[i], g = master[i+1], b = master[i+2];
    const gold = ramp(15, 85, r) * ramp(-20, 25, r - b);
    const shade = clamp((r * .65 + g * .35) / 240);
    const flame = ramp(4, 58, b - r) * (1 - ramp(.355, inside, distance));
    const fade = 1 - ramp(.365, inside, distance);
    return [
        (r + gold * (232 + 28 * shade - r)) * fade,
        (g + gold * (170 + 71 * shade - g) + 32 * flame) * fade,
        (b + gold * (65 + 84 * shade - b) + 42 * flame) * fade
    ];
}

for (let y = 0; y < samples; y++) {
    for (let x = 0; x < samples; x++) {
        const u = ((x + .5) / samples - .5) * crop, v = ((y + .5) / samples - .5) * crop;
        const r = Math.hypot(u, v);
        const i = (y * samples + x) * 4;
        if (r >= radius) continue;
        const rgb = emblem(u, v, r);
        for (let k = 0; k < 3; k++) pixels[i+k] = Math.min(255, Math.round(rgb[k]));
        pixels[i+3] = 255;
    }
}

// Bake in edge smoothing for the final 17-UI-unit size. A single level
// avoids blending blue and gold into the same 4x4 DXT block at small scales.
const raw = magick([
    '-size', square(samples), '-depth', '8', 'rgba:-',
    '-gamma', '0.8', '-filter', 'Lanczos2', '-resize', square(size),
    '-channel', 'RGBA', '-blur', '0x2.75', '+channel',
    '-gamma', '1.25', '-depth', '8', 'rgba:-'
], pixels);
const dds = magick([
    '-size', square(size), '-depth', '8', 'rgba:-', '-alpha', 'on', '-strip',
    '-define', 'dds:mipmaps=0', '-define', 'dds:compression=dxt5',
    '-define', 'dds:cluster-fit=true', 'dds:-'
], raw);
if (dds.toString('ascii', 0, 4) !== 'DDS ' || dds.toString('ascii', 84, 88) !== 'DXT5'
    || dds.readUInt32LE(12) !== size || dds.readUInt32LE(16) !== size
    || dds.length !== 128 + size * size) throw Error('Invalid DXT5 texture');

const header = Buffer.alloc(148 + 1024);
header.write('BLP2');
header.writeUInt32LE(1, 4);
header.set([2, 8, 7, 0], 8);
header.writeUInt32LE(size, 12);
header.writeUInt32LE(size, 16);
header.writeUInt32LE(header.length, 20);
header.writeUInt32LE(size * size, 84);
fs.writeFileSync(dest, Buffer.concat([header, dds.subarray(128)]));
