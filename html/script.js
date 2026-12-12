'use strict';

const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'blaze_radio';

const cfg = {
    openKey: 'F10',
    clickVolume: 0.15,
    maxNickname: 24,
    minChannel: 1,
    maxChannel: 500,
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
};

const $ = (id) => document.getElementById(id);
const el = {
    hud: $('hud'), hudCh: $('hud-ch'), hudLabel: $('hud-label'), hudLock: $('hud-lock'),
    hudStatus: $('hud-status'), hudList: $('hud-list'), hudBars: $('hud-bars'),
    radio: $('radio'), tft: $('tft'), led: $('led'),
    stBars: $('st-bars'), stTower: $('st-tower'), stKey: $('st-key'),
    zone: $('t-zone'), label: $('t-label'), unit: $('t-unit'), right: $('t-right'),
    banner: $('t-banner'), bannerTag: $('t-banner-tag'), bannerText: $('t-banner-text'), softMid: $('t-soft-mid'),
    plateAgency: $('plate-agency'), plateUnit: $('plate-unit'),
    menu: $('menu'), inChannel: $('in-channel'), inNick: $('in-nick'),
    listKey: document.querySelector('[data-key="list"]'),
};

function post(name, data = {}) {
    return fetch(`https://${RES}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data),
    }).catch(() => {});
}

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
    const s = ui.screen;
    const on = !!s.power || ui.entry !== null;
    el.tft.classList.toggle('off', !on);
    el.tft.classList.toggle('pending', !!s.pending);
    el.zone.textContent = s.power ? `${(s.zone || 'CELLTOWA').toUpperCase()} · CH ${padChannel(s.channel)}${s.preset ? ` · P${s.preset}` : ''}` : 'NO CHANNEL';
    el.label.textContent = s.power ? (s.label || `Channel ${s.channel}`).toUpperCase() : 'STANDBY';
    el.unit.textContent = s.unit ? `${s.unit} · ${s.name || ''}` : (s.name || '');
    el.right.textContent = `${s.power && s.encrypted ? 'ENC · ' : ''}VOL ${s.volume}`;
    el.right.style.color = s.power && s.encrypted ? '#7fe0b0' : '#b8c6d4';
    el.stKey.classList.toggle('hidden', !(s.power && s.encrypted));
    el.plateAgency.textContent = s.plateAgency || 'CELLTOWA';
    el.plateUnit.textContent = s.plateUnit || '';
    renderRx();
}

function renderLed() {
    const selfId = ui.hud.selfId;
    let mode = '';
    if (ui.screen.power && !ui.signal.cutOff) {
        if (ui.talking.has(selfId)) mode = 'tx';
        else if ([...ui.talking].some((id) => id !== selfId) || ui.scanTalkers.size) mode = 'rx';
    }
    el.led.classList.toggle('tx', mode === 'tx');
    el.led.classList.toggle('rx', mode === 'rx');
}

function setBanner(kind, tag, text) {
    el.banner.className = 't-banner' + (kind ? ' ' + kind : '');
    el.bannerTag.textContent = tag;
    el.bannerTag.classList.toggle('hidden', !tag);
    el.bannerText.textContent = text;
}

function renderRx() {
    renderLed();
    const n = ui.hud.members.length;
    el.softMid.textContent = ui.screen.power && n ? `${n} on channel` : '';
    if (ui.entry !== null) { setBanner('entry', 'GO TO', `CH ${ui.entry}_`); return; }
    if (ui.flash) { setBanner('entry', ui.flash.tag, ui.flash.text); return; }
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

function renderHud() {
    const h = ui.layoutMode && !(ui.hud.visible && ui.hud.members.length) ? SAMPLE_HUD : ui.hud;
    el.hud.classList.toggle('hidden', !h.visible);
    el.listKey.classList.toggle('on', h.listVisible);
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
    const max = Math.max(1, h.maxRows || 10);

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
const viewItems = () => [...el.menu.querySelectorAll(`[data-view="${menuView}"] .menu-item`)];
const homeItems = viewItems;

function renderMenuSel() {
    viewItems().forEach((b, i) => {
        b.classList.toggle('sel', i === menuSel);
        if (i === menuSel) b.scrollIntoView({ block: 'nearest' });
    });
}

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
        menuSel = name === 'presets' ? Math.max(0, (ui.screen.preset || 1) - 1) : 0;
        document.activeElement && document.activeElement.blur();
        renderMenuSel();
    }
}

/* ---------- scan ---------- */
function renderScan() {
    const st = $('st-scan');
    st.classList.toggle('hidden', !ui.scan.on);
    st.classList.toggle('idle', ui.scan.on && ui.scanTalkers.size === 0);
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

function openMenu() {
    cancelEntry();
    ui.menuOpen = true;
    menuSel = 0;
    el.menu.classList.remove('hidden');
    showView('home');
}

function closeMenu() {
    ui.menuOpen = false;
    el.menu.classList.add('hidden');
    document.activeElement && document.activeElement.blur();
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

function menuAction(btn) {
    if (btn.dataset.go) return showView(btn.dataset.go);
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
        case 'scan': post('scanToggle'); closeMenu(); break;
        case 'joinChannel': joinTyped(); break;
        case 'saveNick': saveNick(); break;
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
    }
}

document.querySelectorAll('[data-key]').forEach((btn) => {
    btn.addEventListener('click', () => { click(); pressKey(btn.dataset.key); });
});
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
        e.preventDefault();
        const p = boxFor(node);
        drag = { node, p, mx: e.clientX, my: e.clientY, x: p.x, y: p.y };
        node.classList.add('drag');
    });
    node.addEventListener('wheel', (e) => {
        if (!ui.layoutMode) return;
        e.preventDefault();
        const p = boxFor(node);
        p.s = clampS((p.s || 1) + (e.deltaY < 0 ? 0.05 : -0.05));
        applyScale();
        showSize(node, p.s);
    }, { passive: false });
});

window.addEventListener('mousemove', (e) => {
    if (!drag) return;
    drag.p.x = drag.x + (e.clientX - drag.mx) / window.innerWidth;
    drag.p.y = drag.y + (e.clientY - drag.my) / window.innerHeight;
    placeBox(drag.node, drag.p);
    showSize(drag.node, drag.p.s || 1);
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
    renderScreen();
    el.radio.classList.add('open');
    applyScale();
}

function closeRadio() {
    ui.open = false;
    if (ui.layoutMode) return;
    closeMenu();
    cancelEntry();
    holdCancel();
    el.radio.classList.remove('open');
}

window.addEventListener('keydown', (e) => {
    if (ui.layoutMode) {
        if (e.key === 'Escape' || e.key === 'Enter' || e.key === cfg.openKey) { e.preventDefault(); exitLayout(); }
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
            if (cfg.layout && typeof cfg.layout === 'object') {
                ui.layout = { radio: cfg.layout.radio || null, hud: cfg.layout.hud || null };
            }
            applyScale();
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
        case 'screen':
            ui.screen = data;
            renderScreen();
            updateStatic();
            break;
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
            renderHud();
            placeBox(el.hud, ui.layout.hud);
            renderRx();
            updateStatic();
            break;
        }
        case 'talking':
            setTalking(data.id, !!data.talking, Number(data.static) || 0);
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
