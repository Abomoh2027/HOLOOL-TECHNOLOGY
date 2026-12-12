import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";

const root = path.resolve(".");
const assets = path.join(root, "assets");
fs.mkdirSync(assets, { recursive: true });

function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let i = 0; i < 8; i++) {
      crc = (crc >>> 1) ^ (0xedb88320 & -(crc & 1));
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const name = Buffer.from(type);
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const check = Buffer.alloc(4);
  check.writeUInt32BE(crc32(Buffer.concat([name, data])), 0);
  return Buffer.concat([length, name, data, check]);
}

function encodePng(width, height, rgba) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 6;
  header[10] = 0;
  header[11] = 0;
  header[12] = 0;

  const scanlines = Buffer.alloc(height * (width * 4 + 1));
  for (let y = 0; y < height; y++) {
    const row = y * (width * 4 + 1);
    scanlines[row] = 0;
    rgba.copy(scanlines, row + 1, y * width * 4, (y + 1) * width * 4);
  }

  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk("IHDR", header),
    chunk("IDAT", zlib.deflateSync(scanlines, { level: 9 })),
    chunk("IEND", Buffer.alloc(0))
  ]);
}

function canvas(width, height, color) {
  const data = Buffer.alloc(width * height * 4);
  for (let i = 0; i < width * height; i++) {
    data[i * 4] = color[0];
    data[i * 4 + 1] = color[1];
    data[i * 4 + 2] = color[2];
    data[i * 4 + 3] = color[3];
  }
  return data;
}

function blend(data, width, x, y, color, alpha = 1) {
  if (x < 0 || y < 0 || x >= width) return;
  const i = (y * width + x) * 4;
  const a = Math.max(0, Math.min(1, alpha * color[3] / 255));
  const inv = 1 - a;
  data[i] = Math.round(data[i] * inv + color[0] * a);
  data[i + 1] = Math.round(data[i + 1] * inv + color[1] * a);
  data[i + 2] = Math.round(data[i + 2] * inv + color[2] * a);
  data[i + 3] = Math.round(data[i + 3] * inv + 255 * a);
}

function roundedRect(data, width, height, x, y, w, h, radius, color) {
  const x0 = Math.max(0, Math.floor(x));
  const y0 = Math.max(0, Math.floor(y));
  const x1 = Math.min(width, Math.ceil(x + w));
  const y1 = Math.min(height, Math.ceil(y + h));
  for (let py = y0; py < y1; py++) {
    for (let px = x0; px < x1; px++) {
      const cx = px < x + radius ? x + radius : px >= x + w - radius ? x + w - radius : px;
      const cy = py < y + radius ? y + radius : py >= y + h - radius ? y + h - radius : py;
      const dx = px - cx;
      const dy = py - cy;
      if (dx * dx + dy * dy <= radius * radius) blend(data, width, px, py, color);
    }
  }
}

function circle(data, width, height, cx, cy, radius, color) {
  const x0 = Math.max(0, Math.floor(cx - radius));
  const x1 = Math.min(width, Math.ceil(cx + radius));
  const y0 = Math.max(0, Math.floor(cy - radius));
  const y1 = Math.min(height, Math.ceil(cy + radius));
  for (let py = y0; py < y1; py++) {
    for (let px = x0; px < x1; px++) {
      const dx = px - cx;
      const dy = py - cy;
      if (dx * dx + dy * dy <= radius * radius) blend(data, width, px, py, color);
    }
  }
}

function drawMark(data, width, height, cx, cy, size, monochrome = false) {
  const s = size / 512;
  const colorA = monochrome ? [255, 255, 255, 255] : [126, 225, 228, 255];
  const colorB = monochrome ? [255, 255, 255, 255] : [64, 197, 216, 255];
  const left = cx - 178 * s;
  const top = cy - 112 * s;
  roundedRect(data, width, height, left, top, 204 * s, 44 * s, 10 * s, colorA);
  roundedRect(data, width, height, left, top + 82 * s, 182 * s, 44 * s, 10 * s, colorB);
  roundedRect(data, width, height, left, top + 164 * s, 204 * s, 44 * s, 10 * s, colorA);
  circle(data, width, height, cx + 152 * s, cy - 133 * s, 23 * s, [255, 255, 255, 255]);
}

function iconPng() {
  const w = 1024, h = 1024;
  const data = canvas(w, h, [7, 26, 51, 255]);
  roundedRect(data, w, h, 72, 72, 880, 880, 220, [18, 68, 96, 255]);
  roundedRect(data, w, h, 112, 112, 800, 800, 190, [12, 45, 70, 255]);
  drawMark(data, w, h, 512, 512, 720, false);
  return encodePng(w, h, data);
}

function adaptivePng() {
  const w = 432, h = 432;
  const data = canvas(w, h, [0, 0, 0, 0]);
  roundedRect(data, w, h, 20, 20, 392, 392, 100, [16, 73, 104, 90]);
  drawMark(data, w, h, 216, 216, 330, false);
  return encodePng(w, h, data);
}

function splashPng() {
  const w = 600, h = 600;
  const data = canvas(w, h, [0, 0, 0, 0]);
  drawMark(data, w, h, 300, 300, 390, false);
  return encodePng(w, h, data);
}

function notificationPng() {
  const w = 96, h = 96;
  const data = canvas(w, h, [0, 0, 0, 0]);
  drawMark(data, w, h, 48, 48, 68, true);
  return encodePng(w, h, data);
}

fs.writeFileSync(path.join(assets, "icon.png"), iconPng());
fs.writeFileSync(path.join(assets, "adaptive-icon.png"), adaptivePng());
fs.writeFileSync(path.join(assets, "splash.png"), splashPng());
fs.writeFileSync(path.join(assets, "notification-icon.png"), notificationPng());
console.log("Generated Android app icon, adaptive icon, splash and notification icon.");
