// Draws Media/Art/GuideArrow.tga: the bronze direction arrow of the RestedXP theme (Modules/RestedXP.lua).
//   node tools/arrowart.js
// 64x64, pointing up. Everything stays within 31 px of the centre: the arrow turns in place.
const fs = require('fs'), path = require('path')
const N = 64, SS = 8
const TIP = [32, 9], RIGHT = [49, 51], NOTCH = [32, 42], LEFT = [15, 51]
const POLY = [TIP, RIGHT, NOTCH, LEFT]
const RIM = 2.2, EDGE = 4.5                       // px outside the shape: light rim, then dark outline
const LIT = [217, 173, 120], SHADE = [150, 112, 60]   // the two halves (bronze5, a little under bronze3)
const RIMC = [255, 226, 176], DARK = [18, 14, 9]

function dist(x, y) {   // signed distance to the shape, negative inside
  let d = Infinity, inside = false
  for (let i = 0, j = POLY.length - 1; i < POLY.length; j = i++) {
    const [ax, ay] = POLY[j], [bx, by] = POLY[i]
    const ex = bx - ax, ey = by - ay
    const t = Math.max(0, Math.min(1, ((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey)))
    d = Math.min(d, Math.hypot(x - ax - t * ex, y - ay - t * ey))
    if ((ay > y) !== (by > y) && x < ax + (y - ay) * ex / ey) inside = !inside
  }
  return inside ? -d : d
}

const buf = Buffer.alloc(18 + N * N * 4)
buf[2] = 2; buf.writeUInt16LE(N, 12); buf.writeUInt16LE(N, 14); buf[16] = 32; buf[17] = 8   // bottom-up BGRA
for (let py = 0; py < N; py++) for (let px = 0; px < N; px++) {
  let r = 0, g = 0, b = 0, hits = 0
  for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
    const x = px + (sx + 0.5) / SS, y = py + (sy + 0.5) / SS, d = dist(x, y)
    if (d > EDGE) continue
    const c = d > RIM ? DARK : d > 0 ? RIMC : x < N / 2 ? LIT : SHADE
    r += c[0]; g += c[1]; b += c[2]; hits++
  }
  const o = 18 + ((N - 1 - py) * N + px) * 4
  const c = hits ? [b / hits, g / hits, r / hits] : [DARK[2], DARK[1], DARK[0]]
  for (let i = 0; i < 3; i++) buf[o + i] = Math.round(c[i])
  buf[o + 3] = Math.round(255 * hits / (SS * SS))
}
fs.writeFileSync(path.join(__dirname, '../Media/Art/GuideArrow.tga'), buf)
