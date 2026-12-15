// Draw a rectangle on a software surface and read the pixels back.
const path = require('path');
const root = path.join(process.env.PREFIX, 'share/flutter/bin/cache/flutter_web_sdk/canvaskit');
(async () => {
  for (const dir of ['.', 'chromium', 'webparagraph']) {
    const d = path.join(root, dir);
    const mod = await import(path.join(d, 'canvaskit.js'));
    const init = mod.default ?? mod;
    const wasmBinary = require('fs').readFileSync(path.join(d, 'canvaskit.wasm'));
    // built for browsers: compile the module here instead of fetch()
    const instantiateWasm = (imports, done) => {
      WebAssembly.instantiate(wasmBinary, imports).then((r) => done(r.instance, r.module));
      return {};
    };
    const ck = await init({ instantiateWasm });
    const surface = ck.MakeSurface(32, 32);
    const paint = new ck.Paint();
    paint.setColor(ck.Color(10, 200, 30, 1));
    surface.getCanvas().drawRect(ck.LTRBRect(0, 0, 32, 32), paint);
    surface.flush();
    const px = surface.getCanvas().readPixels(5, 5, {
      width: 1, height: 1, colorType: ck.ColorType.RGBA_8888,
      alphaType: ck.AlphaType.Unpremul, colorSpace: ck.ColorSpace.SRGB,
    });
    console.log(dir, Array.from(px));
    if (Array.from(px).join() !== '10,200,30,255') process.exit(1);
  }
})().catch((e) => { console.error(e); process.exit(1); });
