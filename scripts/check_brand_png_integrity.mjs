import { readFileSync } from 'node:fs'
import { inflateSync } from 'node:zlib'

// Validate the *decoded* first-party raster icons, not merely their PNG
// signature and width. This gate catches truncated or empty generated images.
const icons = [
  ['public/apple-touch-icon.png', 180],
  ['public/icons/icon-192.png', 192],
  ['public/icons/icon-512.png', 512],
  ['ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', 1024],
  ['ios/App/App/Assets.xcassets/Splash.imageset/splash-2732x2732.png', 2732],
  ['ios/App/App/Assets.xcassets/Splash.imageset/splash-2732x2732-1.png', 2732],
  ['ios/App/App/Assets.xcassets/Splash.imageset/splash-2732x2732-2.png', 2732],
]
function crc32(bytes) {
  let c = 0xffffffff
  for (const b of bytes) {
    c ^= b
    for (let i = 0; i < 8; i++) c = c & 1 ? (c >>> 1) ^ 0xedb88320 : c >>> 1
  }
  return (c ^ 0xffffffff) >>> 0
}
function verify(file, expected) {
  const png = readFileSync(file)
  if (!png.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) {
    throw Error('invalid PNG signature')
  }
  let offset = 8, meta, palette, compressed = [], ended = false
  while (offset + 12 <= png.length) {
    const length = png.readUInt32BE(offset)
    if (offset + length + 12 > png.length) throw Error('truncated PNG chunk')
    const kind = png.toString('ascii', offset + 4, offset + 8)
    const body = png.subarray(offset + 8, offset + 8 + length)
    const bytes = png.subarray(offset + 4, offset + 8 + length)
    if (crc32(bytes) !== png.readUInt32BE(offset + 8 + length)) throw Error('bad PNG CRC: ' + kind)
    if (kind === 'IHDR') meta = { width: body.readUInt32BE(0), height: body.readUInt32BE(4), depth: body[8], color: body[9], interlace: body[12] }
    if (kind === 'PLTE') palette = body
    if (kind === 'IDAT') compressed.push(body)
    if (kind === 'IEND') { ended = true; break }
    offset += length + 12
  }
  if (!ended || !meta || !compressed.length) throw Error('incomplete PNG')
  if (meta.width !== expected || meta.height !== expected || meta.interlace !== 0) throw Error('unexpected PNG dimensions/interlace')
  const channels = ({ 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 })[meta.color]
  if (!channels || meta.depth !== 8) throw Error('unexpected PNG color type / depth')
  const pixels = inflateSync(Buffer.concat(compressed))
  const scanline = meta.width * channels + 1
  if (pixels.length !== meta.height * scanline) throw Error('truncated/corrupt decompressed pixels')
  if (meta.color === 3) {
    if (!palette || palette.length % 3 !== 0) throw Error('invalid indexed palette')
    let lime = false
    for (let i = 0; i < palette.length; i += 3) {
      if (palette[i] >= 160 && palette[i + 1] >= 210 && palette[i + 2] <= 130) lime = true
    }
    if (!lime) throw Error('neon-lime palette color missing')
    // The original generated indexed PNGs use unfiltered scanlines.
    if (pixels[0] === 0) {
      let nonzero = 0, unfiltered = 0
      for (let y = 0; y < meta.height; y++) {
        if (pixels[y * scanline] !== 0) continue
        unfiltered++
        for (let x = 1; x < scanline; x++) nonzero += pixels[y * scanline + x] !== 0 ? 1 : 0
      }
      if (unfiltered === meta.height && nonzero < expected * expected * .02) throw Error('logo appears empty')
    }
  }
  return expected + 'x' + expected + ' PNG checksums, pixels, and palette valid'
}
let failures = 0
for (const [file, size] of icons) {
  try { console.log('PASS', file, verify(file, size)) }
  catch (error) { console.error('FAIL', file, error.message); failures++ }
}
if (failures) process.exitCode = 1
