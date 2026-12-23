// Run with Node.js and sharp; EROMI_SHARP_MODULE can point to an installed sharp module.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const sharp = require(process.env.EROMI_SHARP_MODULE || 'sharp');
const root = path.resolve(__dirname, '..');
const out = path.join(root, 'platforms');
const plum = '#38243F', blush = '#FCEAF0';
const sha = b => crypto.createHash('sha256').update(b).digest('hex');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const sourceChecks = JSON.parse(read('validation.json'));
for (const [file, hash] of Object.entries(sourceChecks.sha256)) {
  assert.equal(sha(fs.readFileSync(path.join(root, file))), hash, `Source changed: ${file}`);
}
const files = [];
function write(file, data) {
  const target = path.join(out, file);
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.writeFileSync(target, data);
  files.push(file);
}
function json(file, value) { write(file, JSON.stringify(value, null, 2) + '\n'); }
const svg = body => `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">${body}</svg>\n`;
const kanaPaths = [...read('layers/03-kana.svg').matchAll(/<path\b[^>]*\/>/g)].map(m => m[0].replace(/ id="[^"]*"/g, ''));
assert.equal(kanaPaths.length, 2);
const circle = `<circle cx="512" cy="512" r="388" fill="${blush}"/>`;
const foreground = circle + kanaPaths.join('');
const square = svg(`<rect width="1024" height="1024" fill="${plum}"/>${foreground}`);
const monoPath = read('eromi-monochrome.svg').match(/<path\b[^>]*\/>/)[0];
const plate = svg(`<defs><clipPath id="plate"><rect width="1024" height="1024" rx="210"/></clipPath></defs><g clip-path="url(#plate)"><rect width="1024" height="1024" fill="${plum}"/>${foreground}</g>`);
const round = svg(`<defs><clipPath id="round"><circle cx="512" cy="512" r="512"/></clipPath></defs><g clip-path="url(#round)"><rect width="1024" height="1024" fill="${plum}"/>${foreground}</g>`);
async function png(file, artwork, size, opaque = false) {
  let image = sharp(Buffer.from(artwork)).resize(size, size).toColourspace('srgb');
  image = opaque ? image.flatten({ background: plum }).removeAlpha() : image.ensureAlpha();
  const buffer = await image.png({ compressionLevel: 9 }).toBuffer();
  write(file, buffer);
  const meta = await sharp(buffer).metadata();
  assert.equal(meta.width, size, file);
  assert.equal(meta.height, size, file);
  assert.equal(meta.space, 'srgb', file);
  if (opaque) assert.equal(meta.hasAlpha, false, file);
  return buffer;
}
// A 72dp viewport inside the 108dp adaptive canvas preserves the approved visible proportions.
const adaptiveScale = 72 / 1024, adaptiveTranslate = 18;
const adaptiveSvg = (mark, background = '') => `<svg xmlns="http://www.w3.org/2000/svg" width="108" height="108" viewBox="0 0 108 108">${background}<g transform="translate(18 18) scale(${adaptiveScale})">${mark}</g></svg>`;
const adaptiveColor = adaptiveSvg(foreground, `<rect width="108" height="108" fill="${plum}"/>`);
const discPath = 'M124,512 A388,388 0,1 0,900,512 A388,388 0,1 0,124,512 Z';
const vectorPath = (d, fill, fillType = 'nonZero') => `<path android:fillColor="${fill}" android:fillType="${fillType}" android:pathData="${d}"/>`;
const pathData = p => p.match(/\bd="([^"]+)"/)[1];
const vector = contents => `<?xml version="1.0" encoding="utf-8"?>\n<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108"><group android:scaleX="${adaptiveScale}" android:scaleY="${adaptiveScale}" android:translateX="18" android:translateY="18">${contents}</group></vector>\n`;
function icoDib(raw, size) {
  const andStride = Math.ceil(size / 32) * 4;
  const dib = Buffer.alloc(40 + size * size * 4 + andStride * size);
  dib.writeUInt32LE(40, 0); dib.writeInt32LE(size, 4); dib.writeInt32LE(size * 2, 8);
  dib.writeUInt16LE(1, 12); dib.writeUInt16LE(32, 14); dib.writeUInt32LE(size * size * 4, 20);
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const src = (y * size + x) * 4, dstY = size - 1 - y, dst = 40 + (dstY * size + x) * 4;
    dib[dst] = raw[src + 2]; dib[dst + 1] = raw[src + 1]; dib[dst + 2] = raw[src]; dib[dst + 3] = raw[src + 3];
    if (raw[src + 3] === 0) dib[40 + size * size * 4 + dstY * andStride + (x >> 3)] |= 0x80 >> (x & 7);
  }
  return dib;
}
function packIco(frames) {
  const header = Buffer.alloc(6 + frames.length * 16);
  header.writeUInt16LE(1, 2); header.writeUInt16LE(frames.length, 4);
  let offset = header.length;
  frames.forEach((f, i) => {
    const p = 6 + i * 16;
    header[p] = header[p + 1] = f.size === 256 ? 0 : f.size;
    header.writeUInt16LE(1, p + 4); header.writeUInt16LE(32, p + 6);
    header.writeUInt32LE(f.data.length, p + 8); header.writeUInt32LE(offset, p + 12);
    offset += f.data.length;
  });
  return Buffer.concat([header, ...frames.map(f => f.data)]);
}
function packIcns(frames) {
  const chunks = frames.map(({ type, data }) => {
    const h = Buffer.alloc(8); h.write(type, 0, 'ascii'); h.writeUInt32BE(data.length + 8, 4);
    return Buffer.concat([h, data]);
  });
  const h = Buffer.alloc(8); h.write('icns', 0, 'ascii'); h.writeUInt32BE(8 + chunks.reduce((n, c) => n + c.length, 0), 4);
  return Buffer.concat([h, ...chunks]);
}
async function main() {
  const density = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 };
  for (const [name, size] of Object.entries(density)) {
    await png(`android/res/mipmap-${name}/ic_launcher.png`, plate, size);
    await png(`android/res/mipmap-${name}/ic_launcher_round.png`, round, size);
  }
  write('android/res/values/eromi_icon_colors.xml', `<?xml version="1.0" encoding="utf-8"?>\n<resources><color name="eromi_launcher_background">${plum}</color></resources>\n`);
  write('android/res/drawable/eromi_launcher_foreground.xml', vector(vectorPath(discPath, blush) + kanaPaths.map(p => vectorPath(pathData(p), plum)).join('')));
  write('android/res/drawable/eromi_launcher_monochrome.xml', vector(vectorPath(pathData(monoPath), '#000000', /fill-rule="evenodd"/.test(monoPath) ? 'evenOdd' : 'nonZero')));
  for (const api of [26, 33]) {
    const adaptive = `<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/eromi_launcher_background"/><foreground android:drawable="@drawable/eromi_launcher_foreground"/>${api === 33 ? '<monochrome android:drawable="@drawable/eromi_launcher_monochrome"/>' : ''}</adaptive-icon>\n`;
    for (const name of ['ic_launcher', 'ic_launcher_round']) write(`android/res/mipmap-anydpi-v${api}/${name}.xml`, adaptive);
  }
  await png('android/play-store-icon-512.png', square, 512);
  write('android/foreground-108.svg', adaptiveSvg(foreground));
  write('android/monochrome-108.svg', adaptiveSvg(monoPath));

  const iosImages = [];
  const iosSlots = { iphone: [[20, [2, 3]], [29, [1, 2, 3]], [40, [2, 3]], [60, [2, 3]]], ipad: [[20, [1, 2]], [29, [1, 2]], [40, [1, 2]], [76, [1, 2]], [83.5, [2]]], 'ios-marketing': [[1024, [1]]] };
  const emitted = new Set();
  for (const [idiom, slots] of Object.entries(iosSlots)) for (const [pt, scales] of slots) for (const scale of scales) {
    const filename = `Icon-App-${pt}x${pt}@${scale}x.png`;
    iosImages.push({ idiom, size: `${pt}x${pt}`, scale: `${scale}x`, filename });
    if (!emitted.has(filename)) await png(`ios/AppIcon.appiconset/${filename}`, square, pt * scale, true);
    emitted.add(filename);
  }
  json('ios/AppIcon.appiconset/Contents.json', { images: iosImages, info: { author: 'xcode', version: 1 } });
  const macImages = [], macPngs = new Map();
  for (const pt of [16, 32, 128, 256, 512]) for (const scale of [1, 2]) {
    const size = pt * scale, filename = `app_icon_${size}.png`;
    macImages.push({ idiom: 'mac', size: `${pt}x${pt}`, scale: `${scale}x`, filename });
    if (!macPngs.has(size)) macPngs.set(size, await png(`macos/AppIcon.appiconset/${filename}`, square, size, true));
  }
  json('macos/AppIcon.appiconset/Contents.json', { images: macImages, info: { author: 'xcode', version: 1 } });
  const icnsTypes = { icp4: 16, icp5: 32, icp6: 64, ic07: 128, ic08: 256, ic09: 512, ic10: 1024, ic11: 32, ic12: 64, ic13: 256, ic14: 512 };
  const icns = packIcns(Object.entries(icnsTypes).map(([type, size]) => ({ type, data: macPngs.get(size) })));
  write('macos/Eromi.icns', icns);
  assert.equal(icns.readUInt32BE(4), icns.length);
  for (let p = 8; p < icns.length;) { const length = icns.readUInt32BE(p + 4); assert(length > 8 && p + length <= icns.length); assert.equal(icns.subarray(p + 8, p + 16).toString('hex'), '89504e470d0a1a0a'); p += length; }

  write('apple/icon-composer/02-disc.svg', svg(circle));
  write('apple/icon-composer/03-kana.svg', svg(kanaPaths.join('')));
  json('apple/icon-composer/handoff-notes.json', { format: 'Eromi design handoff notes; not a native .icon file', canvas: [1024, 1024], backgroundColor: plum, foregroundFilesBackToFront: ['02-disc.svg', '03-kana.svg'], alignment: 'Keep original 1024x1024 coordinates; no content trimming or individual recentering.', desiredAppearance: 'Approved flat v3; opaque foreground, no added shadows, blur, translucency or gloss.', nativeIconComposerValidation: false });

  write('windows/eromi-desktop.svg', plate);
  const winSizes = [16, 20, 24, 32, 40, 48, 64, 128, 256], icoFrames = [];
  for (const size of winSizes) {
    const buffer = await png(`windows/png/eromi-${size}.png`, plate, size);
    const raw = await sharp(buffer).ensureAlpha().raw().toBuffer();
    icoFrames.push({ size, data: size === 256 ? buffer : icoDib(raw, size) });
  }
  const ico = packIco(icoFrames); write('windows/app_icon.ico', ico);
  assert.equal(ico.readUInt16LE(4), winSizes.length);
  let icoEnd = 6 + winSizes.length * 16;
  for (let i = 0; i < winSizes.length; i++) { const p = 6 + i * 16; assert.equal(ico.readUInt32LE(p + 12), icoEnd); icoEnd += ico.readUInt32LE(p + 8); }
  assert.equal(icoEnd, ico.length);
  write('linux/hicolor/scalable/apps/eromi.svg', plate);
  for (const size of [16, 24, 32, 48, 64, 128, 256, 512]) await png(`linux/hicolor/${size}x${size}/apps/eromi.png`, plate, size);

  for (const platform of ['ios', 'macos']) {
    const catalog = JSON.parse(fs.readFileSync(path.join(out, platform, 'AppIcon.appiconset/Contents.json')));
    for (const item of catalog.images) {
      const meta = await sharp(path.join(out, platform, 'AppIcon.appiconset', item.filename)).metadata();
      assert.equal(meta.width, parseFloat(item.size) * parseFloat(item.scale));
      assert.equal(meta.height, meta.width); assert.equal(meta.hasAlpha, false);
    }
  }
  const safeRadius = 388 * adaptiveScale;
  assert(safeRadius <= 33 && safeRadius * 2 >= 48);
  json('manifest.json', { sourceVersion: 'approved-v3', canonicalSource: '../eromi-master-editable.svg', sourceSha256: sourceChecks.sha256, generator: 'tools/build-platform-icons.cjs', renderer: `sharp ${sharp.versions.sharp} / librsvg ${sharp.versions.rsvg}`, adaptiveIcon: { canvasDp: 108, nominalViewportDp: 72, foregroundScale: adaptiveScale, foregroundTranslateDp: adaptiveTranslate, discDiameterDp: safeRadius * 2, safeCircleDiameterDp: 66, radialClearanceDp: 33 - safeRadius }, iosSlots: iosImages.length, macosSlots: macImages.length, windowsIcoSizes: winSizes, icnsTypes, artworkChanges: 'No glyph or disc redesign. Android uses 18dp adaptive inset; Windows/Linux and Android legacy use the approved rounded presentation plate.', checks: { sourceHashes: true, pngDimensionsAndColorSpace: true, appleCatalogReferencesAndNoAlpha: true, androidLogoInsideSafeCircle: true, icoDirectoryAndOffsets: true, icnsChunkSizes: true }, pendingNativeChecks: ['Icon Composer / Xcode actool compilation on macOS', 'Native macOS ICNS decoding', 'Installed launcher and device checks'], fileScope: 'Production icon resources; review images, documentation and validation reports are excluded.', files: files.map(file => ({ file, bytes: fs.statSync(path.join(out, file)).size, sha256: sha(fs.readFileSync(path.join(out, file))) })) });
  const display = artwork => artwork.replace(/^<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '');
  let board = '<rect width="1400" height="1010" fill="#fff8fb"/><g fill="#38243F" font-family="sans-serif"><text x="48" y="60" font-size="34" font-weight="bold">Eromi / platform assets v3</text><text x="48" y="94" font-size="17">Production resource review — masks below are simulations, not installed-device captures.</text></g>';
  const panels = [
    ['Android / circle', adaptiveColor, 'circle'], ['Android / rounded square', adaptiveColor, 'rounded'],
    ['Android / themed', adaptiveSvg(monoPath.replace('#000000', blush), `<rect width="108" height="108" fill="${plum}"/>`), 'rounded'],
    ['Apple / default PNG', square, 'apple'], ['Windows / ICO plate', plate, 'none'], ['Linux / hicolor', plate, 'none']
  ];
  panels.forEach(([label, art, mask], i) => {
    const x = 50 + (i % 3) * 450, y = 135 + Math.floor(i / 3) * 300;
    const isAndroid = i < 3;
    const clip = mask === 'circle' ? '<circle cx="90" cy="90" r="90"/>' : `<rect width="180" height="180" rx="${mask === 'apple' ? 40 : 36}"/>`;
    board += `<text x="${x}" y="${y + 22}" fill="${plum}" font-family="sans-serif" font-size="21">${label}</text><g transform="translate(${x} ${y + 45})"><defs><clipPath id="p${i}">${clip}</clipPath></defs><g${mask === 'none' ? '' : ` clip-path="url(#p${i})"`}>`;
    board += isAndroid ? `<g transform="scale(2.5) translate(-18 -18)">${display(art)}</g>` : `<g transform="scale(${180 / 1024})">${display(art)}</g>`;
    board += '</g></g>';
  });
  board += `<path d="M48 740H1350" stroke="#ddcfdc"/><text x="48" y="782" fill="${plum}" font-family="sans-serif" font-size="23">Windows / Linux native sizes</text>`;
  let x = 48;
  for (const size of [16, 20, 24, 32, 40, 48, 64, 128]) {
    board += `<g transform="translate(${x} ${930 - size}) scale(${size / 1024})">${display(plate)}</g><text x="${x}" y="960" font-family="sans-serif" font-size="16" fill="${plum}">${size}px</text>`;
    x += size + 53;
  }
  const review = `<svg xmlns="http://www.w3.org/2000/svg" width="1400" height="1010" viewBox="0 0 1400 1010">${board}</svg>`;
  write('platform-review.svg', review);
  await sharp(Buffer.from(review)).png().toFile(path.join(out, 'platform-review.png'));
  console.log(JSON.stringify({ generatedFiles: files.length + 1, output: out, iosSlots: iosImages.length, macosSlots: macImages.length, windowsIcoSizes: winSizes, androidDiscDiameterDp: safeRadius * 2 }, null, 2));
}
main().catch(error => { console.error(error); process.exitCode = 1; });
