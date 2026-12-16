import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const sharp = require('sharp');

const raiz = path.resolve(import.meta.dirname, '..');
const logo = path.join(raiz, 'assets/branding/logo_miwi.png');
const icono = path.join(raiz, 'assets/branding/icon_miwi.png');
const splash = path.join(raiz, 'assets/branding/splash_miwi.png');

async function cuadrado(destino, tamano, margen) {
  const origen = sharp(logo);
  const meta = await origen.metadata();
  const interior = tamano - margen * 2;
  const escala = Math.min(interior / meta.width, interior / meta.height);
  const ancho = Math.round(meta.width * escala);
  const alto = Math.round(meta.height * escala);
  const buffer = await origen.resize(ancho, alto).png().toBuffer();

  await sharp({
    create: {
      width: tamano,
      height: tamano,
      channels: 4,
      background: { r: 255, g: 255, b: 255, alpha: 1 },
    },
  })
    .composite([{ input: buffer, gravity: 'centre' }])
    .png()
    .toFile(destino);
}

await cuadrado(icono, 1024, 140);
await cuadrado(splash, 1024, 80);
console.log('ok', fs.statSync(icono).size, fs.statSync(splash).size);
