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
};

const $ = (id) => document.getElementById(id);
const el = {
    hud: $('hud'), hudCh: $('hud-ch'), hudLabel: $('hud-label'), hudLock: $('hud-lock'),
    hudStatus: $('hud-status'), hudList: $('hud-list'),
    radio: $('radio'), screen: $('screen'), lcd: $('lcd'),
    lcdCh: $('lcd-ch'), lcdLabel: $('lcd-label'), lcdCs: $('lcd-cs'), lcdVol: $('lcd-vol'), lcdRx: $('lcd-rx'),
    lcdEnc: $('lcd-enc'), led: $('led'), tagUnit: $('tag-unit'), tagNet: $('tag-net'), tagSn: $('tag-sn'),
    lcdBars: $('lcd-bars'), lcdTower: $('lcd-tower'), hudBars: $('hud-bars'),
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

/* ---------- LCD ---------- */
function renderScreen() {
    const s = ui.screen;
    el.lcd.classList.toggle('off', !s.power);
    el.lcd.classList.toggle('pending', !!s.pending);
    el.lcdCh.textContent = s.power ? `CH ${padChannel(s.channel)}` : 'CH --';
    el.lcdLabel.textContent = s.power ? (s.label || '').toUpperCase() : 'OFF';
    el.lcdCs.textContent = (s.callsign || '').toUpperCase();
    el.lcdVol.textContent = `VOL ${s.volume}`;
    el.lcdEnc.classList.toggle('hidden', !(s.power && s.encrypted));
    if (s.tagUnit) el.tagUnit.textContent = s.tagUnit;
    if (s.tagNet) el.tagNet.textContent = s.tagNet;
    if (s.tagSn) el.tagSn.textContent = s.tagSn;
    renderRx();
}

function renderLed() {
    const selfId = ui.hud.selfId;
    let mode = '';
    if (ui.screen.power && !ui.signal.cutOff) {
        if (ui.talking.has(selfId)) mode = 'tx';
        else if ([...ui.talking].some((id) => id !== selfId)) mode = 'rx';
    }
    el.led.classList.toggle('tx', mode === 'tx');
    el.led.classList.toggle('rx', mode === 'rx');
}

function renderRx() {
    renderLed();
    if (!ui.screen.power) { el.lcdRx.textContent = ''; return; }
    if (ui.signal.cutOff) { el.lcdRx.textContent = 'NO SIGNAL'; return; }
    const selfId = ui.hud.selfId;
    if (ui.talking.has(selfId)) {
        el.lcdRx.textContent = 'TX';
        return;
    }
    for (let i = ui.talkOrder.length - 1; i >= 0; i--) {
        const id = ui.talkOrder[i];
        if (id === selfId || !ui.talking.has(id)) continue;
        const m = memberById(id);
        if (m) {
            el.lcdRx.textContent = `RX: ${(m.callsign || m.name).toUpperCase()}`;
            return;
        }
    }
    el.lcdRx.textContent = 'RX: --';
}

/* ---------- HUD ---------- */
function renderHud() {
    const h = ui.hud;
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
    setBars(el.lcdBars, g.bars);
    setBars(el.hudBars, g.bars);
    el.hudBars.classList.toggle('hidden', !g.enabled);
    el.lcdBars.classList.toggle('hidden', !g.enabled);
    const nosvc = g.enabled && g.bars === 0;
    el.lcd.classList.toggle('nosvc', nosvc);
    el.lcdTower.textContent = !g.enabled ? '' : nosvc ? 'NO SVC' : `TWR ${g.tower || '--'}`;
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
function showView(name) {
    el.menu.querySelectorAll('.menu-view').forEach((v) => v.classList.toggle('hidden', v.dataset.view !== name));
    if (name === 'channel') {
        el.inChannel.value = '';
        setTimeout(() => el.inChannel.focus(), 0);
    } else if (name === 'nickname') {
        el.inNick.value = '';
        setTimeout(() => el.inNick.focus(), 0);
    }
}

function openMenu() {
    ui.menuOpen = true;
    el.menu.classList.remove('hidden');
    el.screen.classList.add('menu-open');
    showView('home');
}

function closeMenu() {
    ui.menuOpen = false;
    el.menu.classList.add('hidden');
    el.screen.classList.remove('menu-open');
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

el.inChannel.addEventListener('input', () => {
    el.inChannel.value = el.inChannel.value.replace(/[^0-9.,]/g, '');
});

el.menu.addEventListener('click', (e) => {
    const btn = e.target.closest('button');
    if (!btn) return;
    click();
    if (btn.dataset.go) return showView(btn.dataset.go);
    switch (btn.dataset.action) {
        case 'back': closeMenu(); break;
        case 'power': post('powerOff'); closeMenu(); break;
        case 'joinChannel': joinTyped(); break;
        case 'saveNick': saveNick(); break;
    }
});

el.inChannel.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); click(); joinTyped(); } });
el.inNick.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); click(); saveNick(); } });

/* ---------- keys ---------- */
document.querySelectorAll('[data-key]').forEach((btn) => {
    btn.addEventListener('click', () => {
        click();
        switch (btn.dataset.key) {
            case 'chUp': post('chUp'); break;
            case 'chDown': post('chDown'); break;
            case 'volUp': post('volUp'); break;
            case 'volDown': post('volDown'); break;
            case 'list': post('toggleList'); break;
            case 'menu': ui.menuOpen ? closeMenu() : openMenu(); break;
            case 'emergency': post('emergency'); break;
        }
    });
});

/* ---------- open / close ---------- */
function openRadio(screen) {
    if (screen) ui.screen = screen;
    ui.open = true;
    renderScreen();
    el.radio.classList.add('open');
}

function closeRadio() {
    ui.open = false;
    closeMenu();
    el.radio.classList.remove('open');
}

window.addEventListener('keydown', (e) => {
    if (!ui.open) return;
    if (e.key === 'Escape') {
        e.preventDefault();
        if (ui.menuOpen) { closeMenu(); return; }
        post('close');
    } else if (e.key === cfg.openKey) {
        e.preventDefault();
        post('close');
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
            if (cfg.scale) document.documentElement.style.setProperty('--s', String(cfg.scale));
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
