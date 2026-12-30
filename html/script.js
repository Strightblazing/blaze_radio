'use strict';

const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'blaze_radio';

const cfg = {
    openKey: 'F10',
    clickVolume: 0.15,
    maxNickname: 24,
    minChannel: 1,
    maxChannel: 999,
    staticVolume: 0.3,
};

const ui = {
    open: false,
    menuOpen: false,
    screen: { power: false, channel: '', label: '', callsign: '', volume: 7, pending: false },
    hud: { visible: false, listVisible: true, channel: '', label: '', encrypted: false, members: [], selfId: 0, maxRows: 10 },
    talking: new Set(),
    talkOrder: [], // most recent talker last
    staticLevels: new Map(), // talker id -> static 0..1
    signal: { bars: 4, tower: null, cutOff: false, enabled: true },
    entry: null, // channel being typed on the keypad
    layoutMode: false,
    presets: [], // [slot] = { channel, label, locked } | false
    scan: { on: false, channels: [] },
    scanTalkers: new Map(), // id -> { channel, label, name, callsign, static }
    layout: { radio: null, hud: null }, // { x, y } as fractions of the screen, s = size multiplier
    battery: { enabled: false, level: 100, charging: false },
    emergency: null, // { text, channel, until }
};

const $ = (id) => document.getElementById(id);
const el = {
    hud: $('hud'), hudCh: $('hud-ch'), hudLabel: $('hud-label'), hudLock: $('hud-lock'),
    hudStatus: $('hud-status'), hudList: $('hud-list'), hudBars: $('hud-bars'),
    radio: $('radio'), tft: $('tft'), led: $('led'),
    stBars: $('st-bars'), stTower: $('st-tower'), stKey: $('st-key'),
    zone: $('t-zone'), num: $('t-num'), label: $('t-label'), unit: $('t-unit'), right: $('t-right'),
    banner: $('t-banner'), bannerTag: $('t-banner-tag'), bannerText: $('t-banner-text'), softMid: $('t-soft-mid'),
    menu: $('menu'), inChannel: $('in-channel'), inNick: $('in-nick'),
    listKey: document.querySelector('[data-key="list"]'),
};

/* touch case (html/housings/case.webp, 439 x 1100 px): fitted to 330 wide, sitting on the bottom (y + 43).
   No keypad: the knobs are CH and VOL, the soft keys sit along the bottom of the big screen. */
const CASE = { w: 330, h: 827, top: 43 };
const TOUCH = {
    screen: [64, 391, 201, 366, 6], led: [291, 350, 18, 7, 3.5], // in the LED window on the right of the top bezel
    chDown: [143, 205, 21, 90, 8], chUp: [164, 205, 22, 90, 8],
    volDown: [263, 246, 26, 56, 8], volUp: [289, 246, 27, 56, 8],
    emer: [205, 282, 30, 18, 5], // over the orange button painted on top of the case (EMER)
    soft1: [64, 725, 100, 27, 4], soft3: [165, 725, 100, 27, 4], // LIST | MENU (no middle key: the list shows the count, Scan has a tile)
    x1: [135, 784, 58, 26, 13], // the oval button under the screen: Back
    power: [21.1, 321.2, 33, 33, 16.5], // the round power key painted on the left of the top bezel (POWER)
    pwrled: [24.6, 324.7, 26, 26, 13], // its LED ring: follows the radio's state, lit part = battery left
};
const MODELS = { tx: Object.assign({ case: true }, TOUCH) };

/* Photo cases (MENU > Settings > Case): a cut-out picture of the radio, keys placed over it.
   Parts are in the picture's own pixels and fitted into the 330 x 870 radio box below.
   Each has its own screen look (.model-rg / .model-lc in style.css) and its own screen width (tftW). */
const PHOTO_CASES = {
    rg: { // RG-4 rugged: wide colour screen, three soft keys, call keys, d-pad, P1 / P2
        src: 'housings/case-rugged.webp', iw: 410, ih: 976, tftW: 260, soft: ['MENU', 'LIST'], softMid: 'PRESET', parts: {
            screen: [68, 276, 280, 253, 14],
            soft3: [73, 544, 87, 42, 9], zones: [168, 544, 83, 42, 9], soft1: [259, 544, 85, 42, 9], // Menu | Presets | List
            x2: [73, 601, 74, 50, 9], x1: [274, 601, 70, 50, 9], // green = scan, red = back
            up: [186, 597, 50, 30, 6], down: [186, 688, 50, 30, 6], left: [155, 630, 30, 54, 6], right: [237, 630, 30, 54, 6], ok: [188, 629, 47, 57, 10],
            k1: [73, 663, 74, 50, 9], k2: [274, 663, 70, 50, 9], // P1 / P2 = presets 1 and 2 (hold to save)
            chDown: [56, 93, 46, 78, 14], chUp: [102, 93, 45, 78, 14], // left knob: channel
            volDown: [168, 76, 44, 100, 14], volUp: [212, 76, 44, 100, 14], // right knob: on / off / volume
            emer: [171, 175, 67, 21, 7], // orange key on top
            power: [5, 500, 24, 62, 6], // side key under the PTT
        },
    },
    lc: { // LC-2 county: green monochrome LCD
        src: 'housings/case-county.webp', iw: 378, ih: 972, tftW: 236, soft: ['LIST', 'SCAN'], parts: {
            screen: [88, 573, 219, 111, 5],
            soft1: [79, 712, 72, 43, 9], soft2: [245, 712, 73, 43, 9], // left soft = list, right soft = scan
            up: [162, 715, 77, 45, 9], down: [160, 766, 79, 53, 9],
            x1: [79, 765, 72, 54, 9], // house key: back / home
            x4: [245, 765, 73, 54, 9], // list key: menu
            chDown: [41, 214, 49, 78, 14], chUp: [90, 214, 49, 78, 14], // left knob: channel
            volDown: [151, 193, 45, 104, 14], volUp: [196, 193, 46, 104, 14], // tall knob: on / off / volume
            emer: [128, 296, 55, 20, 6], // orange key on top
            power: [0, 585, 24, 60, 6], // side key under the PTT
        },
    },
};
for (const [name, c] of Object.entries(PHOTO_CASES)) {
    const s = Math.min(330 / c.iw, 870 / c.ih);
    const L = (330 - c.iw * s) / 2, T = 870 - c.ih * s;
    const parts = { photo: c.src, tftW: c.tftW, soft: c.soft, softMid: c.softMid, box: [L, T, c.iw * s, c.ih * s] };
    for (const [k, r] of Object.entries(c.parts)) parts[k] = [L + r[0] * s, T + r[1] * s, r[2] * s, r[3] * s, r[4] * s];
    MODELS[name] = parts;
}
const CASE_MODEL = { rugged: 'rg', county: 'lc' }; // case setting -> model (black / lime = the TX-9)

// The case's round emblem gets the Blaze Scriptworks flame </> pressed into it, in the case's own colour
const loadImg = (src) => new Promise((ok, bad) => { const i = new Image(); i.onload = () => ok(i); i.onerror = bad; i.src = src; });
let caseUrl = null, casePromise = null;

// The orange emergency button, painted into the case on the top between the knobs so it is lit like
// the real knobs (front-left light), sits in a dark socket and carries the same grain as the case.
const EMER = { x: 292, y: 334.5, r: 18, h: 12, ry: 3, topY: 330, frontY: 338.5 }; // top surface of the case is y 330-338 // socket centre on the top surface, cap half-width and height (case px)
// Power key: a round button pressed into the front of the top bezel, left side, with an LED ring
// around it (the ring is a live element, TOUCH.pwrled; the groove it sits in is painted here)
const POWER = { x: 50, y: 392, r: 13, ring: 15.6 }; // centre, cap radius and ring radius in case.webp pixels
function paintPower(g) {
    const { x, y, r, ring } = POWER;
    const circle = (rad) => { g.beginPath(); g.arc(x, y, rad, 0, Math.PI * 2); };
    g.save();
    // socket: dark recess with a light lip at the bottom (lit from the top like the bezel)
    circle(ring + 2.2); g.fillStyle = 'rgba(6,6,8,.92)'; g.fill();
    g.strokeStyle = 'rgba(255,255,255,.10)'; g.lineWidth = 1; g.beginPath(); g.arc(x, y, ring + 2.6, Math.PI * 0.2, Math.PI * 0.8); g.stroke();
    // LED groove: frosted light pipe (dark when off; the live ring lights it)
    g.strokeStyle = '#1b1d20'; g.lineWidth = 3.4; circle(ring); g.stroke();
    g.strokeStyle = 'rgba(255,255,255,.07)'; g.lineWidth = 0.8; circle(ring + 0.6); g.stroke();
    // cap: rubber dome, a touch lighter than the case
    const cap = g.createRadialGradient(x - r * 0.35, y - r * 0.45, 1, x, y, r);
    cap.addColorStop(0, '#62666b'); cap.addColorStop(0.55, '#3d4044'); cap.addColorStop(1, '#222427');
    circle(r); g.fillStyle = cap; g.fill();
    g.strokeStyle = 'rgba(0,0,0,.55)'; g.lineWidth = 0.8; circle(r); g.stroke();
    g.strokeStyle = 'rgba(255,255,255,.18)'; g.lineWidth = 0.8; g.beginPath(); g.arc(x, y, r - 1, Math.PI * 1.1, Math.PI * 1.75); g.stroke();
    // power symbol, printed light grey
    g.strokeStyle = 'rgba(228,231,235,.9)'; g.lineWidth = 1.9; g.lineCap = 'round';
    g.beginPath(); g.arc(x, y + 0.8, 5.8, -Math.PI * 0.3, Math.PI * 1.3); g.stroke();
    g.beginPath(); g.moveTo(x, y - 6.2); g.lineTo(x, y + 0.6); g.stroke();
    g.restore();
}

function paintEmergency(g) {
    const { x, y, r, h, ry, topY, frontY } = EMER;
    const ell = (cx, cy, rx, ry2) => { g.beginPath(); g.ellipse(cx, cy, rx, ry2, 0, 0, Math.PI * 2); };
    g.save();
    // shadows stay on the top surface only (never spill over the front edge)
    g.save();
    g.beginPath(); g.rect(x - r - 30, topY - 20, (r + 30) * 2, frontY - topY + 20); g.clip();
    g.globalCompositeOperation = 'source-atop'; // only on the case itself, never on the transparent air above it
    // soft cast shadow, thrown right and back (light comes from the front-left, like on the knobs)
    g.filter = 'blur(2.5px)';
    g.fillStyle = 'rgba(0,0,0,.38)'; ell(x + 6, y - 1, r + 4, ry + 1.5); g.fill();
    g.filter = 'none';
    // thin seam where the cap goes into the case, like under the knob collars
    g.fillStyle = 'rgba(12,12,14,.85)'; ell(x, y, r + 1.6, ry + 0.8); g.fill();
    g.restore();
    // cap side: a short cylinder, shaded across like the knobs
    const side = g.createLinearGradient(x - r, 0, x + r, 0);
    side.addColorStop(0, '#4a1b00'); side.addColorStop(0.12, '#9c4100'); side.addColorStop(0.33, '#f58a2a');
    side.addColorStop(0.5, '#e57612'); side.addColorStop(0.82, '#a94b00'); side.addColorStop(1, '#3d1600');
    g.fillStyle = side;
    g.beginPath();
    g.moveTo(x - r, y - h);
    g.lineTo(x - r, y);
    g.ellipse(x, y, r, ry, 0, Math.PI, 0, true);
    g.lineTo(x + r, y - h);
    g.closePath();
    g.fill();
    // soft dark band where the cap meets the socket
    const foot = g.createLinearGradient(0, y - 3, 0, y + ry);
    foot.addColorStop(0, 'rgba(0,0,0,0)'); foot.addColorStop(1, 'rgba(0,0,0,.25)');
    g.fillStyle = foot; g.beginPath(); g.ellipse(x, y, r, ry, 0, 0, Math.PI); g.lineTo(x - r, y - 3); g.lineTo(x + r, y - 3); g.fill();
    // top face: slightly domed, lighter toward the front-left
    const top = g.createRadialGradient(x - r * 0.35, y - h - 1.5, 1, x, y - h, r);
    top.addColorStop(0, '#ffb466'); top.addColorStop(0.55, '#f7891f'); top.addColorStop(1, '#c35a00');
    g.fillStyle = top; ell(x, y - h, r, ry); g.fill();
    g.strokeStyle = 'rgba(70,25,0,.45)'; g.lineWidth = 0.8; ell(x, y - h, r - 0.4, ry - 0.3); g.stroke();
    g.strokeStyle = 'rgba(255,220,170,.35)'; g.lineWidth = 0.8; g.beginPath(); g.ellipse(x, y - h, r - 1.2, ry - 0.8, 0, Math.PI * 1.05, Math.PI * 1.65); g.stroke();
    g.restore();
    // matte grain like the case
    const bx = x - r - 6, by = y - h - 6, bw = (r + 6) * 2, bh = h + 14;
    const im = g.getImageData(bx, by, bw, bh), p = im.data;
    let seed = 7;
    const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
    for (let i = 0; i < p.length; i += 4) {
        if (p[i] > p[i + 2] + 40) { // orange pixels only
            const n = (rnd() - 0.5) * 14;
            p[i] = Math.max(0, Math.min(255, p[i] + n)); p[i + 1] = Math.max(0, Math.min(255, p[i + 1] + n * 0.7)); p[i + 2] = Math.max(0, Math.min(255, p[i + 2] + n * 0.4));
        }
    }
    g.putImageData(im, bx, by);
}
function buildCase() {
    if (casePromise) return casePromise;
    casePromise = Promise.all([loadImg('housings/case.webp'), loadImg('housings/blaze-logo.png')]).then(([img, logo]) => {
        const c = document.createElement('canvas');
        c.width = img.naturalWidth; c.height = img.naturalHeight;
        const g = c.getContext('2d');
        g.drawImage(img, 0, 0);
        const cx = 219, cy = 392, r = 25;
        // face colour: the ring just inside the rim
        const px = g.getImageData(cx - r, cy - r, r * 2, r * 2).data;
        let sum = 0, n = 0;
        for (let y = 0; y < r * 2; y++) for (let x = 0; x < r * 2; x++) {
            const d = Math.hypot(x - r, y - r);
            if (d > r - 6 && d < r - 2) { const i = (y * r * 2 + x) * 4; sum += (px[i] + px[i + 1] + px[i + 2]) / 3; n++; }
        }
        const face = Math.round(sum / Math.max(n, 1));
        const grey = (v) => { v = Math.max(0, Math.min(255, Math.round(v))); return `rgb(${v},${v},${v})`; };
        // plain face (covers what was there), lit a touch from the top
        const fg = g.createRadialGradient(cx, cy - r * 0.6, 2, cx, cy, r);
        fg.addColorStop(0, grey(face + 10)); fg.addColorStop(1, grey(face - 6));
        g.fillStyle = fg;
        g.beginPath(); g.arc(cx, cy, r - 1, 0, Math.PI * 2); g.fill();

        // masks from the badge: flame (red) and code (white), just the icon part
        // Blaze Scriptworks logo (transparent PNG): trim to the drawn part, work at ~420 px high
        const full = document.createElement('canvas'); full.width = logo.naturalWidth; full.height = logo.naturalHeight;
        const fg2 = full.getContext('2d'); fg2.drawImage(logo, 0, 0);
        const fd = fg2.getImageData(0, 0, full.width, full.height).data;
        let tx0 = full.width, ty0 = full.height, tx1 = 0, ty1 = 0;
        for (let y = 0; y < full.height; y++) for (let x = 0; x < full.width; x++) {
            if (fd[(y * full.width + x) * 4 + 3] > 60) { if (x < tx0) tx0 = x; if (x > tx1) tx1 = x; if (y < ty0) ty0 = y; if (y > ty1) ty1 = y; }
        }
        const SX = tx0, SY = ty0, sc = 420 / (ty1 - ty0 + 1);
        const SW = Math.round((tx1 - tx0 + 1) * sc), SH = 420;
        const src = document.createElement('canvas'); src.width = SW; src.height = SH;
        const sg = src.getContext('2d');
        sg.imageSmoothingQuality = 'high';
        sg.drawImage(logo, SX, SY, tx1 - tx0 + 1, ty1 - ty0 + 1, 0, 0, SW, SH);
        const sd = sg.getImageData(0, 0, SW, SH).data;
        // keep only the big pieces (the flame, < / >): the badge frame's corner bits get dropped
        const keepBig = (alpha) => {
            const N = SW * SH, lab = new Int32Array(N), keep = new Uint8Array(N);
            for (let s0 = 0; s0 < N; s0++) {
                if (alpha[s0] <= 40 || lab[s0]) continue;
                const list = [s0], st = [s0]; lab[s0] = 1;
                while (st.length) {
                    const p = st.pop(), x = p % SW;
                    for (const q of [x > 0 ? p - 1 : -1, x < SW - 1 ? p + 1 : -1, p - SW, p + SW]) {
                        if (q >= 0 && q < N && alpha[q] > 40 && !lab[q]) { lab[q] = 1; st.push(q); list.push(q); }
                    }
                }
                if (list.length >= 1500) for (const p of list) keep[p] = 1;
            }
            // soft edge pixels survive only next to a kept piece
            const near = new Uint8Array(N);
            for (let p = 0; p < N; p++) {
                if (!keep[p]) continue;
                const x = p % SW, y = (p / SW) | 0;
                for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) {
                    const xx = x + dx, yy = y + dy;
                    if (xx >= 0 && yy >= 0 && xx < SW && yy < SH) near[yy * SW + xx] = 1;
                }
            }
            for (let p = 0; p < N; p++) if (!near[p]) alpha[p] = 0;
            return alpha;
        };
        const mask = (pick) => {
            const m = document.createElement('canvas'); m.width = SW; m.height = SH;
            const mg = m.getContext('2d'); const out = mg.createImageData(SW, SH);
            const alpha = new Float32Array(SW * SH);
            for (let i = 0; i < sd.length; i += 4) alpha[i / 4] = pick(sd[i], sd[i + 1], sd[i + 2]) * sd[i + 3];
            keepBig(alpha);
            for (let i = 0; i < sd.length; i += 4) {
                out.data[i] = out.data[i + 1] = out.data[i + 2] = 255; out.data[i + 3] = alpha[i / 4];
            }
            mg.putImageData(out, 0, 0);
            return m;
        };
        const clamp = (v) => Math.max(0, Math.min(1, v));
        const code = (rr, gg, bb) => clamp((Math.min(rr, gg, bb) - 150) / 60);
        const flame = () => 1; // every drawn pixel of the logo (alpha does the shape)
        const tinted = (m, colour) => {
            const t = document.createElement('canvas'); t.width = SW; t.height = SH;
            const tg = t.getContext('2d');
            tg.drawImage(m, 0, 0);
            tg.globalCompositeOperation = 'source-in';
            tg.fillStyle = colour; tg.fillRect(0, 0, SW, SH);
            return t;
        };
        const flameM = mask(flame), codeM = mask(code);
        // full-colour logo for the boot screen: the badge's own colours, cut out with the same clean mask
        const logoC = document.createElement('canvas'); logoC.width = SW; logoC.height = SH;
        const lg = logoC.getContext('2d');
        lg.drawImage(src, 0, 0);
        lg.globalCompositeOperation = 'destination-in';
        lg.drawImage(flameM, 0, 0); // drops stray specks left from the background removal
        const bootMark = document.getElementById('boot-mark');
        if (bootMark) bootMark.src = logoC.toDataURL('image/png');
        const mh = r * 1.46, mw = mh * SW / SH, mx = cx - mw / 2, my = cy - mh / 2 - 0.5;
        g.imageSmoothingQuality = 'high';
        g.drawImage(tinted(flameM, 'rgba(0,0,0,.55)'), mx, my + 1.2, mw, mh);      // shadow below
        g.drawImage(tinted(flameM, 'rgba(255,255,255,.28)'), mx, my - 0.8, mw, mh); // light on top
        g.drawImage(tinted(flameM, grey(face + 24)), mx, my, mw, mh);              // raised flame
        g.drawImage(tinted(codeM, grey(face - 34)), mx, my, mw, mh);               // code cut in
        paintEmergency(g);
        paintPower(g);
        caseUrl = c.toDataURL('image/png');
        return caseUrl;
    }).catch(() => { caseUrl = 'housings/case.webp'; return caseUrl; });
    return casePromise;
}

let currentModel = null;
// big channel name: always the whole name. One line, shrinking 28 -> 18 px; still too long ->
// two lines, shrinking 22 -> 13 px (e.g. "San Andreas Fire Department"); only then is the 2nd line cut.
function setLabel(text) {
    const L = el.label;
    L.textContent = text;
    L.classList.remove('two');
    L.style.fontSize = '28px';
    if (!L.clientWidth) return; // radio hidden: measured again when it opens
    const scale = L.getBoundingClientRect().width / L.offsetWidth || 1; // the radio is CSS-scaled
    const box = () => { const r = document.createRange(); r.selectNodeContents(L); return r.getBoundingClientRect(); };
    const width = L.clientWidth * scale - 0.5;
    for (let size = 28; size >= 18; size--) {
        L.style.fontSize = size + 'px';
        if (box().width <= width) return;
    }
    L.classList.add('two');
    for (let size = 22; size >= 13; size--) {
        L.style.fontSize = size + 'px';
        const b = box();
        if (b.width <= width && b.height <= size * 1.08 * 2 * scale + 1) return;
    }
}
const TFT_W = 200; // keep in step with .tft width in style.css
function setModel(name) {
    if (!MODELS[name]) name = 'tx'; // older saves may still say px6 / xg200 / px8
    if (name === currentModel) return;
    currentModel = name;
    const parts = MODELS[name];
    el.radio.classList.remove(...[...el.radio.classList].filter((c) => c.startsWith('model-')));
    el.radio.classList.add('model-' + name, parts.case ? 'model-case' : (parts.photo ? 'model-photo' : 'model-drawn'));
    const housing = $('housing');
    const soft = el.tft.querySelectorAll('.tft-soft > span');
    soft[0].textContent = (parts.soft || ['LIST'])[0];
    soft[soft.length - 1].textContent = (parts.soft || [, 'MENU'])[1];
    if (parts.photo) {
        const [L, T, W, H] = parts.box;
        housing.style.left = L + 'px'; housing.style.top = T + 'px'; housing.style.width = W + 'px'; housing.style.height = H + 'px';
        housing.src = parts.photo;
    } else if (parts.case) {
        housing.style.left = '';
        housing.style.width = CASE.w + 'px'; housing.style.height = CASE.h + 'px'; housing.style.top = CASE.top + 'px';
        housing.src = caseUrl || 'housings/case.webp';
        if (!caseUrl) buildCase().then(() => applyCaseColor()); else applyCaseColor();
    } else {
        housing.style.width = housing.style.height = housing.style.top = '';
        housing.src = `housings/${name}.svg`;
    }
    el.radio.querySelectorAll('[data-part]').forEach((node) => {
        const r = parts[node.dataset.part];
        node.classList.toggle('off', !r);
        if (!r) return;
        node.style.left = `${r[0]}px`; node.style.top = `${r[1]}px`;
        node.style.width = `${r[2]}px`; node.style.height = `${r[3]}px`;
        node.style.borderRadius = `${r[4]}px`;
    });
    // the screen is laid out at TFT_W px wide (or the model's own tftW); scale it into this model's window
    const tw = parts.tftW || TFT_W;
    el.tft.style.width = tw + 'px';
    const sc = parts.screen[2] / tw;
    el.tft.style.transform = `scale(${sc})`;
    delete $('c-label').dataset.fit;
    if (ui && ui.screen) setLabel(el.label.textContent);
    el.tft.style.height = `${parts.screen[3] / sc}px`;
}
setModel('tx');

/* ---------- power-on boot screen ---------- */
const MODEL_NAMES = { tx: 'TX-9', rg: 'RG-4', lc: 'LC-2' };
let bootTimers = [];
let wasPowered = false;
function playBoot() {
    if (cfg.bootSound === false) return;
    try {
        const a = new Audio('sounds/boot.wav');
        a.volume = Math.max(0, Math.min(1, (Number(cfg.clickVolume) || 0.15) * 2));
        a.play().catch(() => {});
    } catch (e) { /* ignore */ }
}
function runBoot() {
    if (cfg.boot === false) return;
    if (!caseUrl) buildCase();
    const box = $('boot'), fill = $('boot-fill'), msg = $('boot-msg');
    bootTimers.forEach(clearTimeout);
    bootTimers = [];
    $('boot-model').textContent = MODEL_NAMES[currentModel] || 'TX-9';
    box.classList.remove('hidden', 'show', 'fade');
    fill.style.width = '0%';
    msg.textContent = '';
    const at = (ms, fn) => bootTimers.push(setTimeout(fn, ms));
    // LED: a quick rainbow sweep while the radio powers up, then back to its normal state
    ui.ledBoot = true;
    if (el.led) { el.led.classList.remove('boot'); void el.led.offsetWidth; }
    renderLed();
    at(1500, () => { ui.ledBoot = false; renderLed(); });
    box.classList.remove('brand', 'brand-out');
    // 1) Blaze Scriptworks flame lights up, 2) CellTowa self test
    syncScreenKeys();
    at(80, () => { box.classList.add('brand'); playBoot(); });
    at(1250, () => box.classList.add('brand-out'));
    at(1500, () => { box.classList.remove('brand', 'brand-out'); box.classList.add('show'); });
    at(1750, () => { fill.style.width = '30%'; msg.textContent = 'Self test'; });
    at(2050, () => { fill.style.width = '62%'; msg.textContent = 'Loading zones'; });
    at(2350, () => { fill.style.width = '88%'; msg.textContent = ui.screen.encrypted ? 'Keys loaded' : 'Affiliating'; });
    at(2600, () => { fill.style.width = '100%'; msg.textContent = 'Ready'; });
    at(2850, () => box.classList.add('fade'));
    at(3100, () => { box.classList.add('hidden'); syncScreenKeys(); });
}
// boot when the radio goes from no channel to a channel (power on)
function checkBoot() {
    const powered = !!(ui.screen && ui.screen.power);
    if (powered && !wasPowered && !ui.layoutMode) runBoot();
    wasPowered = powered;
}

function post(name, data = {}) {
    return fetch(`https://${RES}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data),
    }).catch(() => {});
}

// post and read the reply (NUI callbacks that answer: the tower mini-game)
async function postJson(name, data = {}) {
    try { const r = await post(name, data); return r ? await r.json() : null; } catch (e) { return null; }
}

/* ---------- radio tones (talk permit, busy, low battery, emergency) ---------- */
function tone(kind) {
    const t = cfg.tones || {};
    try {
        const a = new Audio(`sounds/${kind}.wav`);
        const v = Number(t.Volume) || 0.25;
        a.volume = Math.max(0, Math.min(1, kind === 'emergency' ? v * 1.4 : v));
        a.play().catch(() => {});
    } catch (e) { /* ignore */ }
}

/* ---------- signal finder: beeps like a metal detector ---------- */
const finder = { on: false, data: null, timer: null, ctx: null, peak: 0 };
function finderBeep(freq, len) {
    if ((cfg.finder || {}).beeps === false) return;
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    if (!finder.ctx) finder.ctx = new AC();
    const ctx = finder.ctx;
    if (ctx.state === 'suspended') ctx.resume().catch(() => {});
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.type = 'square';
    o.frequency.value = freq;
    const v = (Number((cfg.tones || {}).Volume) || 0.25) * 0.35;
    const t = ctx.currentTime;
    g.gain.setValueAtTime(0, t);
    g.gain.linearRampToValueAtTime(v, t + 0.005);
    g.gain.setValueAtTime(v, t + len - 0.01);
    g.gain.linearRampToValueAtTime(0, t + len);
    o.connect(g).connect(ctx.destination);
    o.start(t);
    o.stop(t + len + 0.02);
}
function finderTick() {
    finder.timer = null;
    if (!finder.on || !finder.data) return;
    const d = finder.data;
    const s = Math.max(0, Math.min(1, Number(d.strength) || 0));
    let wait;
    if (d.jammed) {
        finderBeep(180, 0.18); wait = 1400;              // jammed: low buzz
    } else if (s <= 0) {
        finderBeep(420, 0.05); wait = 1800;              // nothing: slow, low tick
    } else {
        finderBeep(650 + s * 1150, 0.05);                // stronger = higher...
        wait = Math.round(950 - s * 860);                // ...and faster (950 ms down to 90 ms)
        if (s >= 0.97) wait = 70;                        // right on top of it: near solid tone
    }
    $('finder').classList.add('ping');
    $('tf').classList.add('ping');
    setTimeout(() => { $('finder').classList.remove('ping'); $('tf').classList.remove('ping'); }, 60);
    if (TF.locked) { finder.timer = null; return; } // locked: quiet
    finder.timer = setTimeout(finderTick, wait);
}
/* ---------- signal finder GAME on the radio screen (started from the radio) ----------
   Arrow points at the nearest tower (relative to where you look), the blip sits on the radar by distance,
   WARMER / COLDER compares the signal now to a second ago. Face the tower with 4 bars and the lock ring
   fills (2.5 s); let it slip and it drains. Locked: result + best time, then the radio goes away. */
const TF = { on: false, d: null, start: 0, angle: 0, prog: 0, locked: false, hist: [], raf: 0, last: 0 };
const TF_BEST_KEY = 'blaze_radio_finder_best';
const fmtTime = (ms) => { const t = Math.floor(ms / 1000); return Math.floor(t / 60) + ':' + String(t % 60).padStart(2, '0'); };
const wrap180 = (a) => ((a + 540) % 360) - 180;

function tfShow(on) {
    $('tf').classList.toggle('hidden', !on);
    if (on && !TF.on) {
        Object.assign(TF, { on: true, start: performance.now(), prog: 0, locked: false, hist: [], last: performance.now() });
        $('tf-done').classList.add('hidden');
        $('tf').classList.remove('locked');
        TF.raf = requestAnimationFrame(tfFrame);
    }
    if (!on) { TF.on = false; TF.d = null; cancelAnimationFrame(TF.raf); }
    el.radio.classList.toggle('finder-game', on);
}

function renderRadioFinder(d) {
    tfShow(true);
    TF.d = d;
    const s = Math.max(0, Math.min(1, Number(d.strength) || 0));
    const now = performance.now();
    TF.hist.push({ t: now, s });
    while (TF.hist.length && now - TF.hist[0].t > 1200) TF.hist.shift();
    const box = $('tf');
    box.classList.toggle('jammed', !!d.jammed);
    box.classList.toggle('weak', !d.jammed && (d.bars || 0) <= 2);
    box.classList.toggle('strong', !d.jammed && (d.bars || 0) >= 4);
    $('tf-bars').className = 'bars tf-bars b' + (d.jammed ? 0 : (d.bars || 0));
    $('tf-pct').textContent = d.jammed ? '--' : Math.round(s * 100) + '%';
    $('tf-fill').style.width = (d.jammed ? 0 : Math.round(s * 100)) + '%';
    if (d.target && !d.jammed) {
        $('tf-dist').textContent = d.dist >= 1000 ? (d.dist / 1000).toFixed(1) + ' km' : d.dist + ' m';
        $('tf-target').textContent = d.target + ' · ' + d.compass;
        // blip: nearer the middle the closer you are
        const r = 18 + 54 * Math.min(1, (Number(d.dist) || 0) / 1500);
        $('tf-blip').setAttribute('cy', 80 - r);
        $('tf-blip-ping').setAttribute('cy', 80 - r);
    } else {
        $('tf-dist').textContent = '--';
        $('tf-target').textContent = d.jammed ? 'Jammer nearby' : 'No towers';
    }
    // trend: compare with a second ago
    let trend = 'SEARCHING', cls = '';
    if (d.jammed) { trend = 'JAMMED'; cls = 'cold'; }
    else if (TF.hist.length > 3) {
        const diff = s - TF.hist[0].s;
        if ((d.bars || 0) >= 4) { trend = 'HOT'; cls = 'hot'; }
        else if (diff > 0.01) { trend = 'WARMER ▲'; cls = 'warm'; }
        else if (diff < -0.01) { trend = 'COLDER ▼'; cls = 'cold'; }
        else { trend = 'STEADY'; cls = ''; }
    }
    const tr = $('tf-trend');
    tr.textContent = trend;
    tr.className = 'tf-trend ' + cls;
    if (!finder.timer) finderTick();
}

function tfFrame(now) {
    if (!TF.on) return;
    const dt = Math.min(100, now - TF.last);
    TF.last = now;
    const d = TF.d;
    if (!TF.locked) $('tf-time').textContent = fmtTime(now - TF.start);
    if (d && d.target && !d.jammed) {
        // ease the arrow along the shortest way round
        TF.angle += wrap180((Number(d.arrow) || 0) - TF.angle) * Math.min(1, dt / 120);
        $('tf-arrow').setAttribute('transform', 'rotate(' + TF.angle.toFixed(1) + ' 80 80)');
        $('tf-blip-g').setAttribute('transform', 'rotate(' + TF.angle.toFixed(1) + ' 80 80)');
        // lock-on: 4 bars and facing the tower (within 25 degrees)
        if (!TF.locked) {
            const facing = Math.abs(wrap180(Number(d.arrow) || 0)) <= 25;
            const ok = (d.bars || 0) >= 4 && facing;
            TF.prog = Math.max(0, Math.min(1, TF.prog + (ok ? dt / 2500 : -dt / 1500)));
            $('tf').classList.toggle('locking', ok);
            $('tf-hint').textContent = ok ? 'Hold steady...' : ((d.bars || 0) >= 4 ? 'Turn to face the tower' : 'Follow the arrow: get 4 bars');
            if (TF.prog >= 1) tfLocked(now);
        }
    }
    $('tf-lock').style.strokeDashoffset = String(100 - TF.prog * 100);
    TF.raf = requestAnimationFrame(tfFrame);
}

function tfLocked(now) {
    TF.locked = true;
    const ms = Math.round(now - TF.start);
    let best = null;
    try { best = Number(localStorage.getItem(TF_BEST_KEY)) || null; } catch (e) { /* ignore */ }
    const isBest = !best || ms < best;
    if (isBest) { try { localStorage.setItem(TF_BEST_KEY, String(ms)); } catch (e) { /* ignore */ } best = ms; }
    $('tf').classList.add('locked');
    $('tf').classList.remove('locking');
    $('tf-done-time').textContent = fmtTime(ms);
    $('tf-done-best').textContent = isBest ? 'NEW BEST!' : 'Best ' + fmtTime(best);
    $('tf-done').classList.remove('hidden');
    [880, 1320, 1760].forEach((f, i) => setTimeout(() => finderBeep(f, 0.09), i * 110));
    post('finderLocked', { ms, best: isBest });
}

function renderFinder(d) {
    if (d && d.on && d.view === 'radio') { $('finder').classList.add('hidden'); finder.on = true; finder.data = d; return renderRadioFinder(d); }
    if (TF.on) tfShow(false);
    const box = $('finder');
    if (!d || !d.on) {
        finder.on = false; finder.data = null; finder.peak = 0;
        if (finder.timer) { clearTimeout(finder.timer); finder.timer = null; }
        box.classList.add('hidden');
        return;
    }
    const first = !finder.on;
    finder.on = true; finder.data = d;
    const s = Math.max(0, Math.min(1, Number(d.strength) || 0));
    const pct = Math.round(s * 100);
    finder.peak = Math.max(finder.peak, pct);
    box.classList.remove('hidden');
    box.classList.toggle('jammed', !!d.jammed);
    box.classList.toggle('none', !d.jammed && s <= 0);
    box.classList.toggle('weak', !d.jammed && s > 0 && (d.bars || 0) <= 2);
    $('f-bars').className = 'bars f-bars b' + (d.jammed ? 0 : (d.bars || 0));
    $('f-pct').textContent = d.jammed ? '--' : pct + '%';
    $('f-fill').style.width = (d.jammed ? 0 : pct) + '%';
    $('f-peak').style.left = 'calc(' + finder.peak + '% - 1px)';
    let info;
    if (d.jammed) info = 'JAMMED · move away from the jammer';
    else if (d.target) {
        const dist = d.dist >= 1000 ? (d.dist / 1000).toFixed(1) + ' km' : d.dist + ' m';
        info = (d.linked ? '' : 'Nearest: ') + d.target + ' · ' + dist + ' ' + d.compass + (d.fringe ? ' · interference' : '');
    } else info = 'No towers';
    $('f-info').textContent = info;
    $('f-arrow').style.transform = 'rotate(' + (Number(d.arrow) || 0) + 'deg)';
    if (first) finderTick();
}

/* ---------- battery on the status bar ---------- */
function renderBattery() {
    const b = ui.battery;
    const pct = $('st-batt-pct'), fill = $('st-batt-fill'), chg = $('st-batt-chg');
    pct.classList.toggle('hidden', !b.enabled);
    chg.classList.toggle('hidden', !(b.enabled && b.charging));
    if (!b.enabled) { fill.setAttribute('width', '12'); fill.setAttribute('fill', '#7fe0b0'); return; }
    const lvl = Math.max(0, Math.min(100, Number(b.level) || 0));
    pct.textContent = `${lvl}%`;
    pct.classList.toggle('low', lvl <= 15 && lvl > 5);
    pct.classList.toggle('crit', lvl <= 5);
    fill.setAttribute('width', String(Math.max(0.5, 12 * lvl / 100)));
    fill.setAttribute('fill', b.charging ? '#6fc3ff' : lvl <= 5 ? '#ef5a5a' : lvl <= 15 ? '#f1c25b' : '#7fe0b0');
}

let emergencyTimer = null;
function showEmergency(data) {
    ui.emergency = { text: data.text || 'Emergency', tag: data.tag || 'EMER', channel: data.channel, until: Date.now() + (Number(data.duration) || 60) * 1000 };
    if (data.tone !== false) tone('emergency');
    clearTimeout(emergencyTimer);
    emergencyTimer = setTimeout(() => { ui.emergency = null; renderRx(); }, (Number(data.duration) || 60) * 1000 + 50);
    renderRx();
}


/* ---------------- Tower sabotage: panel bypass mini-game (server checks every answer) ---------------- */
const BP = { on: false, stage: 0, len: 4, entry: '', busy: false, ends: 0, total: 1, timer: 0, grid: null, rots: [], escAt: 0, over: false };
const BP_BASE = [0, 5, 3, 7]; // tile types: 1 straight, 2 corner, 3 tee (bits N1 E2 S4 W8)
const bpRot = (m, r) => { r = ((r % 4) + 4) % 4; return ((m << r) | (m >> (4 - r))) & 15; };
const BP_DIRS = [[1, -1, 0, 4], [2, 0, 1, 8], [4, 1, 0, 1], [8, 0, -1, 2]];

function bpMsg(text, kind) { const m = $('bp-msg'); m.textContent = text || ''; m.className = 'bp-msg' + (kind ? ' ' + kind : ''); }
function bpShake() { const p = document.querySelector('.bp-panel'); p.classList.remove('shake'); void p.offsetWidth; p.classList.add('shake'); }
function bpTimer(seconds) {
    BP.total = seconds; BP.ends = Date.now() + seconds * 1000;
    clearInterval(BP.timer);
    const tick = () => {
        const left = Math.max(0, BP.ends - Date.now());
        $('bp-time-bar').style.width = (left / (BP.total * 1000) * 100) + '%';
        const sec = Math.ceil(left / 1000);
        $('bp-time').textContent = Math.floor(sec / 60) + ':' + String(sec % 60).padStart(2, '0');
        $('bp-time-bar').parentElement.classList.toggle('low', left < 10000);
        if (left <= 0 && !BP.over) bpFinish('timeout', 'Out of time. Tamper alarm!', 'bad');
    };
    tick(); BP.timer = setInterval(tick, 250);
}
function bpFinish(result, text, kind) {
    if (BP.over) return;
    BP.over = true; clearInterval(BP.timer);
    bpMsg(text, kind);
    if (kind === 'bad') { bpShake(); tone('lowbatt'); }
    setTimeout(() => post('bypassEnd', { result }), result === 'abort' ? 50 : 1400);
}

function bypassOpen(d) {
    Object.assign(BP, { on: true, stage: 1, len: d.length || 4, entry: '', busy: false, grid: null, over: false, escAt: 0 });
    $('bp-site').textContent = d.label || 'Radio tower';
    $('bp-s1').className = 'on'; $('bp-s2').className = '';
    $('bp-code').classList.remove('hidden'); $('bp-route').classList.add('hidden');
    $('bp-log').innerHTML = '<div class="empty">No attempts yet. Every guess tells you something.</div>';
    $('bp-left').textContent = (d.tries || 7) + ' left';
    const pad = $('bp-pad');
    pad.innerHTML = [1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => '<button data-d="' + n + '">' + n + '</button>').join('')
        + '<button class="wide" data-d="clr">CLEAR</button><button data-d="0">0</button><button class="wide go" data-d="ok">ENTER</button>';
    bpSlots(); bpMsg('');
    $('bypass').classList.remove('hidden');
    bpTimer(d.time || 90);
}
function bypassClose() { BP.on = false; clearInterval(BP.timer); $('bypass').classList.add('hidden'); }

function bpSlots() {
    let h = '';
    for (let i = 0; i < BP.len; i++) h += '<div class="' + (i === BP.entry.length ? 'cur' : '') + '">' + (BP.entry[i] ?? '') + '</div>';
    $('bp-slots').innerHTML = h;
    document.querySelectorAll('#bp-pad [data-d]').forEach((b) => b.classList.toggle('used', /\d/.test(b.dataset.d) && BP.entry.includes(b.dataset.d)));
}
function bpKey(k) {
    if (!BP.on || BP.over || BP.stage !== 1 || BP.busy) return;
    const btn = document.querySelector('#bp-pad [data-d="' + k + '"]');
    if (btn) { btn.classList.add('press'); setTimeout(() => btn.classList.remove('press'), 90); }
    click();
    if (k === 'clr') BP.entry = '';
    else if (k === 'back') BP.entry = BP.entry.slice(0, -1);
    else if (k === 'ok') return bpGuess();
    else if (BP.entry.length < BP.len) {
        if (BP.entry.includes(k)) { bpMsg('Every digit is different.', 'bad'); return; }
        BP.entry += k;
    }
    bpMsg(''); bpSlots();
}
async function bpGuess() {
    if (BP.entry.length !== BP.len) { bpMsg('Enter ' + BP.len + ' digits.', 'bad'); return; }
    const guess = BP.entry;
    BP.busy = true;
    const r = await postJson('bypassGuess', { guess });
    BP.busy = false;
    if (!BP.on || BP.over) return;
    if (!r || r.invalid || r === 'ok') { bpMsg('The panel did not take that.', 'bad'); return; }
    const log = $('bp-log');
    if (log.querySelector('.empty')) log.innerHTML = '';
    const pegs = '<b class="pg x">●</b>'.repeat(r.exact || 0) + '<b class="pg n">○</b>'.repeat(r.near || 0);
    log.insertAdjacentHTML('afterbegin', '<div class="row"><span class="g">' + guess + '</span><span class="fb">' + (pegs || '<span class="none">NO MATCH</span>') + '</span></div>');
    $('bp-left').textContent = (r.left ?? 0) + ' left';
    BP.entry = ''; bpSlots();
    if (r.solved && r.grid) { tone('tpt'); bpMsg('ACCESS GRANTED', 'good'); setTimeout(() => bpRouteStart(r.grid), 700); return; }
    if (r.failed) return bpFinish('locked', (r.reason === 'timeout' ? 'Out of time.' : 'Locked out.') + (r.code ? ' Code was ' + r.code + '.' : '') + ' Tamper alarm!', 'bad');
    bpMsg(r.exact || r.near ? '' : 'None of those digits.', '');
}

function bpRouteStart(g) {
    BP.stage = 2; BP.grid = g; BP.rots = g.rots.slice(); BP.busy = false;
    $('bp-s1').className = 'done'; $('bp-s2').className = 'on';
    $('bp-code').classList.add('hidden'); $('bp-route').classList.remove('hidden');
    bpMsg('');
    const n = g.n, size = 330 / n, svg = $('bp-grid');
    svg.setAttribute('viewBox', '0 0 330 330');
    let h = '';
    for (let i = 0; i < n * n; i++) {
        const x = (i % n) * size, y = Math.floor(i / n) * size, m = BP_BASE[g.types[i]], c = size / 2;
        const arm = (bit, ex, ey) => (m & bit) ? '<line class="w" x1="' + c + '" y1="' + c + '" x2="' + ex + '" y2="' + ey + '"/>' : '';
        h += '<g class="cell" data-i="' + i + '" transform="translate(' + x + ' ' + y + ')"><rect x="1.5" y="1.5" width="' + (size - 3) + '" height="' + (size - 3) + '" rx="5"/>'
            + '<g class="spin" style="transform-origin:' + c + 'px ' + c + 'px">' + arm(1, c, 0) + arm(2, size, c) + arm(4, c, size) + arm(8, 0, c)
            + '<circle class="hub" cx="' + c + '" cy="' + c + '" r="6"/></g></g>';
    }
    svg.innerHTML = h;
    const top = (r) => 'calc(50% - 165px + ' + ((r - 1) * size + size / 2 - 7) + 'px)';
    $('bp-feed').style.cssText = 'right:calc(50% + 172px);top:' + top(g.feed);
    $('bp-load').style.cssText = 'left:calc(50% + 172px);top:' + top(g.load);
    svg.classList.remove('done');
    bpPaint();
    bpTimer(g.time || 45);
}
function bpPower() {
    const g = BP.grid, n = g.n, mask = (i) => bpRot(BP_BASE[g.types[i]], BP.rots[i]);
    const live = new Set(); let done = false;
    const start = (g.feed - 1) * n;
    if (!(mask(start) & 8)) return { live, done };
    const stack = [start]; live.add(start);
    while (stack.length) {
        const i = stack.pop(), r = Math.floor(i / n), c = i % n, m = mask(i);
        if (r === g.load - 1 && c === n - 1 && (m & 2)) done = true;
        for (const [bit, dr, dc, opp] of BP_DIRS) {
            const nr = r + dr, nc = c + dc, j = nr * n + nc;
            if ((m & bit) && nr >= 0 && nr < n && nc >= 0 && nc < n && !live.has(j) && (mask(j) & opp)) { live.add(j); stack.push(j); }
        }
    }
    return { live, done };
}
function bpPaint() {
    const { live, done } = bpPower();
    document.querySelectorAll('#bp-grid .cell').forEach((cell) => {
        const i = Number(cell.dataset.i);
        cell.classList.toggle('live', live.has(i));
        cell.querySelector('.spin').style.transform = 'rotate(' + (BP.rots[i] * 90) + 'deg)';
    });
    return done;
}
async function bpTurn(i, dir) {
    if (!BP.on || BP.over || BP.stage !== 2 || BP.busy) return;
    BP.rots[i] = BP.rots[i] + dir; // keep counting (smooth spin); the server takes it mod 4
    click();
    if (!bpPaint()) return;
    BP.busy = true;
    const r = await postJson('bypassRoute', { rots: BP.rots.map((v) => ((v % 4) + 4) % 4) });
    BP.busy = false;
    if (r && r.ok) { $('bp-grid').classList.add('done'); $('bp-s2').className = 'done'; tone('tpt'); bpFinish('solved', 'FEED REROUTED. The tower is yours.', 'good'); }
    else bpMsg('The controller rejected it.', 'bad');
}
$('bp-pad').addEventListener('click', (e) => { const b = e.target.closest('[data-d]'); if (b) bpKey(b.dataset.d); });
$('bp-grid').addEventListener('click', (e) => { const c = e.target.closest('.cell'); if (c) bpTurn(Number(c.dataset.i), 1); });
$('bp-grid').addEventListener('contextmenu', (e) => { e.preventDefault(); const c = e.target.closest('.cell'); if (c) bpTurn(Number(c.dataset.i), -1); });
window.addEventListener('keydown', (e) => {
    if (!BP.on) return;
    e.stopImmediatePropagation(); e.preventDefault();
    if (e.key === 'Escape') {
        if (BP.over) return;
        if (Date.now() - BP.escAt < 2500) return bpFinish('abort', 'Backing off...', '');
        BP.escAt = Date.now(); bpMsg('Press Esc again to back off (lockout, no alarm).', 'bad'); return;
    }
    if (BP.stage !== 1) return;
    if (/^[0-9]$/.test(e.key)) bpKey(e.key);
    else if (e.key === 'Backspace') bpKey('back');
    else if (e.key === 'Enter') bpKey('ok');
    else if (e.key === 'Delete') bpKey('clr');
}, true);

/* ---------- click sound ---------- */
const clickSrc = 'sounds/click.wav';
function click() {
    try {
        const a = new Audio(clickSrc);
        a.volume = Math.max(0, Math.min(1, cfg.clickVolume));
        a.play().catch(() => {});
    } catch (e) { /* ignore */ }
}

/* ---------- helpers ---------- */
function esc(s) {
    return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function padChannel(ch) {
    if (!ch) return '--';
    return /^\d$/.test(ch) ? '0' + ch : ch;
}

function memberById(id) {
    return ui.hud.members.find((m) => m.id === id);
}

/* ---------- color screen ---------- */
function renderScreen() {
    setModel(CASE_MODEL[display.case] || 'tx');
    const s = ui.screen;
    const on = !!s.power || ui.entry !== null || !!s.batteryDead;
    el.tft.classList.toggle('off', !on);
    el.tft.classList.toggle('pending', !!s.pending);
    // Classic style: zone on top, the channel number big, the name under it
    el.zone.textContent = s.power ? `ZONE · ${(s.zone || 'CELLTOWA').toUpperCase()}${s.preset ? ` · P${s.preset}` : ''}` : 'NO CHANNEL';
    el.num.textContent = s.power ? padChannel(s.channel) : '--';
    renderFavStar();
    setLabel(s.power ? (s.label || `Channel ${s.channel}`).toUpperCase() : (s.batteryDead ? 'NO POWER' : 'STANDBY'));
    el.unit.textContent = [s.unit, s.name].filter(Boolean).join(' · ');
    el.right.textContent = `${s.power && s.encrypted ? 'ENC · ' : ''}VOL ${s.volume}`;
    el.right.style.color = s.power && s.encrypted ? '#7fe0b0' : '#b8c6d4';
    el.stKey.classList.toggle('hidden', !(s.power && s.encrypted));
    renderRx();
    renderCards();
}

/* LED: one status light, most important state wins
   red = you transmit · flashing red/orange = emergency · green = someone talks on your channel
   blinking green = someone talks on a scanned channel · amber breathing = charging · green (dim) = charged
   fast red blink = critical battery · amber blink = low battery · slow green blink = on, idle · dark = off */
const LED_STATES = ['boot', 'tx', 'rx', 'scan', 'emer', 'charging', 'charged', 'critical', 'low', 'idle'];
function ledState() {
    const s = ui.screen, b = ui.battery || {}, selfId = ui.hud.selfId;
    if (ui.ledBoot) return 'boot'; // power-on: one rainbow sweep
    if (!s.power || s.batteryDead) return '';
    const live = !ui.signal.cutOff;
    if (live && ui.talking.has(selfId)) return 'tx';
    if (ui.emergency && Date.now() < ui.emergency.until) return 'emer';
    if (live && [...ui.talking].some((id) => id !== selfId)) return 'rx';
    if (live && ui.scanTalkers.size) return 'scan';
    if (b.enabled) {
        const lv = Number(b.level), th = cfg.battery || {};
        if (b.charging) return lv >= 100 ? 'charged' : 'charging';
        if (lv <= (th.critical ?? 5)) return 'critical';
        if (lv <= (th.low ?? 15)) return 'low';
    }
    return 'idle'; // on and nothing going on: slow green blink
}
function renderLed() {
    const mode = ledState();
    for (const k of LED_STATES) el.led.classList.toggle(k, k === mode);
    // power ring: same state as the LED (colour / blink), and the lit part of the ring is the battery left
    const ring = $('pwr-led');
    if (ring) {
        for (const k of LED_STATES) ring.classList.toggle(k, k === mode);
        const b = ui.battery || {};
        const pct = b.enabled === false || b.level == null ? 100 : Math.max(0, Math.min(100, Number(b.level)));
        ring.style.setProperty('--batt', mode === 'boot' ? '100' : String(pct));
    }
}

function setBanner(kind, tag, text) {
    el.banner.className = 't-banner' + (kind ? ' ' + kind : '');
    el.bannerTag.textContent = tag;
    el.bannerTag.classList.toggle('hidden', !tag);
    el.bannerText.textContent = text;
    ui.bannerState = { kind, tag, text };
    renderCards();
}

/* ---------- "Cards" screen style: the same information as stacked cards ---------- */
function fitBox(node, max, min, lines) {
    node.classList.remove('two');
    node.style.fontSize = max + 'px';
    if (!node.clientWidth) return;
    for (let f = max; f > min && node.scrollWidth > node.clientWidth + 0.5; f -= 1) node.style.fontSize = (f - 1) + 'px';
    if (lines > 1 && node.scrollWidth > node.clientWidth + 0.5) {
        node.classList.add('two');
        for (let f = Math.min(max, 17); f > 10 && node.scrollHeight > node.clientHeight + 0.5; f -= 1) node.style.fontSize = (f - 1) + 'px';
    }
}
function renderCards() {
    if (!el.tft || !el.tft.classList.contains('cards')) return;
    const s = ui.screen || {};
    $('c-unit').textContent = [s.unit, s.name].filter(Boolean).join(' · ') || 'No callsign';
    $('c-vol').textContent = 'VOL ' + (s.volume ?? '-');
    $('c-chnum').textContent = s.power ? 'CH ' + s.channel : 'OFF';
    $('c-preset').textContent = s.power && s.preset ? 'P' + s.preset : '';
    $('c-zone').textContent = s.power ? `${(s.zone || 'CellTowa')} zone` : (s.batteryDead ? 'Battery dead' : 'Standby');
    const lab = $('c-label');
    const labText = s.power ? (s.label || 'Channel ' + s.channel) : (s.batteryDead ? 'No power' : 'Radio off');
    if (lab.textContent !== labText || !lab.dataset.fit) { // measuring forces a layout: only when the name changes
        lab.textContent = labText;
        fitBox(lab, 22, 15, 2);
        if (lab.clientWidth) lab.dataset.fit = '1';
    }
    const fav = $('c-fav');
    fav.classList.toggle('hidden', !s.power); fav.classList.toggle('on', !!s.fav); fav.textContent = s.fav ? '★' : '☆';
    $('c-lock').classList.toggle('hidden', !(s.power && s.encrypted));
    const b = ui.bannerState || { kind: '', tag: '', text: '' };
    $('c-chan').className = 'c-card c-chan' + (b.kind ? ' k-' + b.kind : '');
    $('c-rx-tag').textContent = b.tag || '';
    $('c-rx-tag').classList.toggle('hidden', !b.tag);
    $('c-rx-text').textContent = b.text || '';
}
// the clock in the status bar (Cards style)
function tickClock() {
    if (!ui.open && !el.radio.classList.contains('open')) return; // put away: skip
    const c = $('st-clock');
    if (c) { const d = new Date(); c.textContent = `${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`; }
}
tickClock(); setInterval(tickClock, 15000);
$('c-fav').addEventListener('click', (e) => { e.stopPropagation(); if (!ui.screen.power) return; click(); toggleFav(ui.screen.channel); renderCards(); });
document.querySelectorAll('.c-quick [data-quick]').forEach((q) => q.addEventListener('click', (e) => {
    e.stopPropagation();
    click();
    switch (q.dataset.quick) {
        case 'mode': setDisplay({ mode: display.mode === 'light' ? 'dark' : 'light' }); break;
        case 'bright': setDisplay({ brightness: display.brightness <= 1 ? 5 : display.brightness - 1 }); flashBanner('DISP', 'Brightness ' + '▮'.repeat(display.brightness) + '▯'.repeat(5 - display.brightness)); break;
        case 'settings': openMenu(); showView('display'); break;
    }
}));

/* ---------- case colour: black, or lime (fire / EMS). The frame around the screen is tinted;
   the top bezel, antenna, knobs, side buttons and battery stay black. ---------- */
const caseTints = {}; // colour -> data URL
const TINTS = { lime: [184, 228, 34] };
function tintCase(color) {
    if (caseTints[color]) return Promise.resolve(caseTints[color]);
    return buildCase().then((url) => loadImg(url)).then((img) => {
        const c = document.createElement('canvas');
        c.width = img.naturalWidth; c.height = img.naturalHeight;
        const g = c.getContext('2d');
        g.drawImage(img, 0, 0);
        const d = g.getImageData(0, 0, c.width, c.height), p = d.data, W = c.width;
        const [tr, tg, tb] = TINTS[color];
        const Y0 = 428, Y1 = 986, FADE = 5; // frame rows (case.webp pixels)
        for (let y = Y0 - FADE; y < Y1 + FADE; y++) {
            const edge = Math.min(1, (y - (Y0 - FADE)) / (FADE * 2), ((Y1 + FADE) - y) / (FADE * 2));
            for (let x = 0; x < W; x++) {
                // keep the side buttons black (PTT + lower key on the left, keys on the right)
                if ((x < 47 && y > 515 && y < 885) || (x > 396 && y > 625 && y < 775)) continue;
                const i = (y * W + x) * 4;
                if (p[i + 3] < 8) continue;
                const L = (p[i] * 0.3 + p[i + 1] * 0.59 + p[i + 2] * 0.11);
                const k = Math.min(1.3, 0.22 + L / 88); // keep the shading of the photo
                const a = Math.max(0, edge);
                p[i] = p[i] * (1 - a) + Math.min(255, tr * k) * a;
                p[i + 1] = p[i + 1] * (1 - a) + Math.min(255, tg * k) * a;
                p[i + 2] = p[i + 2] * (1 - a) + Math.min(255, tb * k) * a;
            }
        }
        g.putImageData(d, 0, 0);
        return (caseTints[color] = c.toDataURL('image/png'));
    });
}
function applyCaseColor() {
    setModel(CASE_MODEL[display.case] || 'tx');
    if (currentModel !== 'tx') return;
    const housing = $('housing');
    if (!housing || !caseUrl) return;
    const want = display.case;
    if (want === 'black' || !TINTS[want]) { housing.src = caseUrl; return; }
    tintCase(want).then((url) => { if (display.case === want) housing.src = url; }).catch(() => {});
}

function renderRx() {
    renderLed();
    const n = ui.hud.members.length;
    const fixedMid = MODELS[currentModel] && MODELS[currentModel].softMid; // a model with a middle soft key shows its name
    el.softMid.textContent = fixedMid || (ui.screen.power && n ? `${n} on channel` : '');
    if (ui.entry !== null) { setBanner('entry', 'GO TO', `CH ${ui.entry}_`); return; }
    if (ui.flash) { setBanner('entry', ui.flash.tag, ui.flash.text); return; }
    if (ui.screen.batteryDead) { setBanner('err', '!', 'BATTERY DEAD · SWAP OR CHARGE'); return; }
    if (ui.emergency && Date.now() < ui.emergency.until) { setBanner('emer', ui.emergency.tag, ui.emergency.text); return; }
    if (!ui.screen.power) { setBanner('', '', 'Type a channel or press ▲'); return; }
    if (ui.signal.cutOff) { setBanner('err', '!', ui.signal.jammed ? 'JAMMED' : 'NO SIGNAL'); return; }
    const selfId = ui.hud.selfId;
    if (ui.talking.has(selfId)) {
        const me = memberById(selfId);
        setBanner('tx', 'TX', me ? `${me.callsign || me.name} (you)` : 'Transmitting');
        return;
    }
    for (let i = ui.talkOrder.length - 1; i >= 0; i--) {
        const id = ui.talkOrder[i];
        if (id === selfId || !ui.talking.has(id)) continue;
        const m = memberById(id);
        if (m) {
            const weak = (ui.staticLevels.get(id) || 0) > 0;
            setBanner(weak ? 'weak' : 'rx', 'RX', m.callsign ? `${m.callsign} · ${m.name}` : m.name);
            return;
        }
    }
    if (ui.scanTalkers.size) {
        const t = [...ui.scanTalkers.values()].pop();
        const who = t.callsign ? `${t.callsign} · ${t.name || ''}` : (t.name || 'Unknown');
        setBanner('scan', `CH ${t.channel}`, `${who} (${t.label})`);
        return;
    }
    setBanner('', '', ui.scan.on && ui.scan.channels.length ? `Scanning CH ${ui.scan.channels.join(', ')}` : 'Monitoring');
}

/* ---------- HUD ---------- */
const SAMPLE_HUD = {
    visible: true, listVisible: true, channel: '1', label: 'Sample channel', encrypted: true, selfId: -1, maxRows: 10,
    members: [{ id: -2, name: 'Jordan Reyes', callsign: 'M-14' }, { id: -3, name: 'Alex Kim', callsign: 'E-7' }, { id: -1, name: 'You', callsign: '' }],
};

/* ---------- touch screen: who's on the channel (talkers first, lit green) ---------- */
const tMlist = $('t-mlist'), tMcount = $('t-mcount');
function renderTouchMembers() {
    const h = ui.hud;
    const members = Array.isArray(h.members) ? h.members : [];
    tMcount.textContent = h.channel ? String(members.length) : '';
    if (!h.channel) { tMlist.innerHTML = '<li class="t-empty">Not on a channel</li>'; return; }
    if (!members.length) { tMlist.innerHTML = '<li class="t-empty">Nobody else yet</li>'; return; }
    // talkers first, you last; everyone is listed and the list scrolls (wheel or scrollbar), a row at a time
    const rows = [...members].sort((a, b) => (ui.talking.has(b.id) - ui.talking.has(a.id)) || ((a.id === h.selfId) - (b.id === h.selfId)));
    const keep = tMlist.scrollTop; // a talker changing doesn't throw you back to the top
    tMlist.innerHTML = rows.map((m) => {
        const self = m.id === h.selfId;
        return `<li class="t-m${ui.talking.has(m.id) ? ' talking' : ''}${self ? ' self' : ''}"><span class="dot"></span><span class="t-mn">${self ? 'You' : esc(m.name)}</span><span class="t-mc">${esc(m.callsign)}</span></li>`;
    }).join('');
    tMlist.scrollTop = keep;
    updateListFade();
}

// "more below / above" shading on the member list
function updateListFade() {
    const box = tMlist.parentElement;
    box.classList.toggle('more-below', tMlist.scrollTop + tMlist.clientHeight < tMlist.scrollHeight - 2);
    box.classList.toggle('more-above', tMlist.scrollTop > 2);
}

function renderHud() {
    renderTouchMembers();
    const h = ui.layoutMode && !(ui.hud.visible && ui.hud.members.length) ? SAMPLE_HUD : ui.hud;
    el.hud.classList.toggle('hidden', !h.visible);
    el.listKey.classList.remove('on'); // no always-on green bar under LIST: the list itself shows it is on
    renderHudInfo(); // keep the Radio list editor in step
    if (!h.visible) return;

    const count = h.members.length;
    el.hudCh.textContent = `CH ${h.channel}`;
    el.hudLabel.textContent = h.label;
    el.hudLock.classList.toggle('hidden', !h.encrypted);
    el.hudStatus.textContent = `${h.encrypted ? 'Encrypted' : 'Open'} · ${count} member${count === 1 ? '' : 's'}`;

    el.hudList.classList.toggle('hidden', !h.listVisible || count === 0);
    if (!h.listVisible) return;

    const others = h.members.filter((m) => m.id !== h.selfId);
    const self = h.members.find((m) => m.id === h.selfId);
    const max = Math.max(1, display.rows || h.maxRows || 10); // MENU > Radio list > More / Fewer rows

    let rows;
    if (count <= max) {
        rows = self ? [...others, self] : others;
    } else {
        rows = self ? [...others.slice(0, max - 1), self] : others.slice(0, max);
    }
    const hidden = count - rows.length;

    let html = '';
    for (const m of rows) {
        const isSelf = m.id === h.selfId;
        const talking = ui.talking.has(m.id);
        html += `<li class="hud-row${isSelf ? ' self' : ''}${talking ? ' talking' : ''}" data-id="${m.id}">`
            + '<span class="dot"></span>'
            + `<span class="hud-name">${isSelf ? 'You' : esc(m.name)}</span>`
            + `<span class="hud-cs">${esc(m.callsign)}</span>`
            + '</li>';
    }
    if (hidden > 0) html += `<li class="hud-more">+${hidden} more</li>`;
    el.hudList.innerHTML = html;
}

function setTalking(id, talking, staticLevel = 0) {
    if (talking) ui.staticLevels.set(id, staticLevel); else ui.staticLevels.delete(id);
    if (talking) {
        ui.talking.add(id);
        ui.talkOrder = ui.talkOrder.filter((x) => x !== id);
        ui.talkOrder.push(id);
    } else {
        ui.talking.delete(id);
        ui.talkOrder = ui.talkOrder.filter((x) => x !== id);
    }
    const row = el.hudList.querySelector(`.hud-row[data-id="${id}"]`);
    if (row) row.classList.toggle('talking', talking);
    renderTouchMembers();
    renderRx();
    updateStatic();
}

/* ---------- signal ---------- */
function setBars(node, bars) {
    node.classList.remove('b0', 'b1', 'b2', 'b3', 'b4');
    node.classList.add('b' + Math.max(0, Math.min(4, bars | 0)));
}

function renderSignal() {
    const g = ui.signal;
    setBars(el.stBars, g.bars);
    setBars(el.hudBars, g.bars);
    el.hudBars.classList.toggle('hidden', !g.enabled);
    el.stBars.classList.toggle('hidden', !g.enabled);
    const nosvc = g.enabled && g.bars === 0;
    el.tft.classList.toggle('nosvc', nosvc);
    el.tft.classList.toggle('weak', g.enabled && g.bars > 0 && g.bars <= 2);
    el.stTower.textContent = !g.enabled ? 'CELLTOWA' : g.jammed ? 'JAMMED' : nosvc ? 'NO SERVICE' : (g.tower || 'CELLTOWA');
}

/* Radio static: band-passed noise, choppy on 1 bar. Made in WebAudio, no sound file. */
const fx = { ctx: null, gain: null, chop: null, chopTimer: null };

function ensureStatic() {
    if (fx.ctx) return true;
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return false;
    const ctx = new AC();
    const len = ctx.sampleRate * 2;
    const buf = ctx.createBuffer(1, len, ctx.sampleRate);
    const d = buf.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    const src = ctx.createBufferSource();
    src.buffer = buf;
    src.loop = true;
    const band = ctx.createBiquadFilter();
    band.type = 'bandpass';
    band.frequency.value = 1700;
    band.Q.value = 0.8;
    const chop = ctx.createGain();
    const gain = ctx.createGain();
    gain.gain.value = 0;
    src.connect(band).connect(chop).connect(gain).connect(ctx.destination);
    src.start();
    Object.assign(fx, { ctx, gain, chop });
    return true;
}

function updateStatic() {
    let level = 0;
    if (!ui.signal.cutOff) {
        for (const [id, lvl] of ui.staticLevels) {
            if (id !== ui.hud.selfId && ui.talking.has(id)) level = Math.max(level, lvl);
        }
        for (const t of ui.scanTalkers.values()) level = Math.max(level, Number(t.static) || 0);
    }
    const vol = level * cfg.staticVolume * ((ui.screen.volume ?? 7) / 10);
    if (vol <= 0 && !fx.ctx) return;
    if (!ensureStatic()) return;
    if (fx.ctx.state === 'suspended') fx.ctx.resume().catch(() => {});
    fx.gain.gain.setTargetAtTime(vol, fx.ctx.currentTime, 0.04);

    const choppy = level >= 0.9;
    if (choppy && !fx.chopTimer) {
        fx.chopTimer = setInterval(() => {
            const g = Math.random() < 0.35 ? 0.1 : 0.6 + Math.random() * 0.4;
            fx.chop.gain.setTargetAtTime(g, fx.ctx.currentTime, 0.01);
        }, 80);
    } else if (!choppy && fx.chopTimer) {
        clearInterval(fx.chopTimer);
        fx.chopTimer = null;
        fx.chop.gain.setTargetAtTime(1, fx.ctx.currentTime, 0.02);
    }
}

/* ---------- menu ---------- */
let menuView = 'home';
let menuSel = 0;
const viewItems = () => [...el.menu.querySelectorAll(`[data-view="${menuView}"] :is(.menu-item, .chl-row, .chl-enter):not(.hidden)`)];
const homeItems = viewItems;

function renderMenuSel() {
    viewItems().forEach((b, i) => {
        b.classList.toggle('sel', i === menuSel);
        if (i === menuSel) b.scrollIntoView({ block: 'nearest' });
    });
}

/* Menu pages fill the screen: rows share the height (bigger rows and text on short pages,
   compact on long ones). The form pages (channel, nickname) get a big input and big buttons. */
function fitMenu() {
    const view = el.menu.querySelector('.menu-view:not(.hidden)');
    if (!view || el.menu.classList.contains('hidden')) return;
    if (view.dataset.view === 'chlist') return; // channel list: fixed two-line rows that scroll
    const title = view.querySelector('.menu-title');
    const avail = view.clientHeight - (title ? title.offsetHeight + 6 : 0);
    if (avail <= 0) return;
    const rows = [...view.querySelectorAll('.menu-item, .preset-row')].filter((r) => !r.classList.contains('hidden') && r.offsetParent !== null);
    if (rows.length) {
        const gap = 3;
        const small = currentModel === 'lc'; // the LC-2's LCD is short: smaller rows, the page scrolls
        const h = Math.max(small ? 15 : 24, Math.min(80, Math.floor((avail - gap * (rows.length - 1)) / rows.length)));
        view.style.setProperty('--row-h', h + 'px');
        view.style.setProperty("--row-f", (small ? Math.max(11, Math.min(14, Math.round(h * 0.7))) : Math.max(15, Math.min(24, Math.round(h * 0.36)))) + "px");
    } else {
        // form page: input + buttons (the channel page's number pad takes the rest)
        const pad = view.querySelector('.menu-pad');
        const padOn = pad && pad.offsetParent !== null;
        const h = currentModel === 'lc' ? Math.max(20, Math.min(30, Math.floor(avail / 3)))
            : padOn ? Math.max(26, Math.min(44, Math.floor(avail / 7))) : Math.max(32, Math.min(56, Math.floor(avail / 4)));
        view.style.setProperty('--row-h', h + 'px');
        view.style.setProperty('--row-f', Math.max(16, Math.min(22, Math.round(h * 0.42))) + 'px');
    }
}

// on-screen number pad on the Channel page
el.menu.addEventListener('click', (e) => {
    const k = e.target.closest('.menu-key');
    if (!k) return;
    e.stopPropagation();
    click();
    const inp = el.inChannel;
    if (k.dataset.k === 'del') inp.value = inp.value.slice(0, -1);
    else if (inp.value.length < inp.maxLength && !(k.dataset.k === '.' && inp.value.includes('.'))) inp.value += k.dataset.k;
    inp.focus();
}, true);

/* ---------- channel list: every channel you may join, with favourites (★) ---------- */
const chl = { list: null, current: null, tab: null };
function renderChannelList() {
    const box = $('chl-list');
    if (!box) return;
    const list = chl.list || [];
    const favs = list.filter((c) => c.fav);
    if (!chl.tab && chl.list) chl.tab = favs.length ? 'fav' : 'all';
    document.querySelectorAll('.chl-tab').forEach((t) => t.classList.toggle('on', t.dataset.tab === chl.tab));
    const rows = chl.tab === 'all' ? list : favs;
    const cur = chl.current || (ui.screen.power ? ui.screen.channel : null);
    let html = '';
    if (!chl.list) html = '<div class="chl-empty">Loading channels...</div>';
    else if (!rows.length) html = '<div class="chl-empty">No favourites yet.<br>Open ALL and tap ☆ to add one.</div>';
    for (const c of rows) {
        const n = c.count || 0;
        html += `<button class="chl-row${c.channel === cur ? ' cur' : ''}" data-join="${esc(c.channel)}">`
            + `<span class="chl-ch">${esc(c.channel)}</span>`
            + `<span class="chl-txt"><span class="chl-name">${esc(c.named ? c.label : 'Channel ' + c.channel)}</span>`
            + `<span class="chl-sub"><i class="chl-dot${n ? ' on' : ''}"></i>${n} on${c.channel === cur ? ' · you' : ''}<span class="chl-sec">${c.locked ? 'SECURE' : 'OPEN'}</span></span></span>`
            + `<span class="chl-star${c.fav ? ' on' : ''}" data-fav="${esc(c.channel)}">${c.fav ? '★' : '☆'}</span></button>`;
    }
    html += '<button class="chl-enter" data-go="channel"># Enter a number</button>';
    box.innerHTML = html;
    // long names: shrink a little (13 -> 11 px), then wrap onto two lines (the row grows) so the whole name shows
    box.querySelectorAll('.chl-name').forEach((n) => {
        for (let f = 13; f > 11 && n.scrollWidth > n.clientWidth + 0.5; f -= 0.5) n.style.fontSize = f - 0.5 + 'px';
        if (n.scrollWidth > n.clientWidth + 0.5) n.classList.add('two');
    });
    if (menuView === 'chlist') renderMenuSel();
}
function toggleFav(channel) {
    post('favToggle', { channel });
    if (chl.list) for (const c of chl.list) if (c.channel === channel) c.fav = !c.fav;
    if (ui.screen.power && ui.screen.channel === channel) { ui.screen.fav = !ui.screen.fav; renderFavStar(); }
}
function renderFavStar() {
    const b = $('t-fav');
    if (!b) return;
    b.classList.toggle('hidden', !ui.screen.power);
    b.classList.toggle('on', !!ui.screen.fav);
    b.textContent = ui.screen.fav ? '★' : '☆';
}
$('t-fav').addEventListener('click', (e) => { e.stopPropagation(); if (!ui.screen.power) return; click(); toggleFav(ui.screen.channel); });
el.menu.addEventListener('click', (e) => {
    const star = e.target.closest('[data-fav]');
    if (star) { e.stopPropagation(); click(); toggleFav(star.dataset.fav); renderChannelList(); return; }
    const tab = e.target.closest('.chl-tab');
    if (tab) { e.stopPropagation(); click(); chl.tab = tab.dataset.tab; renderChannelList(); }
}, true);

function showView(name) {
    menuView = name;
    el.menu.querySelectorAll('.menu-view').forEach((v) => v.classList.toggle('hidden', v.dataset.view !== name));
    if (name === 'channel') {
        el.inChannel.value = '';
        setTimeout(() => el.inChannel.focus(), 0);
    } else if (name === 'nickname') {
        el.inNick.value = '';
        setTimeout(() => el.inNick.focus(), 0);
    } else {
        if (name === 'presets') renderPresetList();
        if (name === 'chlist') { chl.tab = null; renderChannelList(); post('channelList'); }
        menuSel = name === 'presets' ? Math.max(0, (ui.screen.preset || 1) - 1) : 0;
        document.activeElement && document.activeElement.blur();
        renderMenuSel();
    }
    fitMenu();
}

/* ---------- scan ---------- */
function renderScan() {
    const st = $('st-scan');
    st.classList.toggle('hidden', !ui.scan.on);
    st.classList.toggle('idle', ui.scan.on && ui.scanTalkers.size === 0);
    $('tile-scan').classList.toggle('on', ui.scan.on);
    $('menu-scan').textContent = `Scan: ${ui.scan.on ? 'on' : 'off'}${ui.scan.on && ui.scan.channels.length ? ` (${ui.scan.channels.length} ch)` : ''}`;
}

/* ---------- channel presets (slots 1-9) ---------- */
const presetList = document.getElementById('preset-list');
function renderPresetList() {
    let html = '';
    for (let slot = 1; slot <= 9; slot++) {
        const p = ui.presets[slot];
        html += p
            ? `<button class="menu-item preset-row" data-preset="${slot}"><span class="p-slot">P${slot}</span><span class="p-name">CH ${esc(p.channel)} · ${esc(p.label)}</span><span class="p-clear" data-clear="${slot}" title="Clear">✕</span></button>`
            : `<button class="menu-item preset-row dim" data-preset="${slot}"><span class="p-slot">P${slot}</span><span class="p-name">Empty: hold ${slot} to save</span></button>`;
    }
    presetList.innerHTML = html;
}

function renderPresetKeys() {
    document.querySelectorAll('[data-digit]').forEach((b) => {
        const slot = Number(b.dataset.digit);
        b.classList.toggle('has-preset', slot >= 1 && slot <= 9 && !!ui.presets[slot]);
    });
}

let flashTimer = null;
function flashBanner(tag, text) {
    ui.flash = { tag, text };
    clearTimeout(flashTimer);
    flashTimer = setTimeout(() => { ui.flash = null; renderRx(); }, 1400);
    renderRx();
}

function recallPreset(slot) {
    const p = ui.presets[slot];
    if (!p) return;
    flashBanner(`P${slot}`, `CH ${p.channel} · ${p.label}`);
    post('presetRecall', { slot });
}

function savePreset(slot) {
    if (!ui.screen.power) { flashBanner('P' + slot, 'Join a channel first'); post('presetSave', { slot }); return; }
    flashBanner(`P${slot}`, 'SAVED');
    post('presetSave', { slot });
}

// Tap on 1-9: jump to the preset (if saved and nothing typed yet), otherwise type the digit
function tapDigit(d) {
    const slot = Number(d);
    if (!ui.menuOpen && ui.entry === null && slot >= 1 && slot <= 9 && ui.presets[slot]) return recallPreset(slot);
    typeDigit(d);
}

const HOLD_MS = 550;
let hold = null; // { digit, timer, fired }
function holdStart(d, node) {
    holdCancel();
    const slot = Number(d);
    const canSave = !ui.menuOpen && ui.entry === null && slot >= 1 && slot <= 9;
    hold = { digit: d, node, fired: false, timer: null };
    if (canSave) {
        hold.timer = setTimeout(() => {
            hold.fired = true;
            if (node) node.classList.add('pressed');
            click();
            savePreset(slot);
        }, HOLD_MS);
    }
}
function holdEnd(d) {
    if (!hold || hold.digit !== d) return;
    clearTimeout(hold.timer);
    const fired = hold.fired;
    if (hold.node) hold.node.classList.remove('pressed');
    hold = null;
    if (!fired) { click(); tapDigit(d); }
}
function holdCancel() {
    if (!hold) return;
    clearTimeout(hold.timer);
    if (hold.node) hold.node.classList.remove('pressed');
    hold = null;
}

// touch tiles
document.querySelectorAll('.t-tile').forEach((t) => t.addEventListener('click', (e) => {
    e.stopPropagation();
    click();
    switch (t.dataset.tile) {
        case 'scan': post('scanToggle'); break;
        case 'presets': openMenu(); showView('presets'); break;
        case 'channel': openMenu(); showView('chlist'); break;
        case 'finder': post('signalFinder'); break;
    }
}));

function openMenu() {
    cancelEntry();
    ui.menuOpen = true;
    menuSel = 0;
    el.menu.classList.remove('hidden');
    syncScreenKeys();
    showView('home');
}

function closeMenu() {
    ui.menuOpen = false;
    el.menu.classList.add('hidden');
    document.activeElement && document.activeElement.blur();
    syncScreenKeys();
}

// The LIST / MENU keys are invisible buttons over the screen's bottom row: they only work while that
// row is actually showing (not under the menu or the power-on screen), so you can only press what you see.
function syncScreenKeys() {
    const boot = $('boot');
    const covered = ui.menuOpen || (boot && !boot.classList.contains('hidden'));
    el.radio.classList.toggle('screen-covered', !!covered);
}

function joinTyped() {
    const raw = el.inChannel.value.trim().replace(',', '.');
    if (raw === '') return;
    post('setChannel', { channel: raw });
    closeMenu();
}

function saveNick() {
    const nick = el.inNick.value.trim().slice(0, cfg.maxNickname);
    post('setNickname', { nickname: nick });
    closeMenu();
}

/* ---------- display: dark / light mode and 5 brightness steps (saved per player) ---------- */
const BRIGHT = [0.45, 0.6, 0.75, 0.9, 1];
const display = { mode: 'dark', brightness: 5, style: 'cards', case: 'black', rows: 0 }; // rows 0 = server default
const CASE_COLORS = ['black', 'lime', 'rugged', 'county'];
const CASE_LABELS = { black: 'TX-9 Black', lime: 'TX-9 Lime', rugged: 'RG-4 Rugged', county: 'LC-2 County' };
function applyDisplay() {
    const tft = el.tft;
    tft.classList.toggle('light', display.mode === 'light');
    tft.classList.toggle('cards', display.style === 'cards' && !CASE_MODEL[display.case]); // photo cases have their own screen
    const cl = $('c-label'); if (cl) delete cl.dataset.fit; // re-measure after a style switch
    const sty = $('menu-style'); if (sty) sty.textContent = display.style === 'cards' ? 'Style: Cards' : 'Style: Classic';
    const cs = $('menu-case'); if (cs) cs.textContent = 'Case: ' + (CASE_LABELS[display.case] || 'TX-9 Black');
    const qm = $('c-q-mode'); if (qm) qm.textContent = display.mode === 'light' ? 'Day' : 'Night';
    applyCaseColor();
    renderCards();
    tft.style.setProperty('--tft-bright', String(BRIGHT[display.brightness - 1] || 1));
    const mode = $('menu-mode'); if (mode) mode.textContent = display.mode === 'light' ? 'Mode: Light' : 'Mode: Dark';
    const bar = $('disp-bar'); if (bar) bar.textContent = '▮'.repeat(display.brightness) + '▯'.repeat(5 - display.brightness);
}
function setDisplay(change) {
    Object.assign(display, change);
    display.brightness = Math.max(1, Math.min(5, Math.round(display.brightness)));
    if (display.mode !== 'light') display.mode = 'dark';
    if (display.style !== 'classic') display.style = 'cards';
    if (!CASE_COLORS.includes(display.case)) display.case = 'black';
    applyDisplay();
    display.rows = Math.max(0, Math.min(30, Math.round(Number(display.rows) || 0)));
    post('display', { mode: display.mode, brightness: display.brightness, style: display.style, case: display.case, rows: display.rows });
}

/* ---------- MENU > Radio list: an editor right on the member list outside the radio ----------
   Drag the list to move it, scroll on it or use the slider to resize, pick how many rows, show / hide it.
   Only the list moves (the radio stays put). Saved quietly when you press Done. */
var listEdit = $('list-edit'); // var: renderHud can call renderHudInfo before this line runs
function enterListEdit() {
    closeMenu();
    cancelEntry();
    ui.layoutMode = true;
    ui.layoutOnly = 'hud';
    document.body.classList.add('layout', 'list-only');
    renderHud();
    el.hud.classList.remove('hidden');
    applyScale();
    listEdit.classList.remove('hidden');
    renderHudInfo();
}
function exitListEdit(save = true) {
    if (!ui.layoutOnly) return;
    ui.layoutMode = false;
    ui.layoutOnly = null;
    drag = null;
    document.body.classList.remove('layout', 'list-only');
    listEdit.classList.add('hidden');
    layoutSize.classList.add('hidden');
    el.hud.classList.remove('drag');
    renderHud();
    applyScale();
    if (save) post('layoutQuiet', { layout: ui.layout });
}
function hudScale() { return (ui.layout.hud && ui.layout.hud.s) || 1; }
// keep the editor panel next to the list (left of it, or right when there's no room), on screen
function placeListEdit() {
    if (listEdit.classList.contains('hidden')) return;
    const r = el.hud.getBoundingClientRect(), pw = listEdit.offsetWidth, ph = listEdit.offsetHeight;
    let left = r.left - pw - 14;
    if (left < 8) left = Math.min(window.innerWidth - pw - 8, r.right + 14);
    const top = Math.max(8, Math.min(window.innerHeight - ph - 8, r.top));
    listEdit.style.left = left + 'px';
    listEdit.style.top = top + 'px';
}
function renderHudInfo() {
    if (!listEdit || listEdit.classList.contains('hidden')) return;
    const s = Math.round(hudScale() * 100), rows = display.rows || ui.hud.maxRows || 10;
    $('le-size').value = s; $('le-size-v').textContent = s + '%';
    $('le-rows').value = rows; $('le-rows-v').textContent = rows;
    $('le-show').checked = !!ui.hud.listVisible && ui.hud.enabled !== false;
    placeListEdit();
}
$('le-size').addEventListener('input', (e) => {
    const p = boxFor(el.hud);
    p.s = Number(e.target.value) / 100;
    applyScale();
    renderHudInfo();
});
$('le-rows').addEventListener('input', (e) => {
    setDisplay({ rows: Number(e.target.value) });
    renderHud();
    renderHudInfo();
});
$('le-show').addEventListener('change', () => { click(); post('toggleList'); });
listEdit.addEventListener('click', (e) => {
    const b = e.target.closest('[data-le]');
    if (!b) return;
    click();
    if (b.dataset.le === 'reset') {
        ui.layout.hud = null;
        setDisplay({ rows: 0 });
        applyScale(); renderHud(); renderHudInfo();
    } else exitListEdit(true);
});

function menuAction(btn) {
    if (btn.dataset.go) return showView(btn.dataset.go);
    if (btn.dataset.join) { post('setChannel', { channel: btn.dataset.join }); closeMenu(); return; }
    if (btn.dataset.preset) {
        const slot = Number(btn.dataset.preset);
        if (!ui.presets[slot]) return;
        closeMenu();
        return recallPreset(slot);
    }
    switch (btn.dataset.action) {
        case 'back': closeMenu(); break;
        case 'power': post('powerOff'); closeMenu(); break;
        case 'layout': closeMenu(); post('layout'); break;
        case 'talkStyle': closeMenu(); post('talkStyle'); break;
        case 'signalFinder': closeMenu(); post('signalFinder'); break;
        case 'scan': post('scanToggle'); closeMenu(); break;
        case 'joinChannel': joinTyped(); break;
        case 'saveNick': saveNick(); break;
        case 'displayMode': setDisplay({ mode: display.mode === 'light' ? 'dark' : 'light' }); break;
        case 'screenStyle': setDisplay({ style: display.style === 'cards' ? 'classic' : 'cards' }); break;
        case 'listEdit': enterListEdit(); break;
        case 'listToggle': post('toggleHud'); break;
        case 'caseColor': setDisplay({ case: CASE_COLORS[(CASE_COLORS.indexOf(display.case) + 1) % CASE_COLORS.length] }); break;
        case 'brighter': setDisplay({ brightness: display.brightness + 1 }); break;
        case 'dimmer': setDisplay({ brightness: display.brightness - 1 }); break;
    }
}

el.inChannel.addEventListener('input', () => {
    el.inChannel.value = el.inChannel.value.replace(/[^0-9.,]/g, '');
});

el.menu.addEventListener('click', (e) => {
    const clear = e.target.closest('[data-clear]');
    if (clear) { click(); post('presetClear', { slot: Number(clear.dataset.clear) }); return; }
    const btn = e.target.closest('button');
    if (!btn) return;
    click();
    menuAction(btn);
});

el.inChannel.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); e.stopPropagation(); click(); joinTyped(); } });
el.inNick.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); e.stopPropagation(); click(); saveNick(); } });

/* ---------- direct channel entry from the keypad ---------- */
let entryTimer = null;
function cancelEntry() {
    if (ui.entry === null) return;
    ui.entry = null;
    clearTimeout(entryTimer);
    renderScreen();
}
function typeDigit(d) {
    if (ui.menuOpen) {
        if (menuView === 'channel') {
            if (d === '#') return joinTyped();
            if (d === '.' && el.inChannel.value.includes('.')) return;
            if (el.inChannel.value.length < 7) el.inChannel.value += d;
        }
        return;
    }
    if (d === '#') {
        if (ui.entry !== null) return submitEntry();
        ui.entry = ''; // start typing a channel by hand (skips presets)
        clearTimeout(entryTimer);
        entryTimer = setTimeout(cancelEntry, 6000);
        return renderScreen();
    }
    let cur = ui.entry || '';
    if (d === '.' && (cur.includes('.') || cur === '')) return;
    if (cur.length >= 7) return;
    ui.entry = cur + d;
    clearTimeout(entryTimer);
    entryTimer = setTimeout(cancelEntry, 6000);
    renderScreen();
}
function submitEntry() {
    if (ui.entry === null) return;
    const raw = ui.entry.replace(/\.$/, '');
    ui.entry = null;
    clearTimeout(entryTimer);
    renderScreen();
    if (raw !== '') post('setChannel', { channel: raw });
}
function backspaceEntry() {
    if (ui.entry === null) return;
    ui.entry = ui.entry.slice(0, -1);
    if (ui.entry === '') cancelEntry(); else renderScreen();
}

/* ---------- keys ---------- */
function pressKey(key) {
    if (ui.menuOpen && (menuView === 'home' || menuView === 'presets') && (key === 'chUp' || key === 'chDown')) {
        const n = viewItems().length;
        menuSel = (menuSel + (key === 'chDown' ? 1 : n - 1)) % n;
        return renderMenuSel();
    }
    if (ui.menuOpen && key === 'ok') {
        if (menuView === 'home' || menuView === 'presets') return menuAction(viewItems()[menuSel]);
        if (menuView === 'channel') return joinTyped();
        if (menuView === 'nickname') return saveNick();
    }
    if (ui.menuOpen && key === 'volDown' && menuView !== 'home') return showView('home');
    switch (key) {
        case 'chUp': cancelEntry(); post('chUp'); break;
        case 'chDown': cancelEntry(); post('chDown'); break;
        case 'volUp': post('volUp'); break;
        case 'volDown': post('volDown'); break;
        case 'list': post('toggleList'); break;
        case 'menu': ui.menuOpen ? closeMenu() : openMenu(); break;
        case 'ok': submitEntry(); break;
        case 'emergency': post('emergency'); break;
        case 'power': // off: tap to turn on. On: hold to turn off (a tap only says so)
            if (powerHeld) { powerHeld = false; break; }
            if (!ui.screen.power) post('powerOn'); else flashBanner('PWR', 'Hold to turn off');
            break;
        case 'scan': post('scanToggle'); break;
        case 'presets': if (!ui.menuOpen) openMenu(); showView('presets'); break;
        case 'home': if (ui.menuOpen) closeMenu(); else cancelEntry(); break;
        case 'back': // one step back: menu page -> menu -> closed; off the menu it clears a typed channel
            if (ui.menuOpen && menuView !== 'home') showView('home');
            else if (ui.menuOpen) closeMenu();
            else cancelEntry();
            break;
    }
}

// power key: hold it while the radio is on to turn it off
let powerHeld = false, powerTimer = null;
const powerKey = document.querySelector('[data-key="power"]');
if (powerKey) {
    powerKey.addEventListener('pointerdown', () => {
        powerHeld = false;
        clearTimeout(powerTimer);
        if (!ui.screen.power) return;
        $('pwr-led').classList.add('hold');
        powerTimer = setTimeout(() => { powerHeld = true; click(); flashBanner('PWR', 'Powering off'); post('powerOff'); closeMenu(); }, 700);
    });
    const stop = () => { clearTimeout(powerTimer); $('pwr-led').classList.remove('hold'); };
    powerKey.addEventListener('pointerup', stop);
    powerKey.addEventListener('pointerleave', stop);
}
document.querySelectorAll('[data-key]').forEach((btn) => {
    btn.addEventListener('click', () => {
        if (btn.dataset.dragged) { delete btn.dataset.dragged; return; } // a knob turn, not a click
        click(); pressKey(btn.dataset.key);
    });
});

/* ---------- member list: one row per wheel notch ---------- */
tMlist.addEventListener('wheel', (e) => {
    if (tMlist.scrollHeight <= tMlist.clientHeight) return;
    e.preventDefault();
    tMlist.scrollTop += (e.deltaY > 0 ? 1 : -1) * 22;
}, { passive: false });
tMlist.addEventListener('scroll', updateListFade);

/* ---------- knobs: turn with the mouse wheel or by dragging up / down (or click a side) ----------
   CH = channel selector. VOL = on / off / volume: down past 1 clicks the radio off, up while off turns it on. */
const KNOBS = [
    { parts: ['chDown', 'chUp'], title: 'Channel knob: scroll or drag to turn' },
    { parts: ['volDown', 'volUp'], title: 'On / off / volume knob: scroll or drag to turn. All the way down clicks off.' },
];
for (const k of KNOBS) {
    const [down, up] = k.parts;
    for (const part of k.parts) {
        const node = el.radio.querySelector(`[data-part="${part}"]`);
        if (!node) continue;
        node.title = k.title;
        node.classList.add('knob');
        let lastWheel = 0;
        node.addEventListener('wheel', (e) => {
            e.preventDefault();
            const now = Date.now();
            if (now - lastWheel < 90) return; // one notch per wheel tick, even on smooth trackpads
            lastWheel = now;
            click();
            pressKey(e.deltaY < 0 ? up : down);
        }, { passive: false });
        node.addEventListener('mousedown', (e) => {
            if (e.button !== 0) return;
            let y = e.clientY, moved = false;
            const move = (ev) => {
                const d = y - ev.clientY;
                if (Math.abs(d) < 14) return;
                moved = true;
                y = ev.clientY;
                click();
                pressKey(d > 0 ? up : down);
            };
            const release = () => {
                window.removeEventListener('mousemove', move);
                window.removeEventListener('mouseup', release);
                if (moved) node.dataset.dragged = '1';
            };
            window.addEventListener('mousemove', move);
            window.addEventListener('mouseup', release);
        });
    }
}

// volume bar on the screen while the knob turns
function volumeBar(v) {
    v = Math.max(0, Math.min(10, Number(v) || 0));
    return '▮'.repeat(v) + '▯'.repeat(10 - v) + '  ' + v;
}
document.querySelectorAll('[data-digit]').forEach((btn) => {
    const d = btn.dataset.digit;
    btn.addEventListener('mousedown', (e) => { if (e.button === 0) holdStart(d, btn); });
    btn.addEventListener('mouseup', (e) => { if (e.button === 0) holdEnd(d); });
    btn.addEventListener('mouseleave', () => { if (hold && hold.digit === d && !hold.fired) holdCancel(); });
});

/* ---------- open / close ---------- */
/* ---------- layout: position + size per player (saved in KVP by Lua) ---------- */
const clampS = (v) => Math.min(1.5, Math.max(0.5, Math.round(v * 100) / 100));

function applyScale() {
    const base = Number(cfg.scale) || 0.62;
    const L = ui.layout;
    document.documentElement.style.setProperty('--s', String(base * (window.innerHeight / 1080) * ((L.radio && L.radio.s) || 1)));
    el.hud.style.setProperty('--hs', String((window.innerHeight / 1080) * ((L.hud && L.hud.s) || 1)));
    placeBox(el.radio, L.radio);
    placeBox(el.hud, L.hud);
}

function placeBox(node, p) {
    const custom = !!(p && typeof p.x === 'number');
    node.classList.toggle('custom', custom);
    node.style.left = custom ? `${p.x * window.innerWidth}px` : '';
    node.style.top = custom ? `${p.y * window.innerHeight}px` : '';
    if (custom) keepOnScreen(node, p);
}

// Nudge a box back inside the screen (layout positions are top-left corners).
// Uses layout sizes, not the on-screen rect, so the radio's slide animation doesn't matter.
function keepOnScreen(node, p) {
    if (node.classList.contains('hidden')) return;
    const k = node === el.hud ? Number(el.hud.style.getPropertyValue('--hs')) || 1 : 1;
    const w = node.offsetWidth * k, h = node.offsetHeight * k;
    let left = p.x * window.innerWidth, top = p.y * window.innerHeight;
    left = Math.max(0, Math.min(left, window.innerWidth - w));
    top = Math.max(0, Math.min(top, window.innerHeight - h));
    p.x = left / window.innerWidth;
    p.y = top / window.innerHeight;
    node.style.left = `${left}px`;
    node.style.top = `${top}px`;
}
window.addEventListener('resize', applyScale);

const layoutBar = $('layout-bar');
const layoutSize = $('layout-size');
let drag = null;

function enterLayout(screen) {
    if (screen) ui.screen = screen;
    ui.layoutMode = true;
    closeMenu();
    cancelEntry();
    document.body.classList.add('layout');
    layoutBar.classList.remove('hidden');
    renderScreen();
    el.radio.classList.add('open');
    renderHud();
    el.hud.classList.remove('hidden');
    applyScale();
}

function exitLayout() {
    if (!ui.layoutMode) return;
    ui.layoutMode = false;
    drag = null;
    document.body.classList.remove('layout');
    layoutBar.classList.add('hidden');
    layoutSize.classList.add('hidden');
    el.radio.classList.remove('drag');
    el.hud.classList.remove('drag');
    if (!ui.open) el.radio.classList.remove('open');
    renderHud();
    applyScale();
    post('layoutSave', { layout: ui.layout });
}

function boxFor(node) {
    const key = node === el.radio ? 'radio' : 'hud';
    if (!ui.layout[key] || typeof ui.layout[key].x !== 'number') {
        // first move: turn the docked spot (right/bottom anchored) into a top-left position
        const k = node === el.hud ? Number(el.hud.style.getPropertyValue('--hs')) || 1 : 1;
        const s = (ui.layout[key] && ui.layout[key].s) || 1;
        const left = node === el.hud ? node.offsetLeft + node.offsetWidth * (1 - k) : node.offsetLeft;
        ui.layout[key] = { x: left / window.innerWidth, y: node.offsetTop / window.innerHeight, s };
        placeBox(node, ui.layout[key]);
    }
    return ui.layout[key];
}

function showSize(node, s) {
    const r = node.getBoundingClientRect();
    layoutSize.textContent = `${Math.round(s * 100)}%`;
    layoutSize.style.left = `${r.left}px`;
    layoutSize.style.top = `${Math.max(0, r.top - 26)}px`;
    layoutSize.classList.remove('hidden');
}

[el.radio, el.hud].forEach((node) => {
    node.addEventListener('mousedown', (e) => {
        if (!ui.layoutMode || e.button !== 0) return;
        if (ui.layoutOnly && node !== el.hud) return; // list editor: the radio stays put
        e.preventDefault();
        const p = boxFor(node);
        drag = { node, p, mx: e.clientX, my: e.clientY, x: p.x, y: p.y };
        node.classList.add('drag');
    });
    node.addEventListener('wheel', (e) => {
        if (!ui.layoutMode) return;
        if (ui.layoutOnly && node !== el.hud) return;
        e.preventDefault();
        const p = boxFor(node);
        p.s = clampS((p.s || 1) + (e.deltaY < 0 ? 0.05 : -0.05));
        applyScale();
        showSize(node, p.s);
        renderHudInfo();
    }, { passive: false });
});

window.addEventListener('mousemove', (e) => {
    if (!drag) return;
    drag.p.x = drag.x + (e.clientX - drag.mx) / window.innerWidth;
    drag.p.y = drag.y + (e.clientY - drag.my) / window.innerHeight;
    placeBox(drag.node, drag.p);
    showSize(drag.node, drag.p.s || 1);
    placeListEdit();
});

window.addEventListener('mouseup', () => {
    if (!drag) return;
    drag.node.classList.remove('drag');
    drag = null;
});

layoutBar.addEventListener('click', (e) => {
    const btn = e.target.closest('[data-layout]');
    if (!btn) return;
    click();
    if (btn.dataset.layout === 'reset') {
        ui.layout = { radio: null, hud: null };
        layoutSize.classList.add('hidden');
        applyScale();
    } else {
        exitLayout();
    }
});

function openRadio(screen) {
    if (screen) ui.screen = screen;
    ui.open = true;
    tickClock();
    const cl = $('c-label'); if (cl) delete cl.dataset.fit;
    renderScreen();
    checkBoot();
    el.radio.classList.add('open');
    applyScale();
}

function closeRadio() {
    ui.open = false;
    if (ui.layoutOnly) exitListEdit(true);
    if (ui.layoutMode) return;
    closeMenu();
    cancelEntry();
    holdCancel();
    el.radio.classList.remove('open');
}

window.addEventListener('keydown', (e) => {
    if (ui.layoutMode) {
        if (e.key === 'Escape' || e.key === 'Enter' || e.key === cfg.openKey) { e.preventDefault(); if (ui.layoutOnly) exitListEdit(true); else exitLayout(); }
        return;
    }
    if (!ui.open) return;
    const typing = document.activeElement && document.activeElement.tagName === 'INPUT';
    if (e.key === 'Escape') {
        e.preventDefault();
        if (ui.entry !== null) return cancelEntry();
        if (ui.menuOpen) return closeMenu();
        post('close');
        return;
    }
    if (e.key === cfg.openKey) { e.preventDefault(); post('close'); return; }
    if (typing) return;
    if (/^[0-9]$/.test(e.key)) { if (!e.repeat) holdStart(e.key, document.querySelector(`[data-digit="${e.key}"]`)); }
    else if (e.key === '.' || e.key === '*') { click(); typeDigit('.'); }
    else if (e.key === '#') { click(); typeDigit('#'); }
    else if (e.key === 'Delete' && ui.menuOpen && menuView === 'presets') {
        const b = viewItems()[menuSel];
        if (b && ui.presets[Number(b.dataset.preset)]) { click(); post('presetClear', { slot: Number(b.dataset.preset) }); }
    }
    else if (e.key === 'Enter') { click(); pressKey('ok'); }
    else if (e.key === 'Backspace') backspaceEntry();
    else if (e.key === 'ArrowUp') { click(); pressKey('chUp'); }
    else if (e.key === 'ArrowDown') { click(); pressKey('chDown'); }
    else if (e.key === 'ArrowLeft') { click(); pressKey('volDown'); }
    else if (e.key === 'ArrowRight') { click(); pressKey('volUp'); }
});

window.addEventListener('keyup', (e) => {
    if (/^[0-9]$/.test(e.key) && ui.open && !ui.layoutMode) {
        const typing = document.activeElement && document.activeElement.tagName === 'INPUT';
        if (typing) return holdCancel();
        holdEnd(e.key);
    }
});

/* ---------- messages from Lua ---------- */
window.addEventListener('message', (event) => {
    const { action, data } = event.data || {};
    switch (action) {
        case 'config':
            Object.assign(cfg, data || {});
            el.inNick.maxLength = cfg.maxNickname;
            el.inChannel.placeholder = `${cfg.minChannel}-${cfg.maxChannel}`;
            $('menu-talk').classList.toggle('hidden', !cfg.talkAnim);
            for (const id of ['menu-list', 'menu-listsw']) $(id).classList.toggle('hidden', cfg.radioList === false); // Config.RadioList
            document.body.classList.toggle('no-list', cfg.radioList === false);
            if (cfg.layout && typeof cfg.layout === 'object') {
                ui.layout = { radio: cfg.layout.radio || null, hud: cfg.layout.hud || null };
            }
            applyScale();
            if (cfg.display && typeof cfg.display === 'object') {
                Object.assign(display, { mode: cfg.display.mode === 'light' ? 'light' : 'dark', brightness: Number(cfg.display.brightness) || 5,
                    style: cfg.display.style === 'classic' ? 'classic' : 'cards', case: CASE_COLORS.includes(cfg.display.case) ? cfg.display.case : 'black',
                    rows: Number(cfg.display.rows) || 0 });
                display.brightness = Math.max(1, Math.min(5, display.brightness));
            }
            applyDisplay();
            break;
        case 'layout':
            enterLayout(data && data.screen);
            break;
        case 'scan':
            ui.scan = { on: !!(data && data.on), channels: (data && data.channels) || [] };
            if (!ui.scan.on) ui.scanTalkers.clear();
            renderScan();
            renderRx();
            updateStatic();
            break;
        case 'scanTalk':
            if (data && data.talking) ui.scanTalkers.set(data.id, data); else if (data) ui.scanTalkers.delete(data.id);
            renderScan();
            renderRx();
            updateStatic();
            break;
        case 'presets':
            // Lua sends slots 1-9 as a JSON array (index 0 = slot 1)
            ui.presets = Array.isArray(data) ? [null, ...data] : [];
            renderPresetKeys();
            if (ui.menuOpen && menuView === 'presets') { renderPresetList(); renderMenuSel(); }
            break;
        case 'layoutEnd':
            if (ui.layoutMode) { ui.layoutMode = false; document.body.classList.remove('layout'); layoutBar.classList.add('hidden'); layoutSize.classList.add('hidden'); if (!ui.open) el.radio.classList.remove('open'); renderHud(); applyScale(); }
            break;
        case 'open':
            openRadio(data);
            break;
        case 'close':
            closeRadio();
            break;
        case 'channelList':
            chl.list = (data && data.list) || [];
            chl.current = data && data.current;
            renderChannelList();
            break;
        case 'screen': {
            const prev = ui.screen || {};
            if (prev.power && data.power && prev.volume !== data.volume) flashBanner('VOL', volumeBar(data.volume));
            ui.screen = data;
            renderScreen();
            checkBoot();
            updateStatic();
            break;
        }
        case 'hud': {
            const prevChannel = ui.hud.channel;
            ui.hud = data;
            if (!Array.isArray(ui.hud.members)) ui.hud.members = [];
            if (prevChannel !== data.channel) {
                ui.talking.clear();
                ui.talkOrder = [];
            } else {
                // drop talkers that left
                const ids = new Set(ui.hud.members.map((m) => m.id));
                for (const id of [...ui.talking]) if (!ids.has(id)) ui.talking.delete(id);
                ui.talkOrder = ui.talkOrder.filter((id) => ids.has(id));
            }
            for (const id of [...ui.staticLevels.keys()]) if (!ui.talking.has(id)) ui.staticLevels.delete(id);
            $('menu-listsw').textContent = data.enabled === false ? 'Radio list: Off' : 'Radio list: On';
            renderHud();
            placeBox(el.hud, ui.layout.hud);
            renderRx();
            updateStatic();
            break;
        }
        case 'talking': {
            // key-up tones: busy if someone else is already talking, otherwise talk permit
            const self = ui.hud.selfId;
            if (data.id === self && data.talking && !ui.talking.has(self)) {
                const t = cfg.tones || {};
                const busy = [...ui.talking].some((id) => id !== self);
                if (busy && t.Busy !== false) { tone('busy'); flashBanner('BUSY', 'Channel busy'); } else if (!busy && t.TalkPermit !== false) tone('tpt');
            }
            // end-of-transmission chirp when someone else lets go
            if (data.id !== self && !data.talking && ui.talking.has(data.id) && (cfg.tones || {}).EndOfTransmission !== false && !ui.signal.cutOff) tone('eot');
            setTalking(data.id, !!data.talking, Number(data.static) || 0);
            break;
        }
        case 'battery':
            ui.battery = { enabled: data && data.enabled !== false, level: data ? data.level : 100, charging: !!(data && data.charging) };
            renderBattery();
            renderLed();
            break;
        case 'finder':
            renderFinder(data);
            break;
        case 'bypass':
            if (data && data.on) bypassOpen(data); else bypassClose();
            break;
        case 'tone':
            if (data && data.kind) tone(data.kind);
            if (data && data.flash) flashBanner('!', data.flash);
            break;
        case 'emergency':
            if (data) showEmergency(data);
            break;
        case 'signal':
            ui.signal = data || ui.signal;
            renderSignal();
            renderRx();
            updateStatic();
            break;
        case 'talkReset':
            ui.scanTalkers.clear();
            renderScan();
            ui.staticLevels.clear();
            ui.talking.clear();
            ui.talkOrder = [];
            renderHud();
            renderRx();
            updateStatic();
            break;
    }
});

post('ready');
