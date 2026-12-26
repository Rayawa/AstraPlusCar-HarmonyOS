// Run with Node and the TypeScript compiler bundled with the HarmonyOS SDK.
// Executes the actual parser/control methods with simulated network timing.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const ts = require(process.env.ARKTS_TYPESCRIPT ||
  '/Users/raychen/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const root = path.resolve(__dirname, '../entry/src/main/ets');
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
const deferred = () => {
  let resolve;
  const promise = new Promise(done => { resolve = done; });
  return { promise, resolve };
};
const Empty = class {};
function load(source, name, modules = {}, logger = console) {
  const output = ts.transpileModule(source, {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
  }).outputText;
  const context = { exports: {}, console: logger, Date, Math, Number, String, Uint8Array, ArrayBuffer,
    TouchType: { Down: 0, Up: 1, Move: 2, Cancel: 3 },
    setTimeout, clearTimeout, setInterval, clearInterval, NavPathStack: Empty, Scroller: Empty,
    require: id => modules[id] || new Proxy({}, { get: () => Empty }) };
  vm.runInNewContext(output + `\nexports.TestClass = ${name};`, context);
  return context.exports.TestClass;
}
const Parser = load(fs.readFileSync(path.join(root, 'services/MjpegParser.ets'), 'utf8'), 'MjpegParser');
const PhoneApi = load(fs.readFileSync(path.join(root, 'services/PhoneApi.ets'), 'utf8'), 'PhoneApi');
const activity = JSON.parse(fs.readFileSync(path.join(root, 'services/room_activity.json'), 'utf8'));
const RoomMap = load(fs.readFileSync(path.join(root, 'services/RoomMap.ets'), 'utf8'), 'RoomMap',
  { './room_activity.json': { default: activity } });
const MapLayout = load(fs.readFileSync(path.join(root, 'services/MapLayout.ets'), 'utf8'), 'MapLayout',
  { './RoomMap': { RoomMap } });
assert.equal(new PhoneApi().streamUrl(15), 'http://192.168.8.204:8080/api/v1/camera/stream.mjpg?fps=15');
assert.equal(new PhoneApi().frameUrl(), 'http://192.168.8.204:8080/api/v1/camera/frame.jpg');
assert.equal(new PhoneApi().streamUrl(30, 12), 'http://192.168.8.204:8080/api/v1/camera/stream.mjpg?fps=30&frames=12');
function part(jpeg) {
  return Buffer.concat([Buffer.from(`--frame\r\nContent-Type: image/jpeg\r\nContent-Length: ${jpeg.length}\r\n\r\n`),
    jpeg, Buffer.from('\r\n')]);
}
const arrayBuffer = bytes => Uint8Array.from(bytes).buffer;
function testParser() {
  const jpeg = Buffer.from([255, 216, 13, 10, 13, 10, 12, 255, 217]);
  const wire = part(jpeg);
  for (let split = 1; split < wire.length; split++) {
    const parser = new Parser();
    const first = parser.push(arrayBuffer(wire.subarray(0, split)));
    const second = parser.push(arrayBuffer(wire.subarray(split)));
    assert.deepEqual(Buffer.from(second || first), jpeg);
  }
  const parser = new Parser();
  let latest;
  for (const byte of wire) { latest = parser.push(arrayBuffer([byte])) || latest; }
  assert.deepEqual(Buffer.from(latest), jpeg);
  const newer = Buffer.from([255, 216, 2, 255, 217]);
  assert.deepEqual(Buffer.from(parser.push(arrayBuffer(Buffer.concat([wire, part(newer)])))), newer);
  assert.throws(() => new Parser().push(arrayBuffer(Buffer.from(
    '--frame\r\nContent-Type: image/jpeg\r\nContent-Length: 2000000\r\n\r\n'))));
  parser.reset();
  assert.deepEqual(Buffer.from(parser.push(arrayBuffer(wire))), jpeg);
}
const indexSource = fs.readFileSync(path.join(root, 'pages/Index.ets'), 'utf8')
  .split('  @Builder')[0].replace(/@Entry\s*|@Component\s*|@State\s*/g, '')
  .replace('struct Index', 'class Index') + '\n}';
const RadarPresentation = load(fs.readFileSync(path.join(root, 'services/RadarPresentation.ets'), 'utf8'),
  'RadarPresentation');
const vibrations = [];
function hapticPlayer(overrides = {}, logs = []) {
  return load(fs.readFileSync(path.join(root, 'services/Haptics.ets'), 'utf8'), 'Haptics', {
    '@kit.SensorServiceKit': { vibrator: {
      getVibratorInfoSync: () => [{}], isSupportEffectSync: () => true,
      startVibration: () => {}, ...overrides
    } }
  }, { ...console, error: (...args) => logs.push(args), warn: (...args) => logs.push(args) });
}
let hardwareQueries = 0;
const effectQueries = [];
const Haptics = hapticPlayer({
  getVibratorInfoSync: () => { hardwareQueries++; return [{}]; },
  isSupportEffectSync: effect => { effectQueries.push(effect); return true; },
  startVibration: (effect, attributes, callback) => {
    vibrations.push({ effect, attributes });
    callback();
  }
});
const RadarHaptics = load(fs.readFileSync(path.join(root, 'services/RadarHaptics.ets'), 'utf8'), 'RadarHaptics', {
  './Haptics': { Haptics }
});
const savedConnection = new Map();
let preferenceFlushes = 0;
const connectionPreferences = {
  getSync: (key, fallback) => savedConnection.get(key) ?? fallback,
  putSync: (key, value) => savedConnection.set(key, value),
  flush: async () => { preferenceFlushes++; }
};
const Index = load(indexSource, 'Index', {
  '../services/PhoneApi': { PhoneApi },
  '../services/RoomMap': { RoomMap },
  '../services/RadarPresentation': { RadarPresentation },
  '../services/Haptics': { Haptics },
  '../services/RadarHaptics': { RadarHaptics },
  '@kit.ArkData': { preferences: { getPreferencesSync: () => connectionPreferences } },
  '@kit.PerformanceAnalysisKit': { hilog: { debug: () => {}, info: () => {}, warn: () => {} } }
});

function testRadarReadings() {
  const lidar = { status: 'scanning', health: 'OK', points: 1000, age_seconds: 0.2,
    front_nearest_mm: 100, sector_90_mm: 501, sector_180_mm: 200, sector_270_mm: 50 };
  const radar = RadarPresentation.read(lidar);
  assert.equal(radar.frontMm, 100);
  assert.equal(radar.leftMm, 50, 'valid readings below 100 mm are never clamped or dropped');
  assert.equal(radar.rightMm, 501);
  assert.equal(RadarPresentation.distanceText(100, true), '0.10 m');
  assert.equal(RadarPresentation.distanceText(50, true), '0.05 m');
  assert.equal(RadarPresentation.distanceText(1, true), '<0.01 m');
  assert.equal(RadarPresentation.distanceText(null, true), '未测得');
  assert.equal(RadarPresentation.distanceText(100, false), '未就绪');
  assert.equal(RadarPresentation.rawText(100), '100 mm');
  for (const [mm, expected] of [[50, 3], [100, 3], [200, 3], [200.25, 2], [500, 2], [500.25, 1]]) {
    assert.equal(RadarPresentation.level(mm, true), expected, `threshold for ${mm} mm`);
  }
  for (const invalid of [null, undefined, 0, -1, NaN, Infinity, '100']) {
    assert.equal(RadarPresentation.validDistance(invalid), null);
    assert.equal(RadarPresentation.level(invalid, true), 0, 'missing readings never imply clear space');
  }
  for (const patch of [{ age_seconds: 2.5 }, { age_seconds: NaN }, { age_seconds: -1 },
    { status: 'stale' }, { status: 'waiting' }, { health: 'error' }, { points: 0 }]) {
    const unavailable = RadarPresentation.read({ ...lidar, ...patch });
    assert.equal(unavailable.ready, false);
    assert.equal(unavailable.frontMm, null);
  }
  assert.equal(RadarPresentation.read({ ...lidar, age_seconds: undefined }).ready, true,
    'older servers without age metadata remain compatible');
  const p = page(apiMock());
  p.applyStatus({ speed: 40, camera: { status: 'live' }, lidar });
  assert.equal(p.frontMm, 100);
  assert.equal(p.sector270Mm, 50);
  assert.equal(p.radarFreshness, '最近扫描 0.2 秒前');
  p.applyStatus({ speed: 40, camera: { status: 'live' }, lidar: { ...lidar, status: 'stale' } });
  assert.equal(p.lidarReady, false);
  assert.equal(p.frontMm, null);
  assert.equal(p.radarFreshness, '暂无新鲜扫描');
}
function testHapticsPresets() {
  vibrations.length = 0;
  Haptics.soft();
  Haptics.hard();
  RadarHaptics.warning();
  RadarHaptics.danger();
  assert.deepEqual(vibrations.map(v => [v.effect.effectId, v.effect.count, v.effect.intensity]), [
    ['haptic.effect.soft', 1, 50], ['haptic.effect.hard', 1, 50],
    ['haptic.effect.soft', 1, 20], ['haptic.effect.hard', 1, 65]
  ], 'button and radar feedback each have independently defined presets');
  assert.ok(vibrations.every(v => v.attributes.usage === 'touch'));
  assert.equal(hardwareQueries, 1, 'hardware support is cached');
  assert.deepEqual(effectQueries, ['haptic.effect.soft', 'haptic.effect.hard'], 'effect support is cached');

  let started = 0;
  let noHardwareQueries = 0;
  const noHardware = hapticPlayer({
    getVibratorInfoSync: () => { noHardwareQueries++; return []; },
    isSupportEffectSync: () => { throw new Error('effects must not be queried without hardware'); },
    startVibration: () => { started++; }
  });
  noHardware.soft();
  noHardware.hard();
  assert.equal(started, 0, 'devices without a vibrator skip feedback');
  assert.equal(noHardwareQueries, 1, 'missing hardware is cached too');

  const unsupportedLogs = [];
  let unsupportedQueries = 0;
  const unsupported = hapticPlayer({
    isSupportEffectSync: effect => { unsupportedQueries++; return effect === 'haptic.effect.hard'; },
    startVibration: () => { started++; }
  }, unsupportedLogs);
  unsupported.soft();
  unsupported.soft();
  unsupported.hard();
  assert.equal(started, 1, 'one unsupported effect does not block other supported effects');
  assert.equal(unsupportedQueries, 2, 'unsupported effects are not repeatedly queried');
  assert.equal(unsupportedLogs.length, 1, 'unsupported effects are reported once');

  const failure = Object.assign(new Error('mock vibration failure'), { code: 801 });
  for (const overrides of [
    { getVibratorInfoSync: () => { throw failure; } },
    { isSupportEffectSync: () => { throw failure; } },
    { startVibration: () => { throw failure; } },
    { startVibration: (effect, attributes, callback) => callback(failure) }
  ]) {
    const logs = [];
    const player = hapticPlayer(overrides, logs);
    assert.doesNotThrow(() => player.soft(), 'vibration failures never interrupt the calling action');
    assert.equal(logs.length, 1, 'hardware, effect and vibration failures are logged');
  }
}
async function testRadarHaptics() {
  const p = page(apiMock());
  vibrations.length = 0;
  const update = (front, left, right, patch = {}) => p.applyStatus({
    speed: 40, camera: { status: 'live' }, lidar: {
      status: 'scanning', health: 'OK', points: 1000, age_seconds: 0.2,
      front_nearest_mm: front, sector_270_mm: left, sector_90_mm: right, ...patch
    }
  });
  const effects = () => vibrations.map(v => v.effect.effectId);
  update(501, 501, 501);
  assert.equal(vibrations.length, 0, 'safe distances do not vibrate');
  update(500, 501, 501);
  assert.deepEqual(effects(), ['haptic.effect.soft'], 'front entering orange gives a light pulse');
  update(300, 501, 501);
  assert.equal(vibrations.length, 1, 'polling within the same color does not repeat feedback');
  update(300, 500, 501);
  assert.equal(vibrations.length, 2, 'left entering orange still alerts while front is orange');
  update(200, 400, 501);
  assert.equal(effects().at(-1), 'haptic.effect.hard', 'orange to red gives stronger feedback');
  update(100, 400, 200);
  assert.equal(vibrations.length, 4, 'right entering red still alerts while front is already red');
  update(50, 350, 150);
  assert.equal(vibrations.length, 4, 'steady red and orange readings do not repeat feedback');
  update(201, 350, 150);
  assert.equal(effects().at(-1), 'haptic.effect.soft', 'red to orange gives the orange pulse');
  update(501, 501, 501);
  assert.equal(vibrations.length, 5, 'leaving the warning range does not vibrate');
  update(500, 500, 500);
  assert.equal(vibrations.length, 6, 'simultaneous orange entries produce one pulse');
  update(501, 501, 501);
  update(500, 200, 200);
  assert.equal(vibrations.length, 7, 'simultaneous orange and red entries produce one pulse');
  assert.equal(effects().at(-1), 'haptic.effect.hard', 'red takes priority for simultaneous entries');
  const soft = vibrations.find(v => v.effect.effectId === 'haptic.effect.soft');
  const hard = vibrations.find(v => v.effect.effectId === 'haptic.effect.hard');
  assert.ok(hard.effect.intensity > soft.effect.intensity, 'red has a larger vibration intensity');
  assert.equal(soft.effect.intensity, 20, 'orange uses the dedicated radar amplitude');
  assert.equal(hard.effect.intensity, 65, 'red uses the dedicated radar amplitude');
  assert.ok(vibrations.every(v => v.effect.count === 1), 'each entry is a single pulse');
  for (const patch of [{ age_seconds: 2.5 }, { status: 'stale' }, { health: 'error' }, { points: 0 }]) {
    update(100, 100, 100, patch);
    assert.equal(vibrations.length, 7, 'unavailable radar never vibrates');
  }
  update(null, 0, -1);
  assert.equal(vibrations.length, 7, 'missing and invalid echoes never vibrate');
  update(200, 501, 501);
  assert.equal(vibrations.length, 8, 'a first valid dangerous reading alerts');
  p.isLandscape = true;
  update(200, 501, 501);
  assert.equal(vibrations.length, 8, 'orientation changes do not retrigger a steady warning');
  p.disconnect();
  await p.connectionCleanup;
  assert.equal(vibrations.length, 8, 'disconnect itself does not vibrate');
  p.connected = true;
  update(200, 501, 501);
  assert.equal(vibrations.length, 9, 'a new connection alerts again for its first dangerous reading');
  assert.deepEqual(p.api.calls, [], 'radar feedback never sends vehicle commands');
}
const padSource = fs.readFileSync(path.join(root, 'components/LandscapeControlPad.ets'), 'utf8')
  .split('  @Builder')[0].replace(/@Component\s*|@Prop\s*|@State\s*/g, '')
  .replace('struct LandscapeControlPad', 'class LandscapeControlPad') + '\n}';
const Pad = load(padSource, 'LandscapeControlPad');
const driveSource = fs.readFileSync(path.join(root, 'components/DriveControls.ets'), 'utf8')
  .split('  @Builder')[0].replace(/@Component\s*|@Prop\s*|@State\s*/g, '')
  .replace('struct DriveControls', 'class DriveControls') + '\n}';
const DrivePad = load(driveSource, 'DriveControls', {
  '../services/Haptics': { Haptics: { soft: () => {} } }
});

async function testPadRelease() {
  for (const [Control, front, right] of [[Pad, [90, 20], [160, 90]], [DrivePad, [176, 30], [265, 122]]]) {
    const pad = new Control();
    pad.connected = true;
    const calls = [];
    pad.onStart = key => calls.push(['start', key]);
    pad.onEnd = key => calls.push(['end', key]);
    const touch = (type, point, id = 1) => pad.touchPad({ type,
      changedTouches: [{ id, x: point[0], y: point[1] }] });
    for (const release of [1, 3]) {
      calls.length = 0;
      touch(0, front);
      assert.equal(pad.touchingKey, 'w', 'press feedback starts with the gesture');
      touch(1, front, 2);
      assert.equal(pad.touchingKey, 'w', 'an unrelated finger cannot release this control');
      touch(release, front);
      assert.deepEqual(calls, [['start', 'w'], ['end', 'w']], 'release/cancel ends motion synchronously');
      assert.equal(pad.touchingKey, '');
    }
    calls.length = 0;
    touch(0, front);
    pad.aboutToDisappear();
    assert.deepEqual(calls, [['start', 'w'], ['end', 'w']], 'removing a held pad ends motion');
    assert.equal(pad.touchingKey, '');
    calls.length = 0;
    touch(0, front);
    touch(2, right);
    assert.deepEqual(calls, [['start', 'w'], ['end', 'w']], 'zone changes stop before waiting for the next direction');
    pad.aboutToDisappear();
    await delay(160);
    assert.deepEqual(calls, [['start', 'w'], ['end', 'w']], 'removal cancels the pending direction switch');
    assert.equal(pad.touchingKey, '');
    assert.equal(pad.trackingId, -1);
  }
}

function testLandscapeMapping() {
  const pad = new Pad();
  pad.drive = false;
  for (const [x, y, key] of [[20, 90, 'q'], [160, 90, 'e'], [90, 20, 'left'], [90, 160, 'right']]) {
    assert.equal(pad.zoneAt(x, y), key);
  }
  assert.equal(pad.zoneAt(90, 90), 'center');
  pad.drive = true;
  for (const [x, y, key] of [[20, 90, 'a'], [160, 90, 'd'], [90, 20, 'w'], [90, 160, 's']]) {
    assert.equal(pad.zoneAt(x, y), key);
  }
}
function page(api) {
  const p = new Index();
  p.api = api;
  p.connected = true;
  p.previewReady = true;
  p.networkRoute = { bind: async () => true, release: async () => {} };
  p.cameraStream = { start: () => {}, stop: () => {} };
  p.mapSecondaryStream = { start: () => {}, stop: () => {} };
  p.toasts = [];
  p.getUIContext = () => ({ getHostContext: () => ({}),
    getPromptAction: () => ({ showToast: toast => p.toasts.push(toast.message) }) });
  return p;
}
function apiMock() {
  const calls = [];
  let sessions = 0;
  const api = {
    cancelVoiceParse: () => {},
    calls,
    session: async () => { const sid = `s${++sessions}`; calls.push(['session', sid]); return { sessionId: sid }; },
    command: async (sid, seq, id, key) => { calls.push(['command', sid, seq, id, key]); return { speed: 40 }; },
    speed: async (sid, seq, id, speed) => { calls.push(['speed', sid, seq, id, speed]); return { speed }; },
    stop: async sid => { calls.push(['stop', sid]); return { speed: 40 }; },
    renew: async (sid, id) => { calls.push(['renew', sid, id]); return { speed: 40 }; }
  };
  return api;
}
async function testHeldSpeed() {
  const api = apiMock();
  const p = page(api);
  await p.beginAction('w', true);
  const motionId = p.commandId;
  p.changeSpeed(60);
  await delay(70);
  p.changeSpeed(65);
  await delay(70);
  assert.equal(p.speed, 65, 'speed applies while dragging and holding motion');
  assert.equal(p.activeKey, 'w');
  assert.equal(p.commandId, motionId);
  await p.renew(p.controlGeneration);
  assert.ok(api.calls.some(c => c[0] === 'renew' && c[2] === motionId));
  assert.equal(api.calls.filter(c => c[0] === 'session').length, 1);
  assert.equal(api.calls.filter(c => c[0] === 'command').length, 1);
  p.endAction('w');
  p.clearTimers();
}
async function testSpeedWhileStarting() {
  const api = apiMock();
  const pending = deferred();
  api.command = async (...args) => { api.calls.push(['command', ...args]); return pending.promise; };
  const p = page(api);
  const begin = p.beginAction('left', true);
  await delay(0);
  p.changeSpeed(70);
  await delay(140);
  assert.equal(api.calls.filter(c => c[0] === 'speed').length, 0);
  pending.resolve({ speed: 40 });
  await begin;
  await delay(0);
  assert.equal(p.speed, 70);
  assert.equal(p.activeKey, 'left');
  assert.equal(api.calls.filter(c => c[0] === 'session').length, 1);
  p.endAction('left');
  p.clearTimers();
}
async function testCancelledSessionOpening() {
  const api = apiMock();
  const pending = deferred();
  let opens = 0;
  api.session = async () => ++opens === 1 ? pending.promise : { sessionId: 'new' };
  const p = page(api);
  p.speedDesired = 55;
  const speed = p.flushSpeed();
  await delay(0);
  const begin = p.beginAction('e', true);
  await delay(0);
  assert.equal(opens, 1, 'new gesture waits for prior session creation');
  pending.resolve({ sessionId: 'old' });
  await Promise.all([speed, begin]);
  await delay(0);
  assert.equal(opens, 2);
  assert.ok(api.calls.some(c => c[0] === 'stop' && c[1] === 'old'));
  assert.ok(!api.calls.some(c => c[0] === 'speed' && c[1] === 'old'));
  assert.equal(p.sessionId, 'new');
  assert.equal(p.activeKey, 'e');
  p.endAction('e');
  p.clearTimers();
}
async function testLateSpeedAfterStop() {
  const api = apiMock();
  const pending = deferred();
  api.speed = async (...args) => { api.calls.push(['speed', ...args]); return pending.promise; };
  const p = page(api);
  await p.beginAction('q', true);
  p.speedDesired = 75;
  const speed = p.flushSpeed();
  await delay(0);
  p.endAction('q');
  p.connected = false;
  pending.resolve({ speed: 75 });
  await speed;
  assert.equal(p.speed, 40);
  assert.equal(p.activeKey, '');
  assert.equal(p.sessionId, '');
  assert.equal(api.calls.filter(c => c[0] === 'command').length, 1);
  p.clearTimers();
}
async function testRouteBeforeStream() {
  const api = apiMock();
  const events = [];
  api.setBaseUrl = () => true;
  api.streamUrl = () => 'http://car/api/v1/camera/stream.mjpg';
  api.frameUrl = () => 'http://car/api/v1/camera/frame.jpg';
  api.status = async () => {
    events.push('status');
    return { mode: 'phone', speed: 40, camera: { status: 'live' },
      lidar: { points: 10, status: 'scanning', health: 'OK' } };
  };
  const p = page(api);
  p.connected = false;
  p.networkRoute = { bind: async () => { events.push('bind'); }, release: async () => {} };
  p.cameraStream = { start: () => { events.push('stream'); }, stop: () => {} };
  await p.connect();
  assert.deepEqual(events, ['bind', 'status', 'stream']);
  p.disconnect();
  p.clearTimers();
}
function withConnection(api) {
  api.setBaseUrl = () => true;
  api.streamUrl = () => 'http://car/api/v1/camera/stream.mjpg';
  api.frameUrl = () => 'http://car/api/v1/camera/frame.jpg';
  api.status = async () => ({ bootId: 'boot1', mode: 'phone', speed: 40, moving: false,
    camera: { status: 'live' }, lidar: { points: 10, status: 'scanning', health: 'OK' } });
  return api;
}
async function testStreamRecoveryNeverResumesMotion() {
  const api = withConnection(apiMock());
  const p = page(api);
  let frame, failure, starts = 0;
  const previews = [];
  p.connected = false;
  p.cameraStream.start = (url, onFrame, onRate, onFailure, framePreview) => {
    starts++; frame = onFrame; failure = onFailure;
    previews.push([url, framePreview]);
  };
  await p.connect();
  p.showUnavailable = () => {};
  await p.beginAction('w', true);
  assert.equal(api.calls.filter(c => c[0] === 'command').length, 0, 'no motion without a fresh frame');
  frame({});
  await p.beginAction('w', true);
  const oldSession = p.sessionId;
  failure('test video stall');
  assert.deepEqual(previews[0], ['http://car/api/v1/camera/stream.mjpg', true],
    'the first connection still uses bounded MJPEG segments');
  assert.equal(p.activeKey, '');
  assert.equal(p.pressedKey, '');
  assert.equal(p.previewReady, false);
  await delay(560);
  assert.equal(starts, 2, 'stream recovers automatically');
  assert.deepEqual(previews[1], ['http://car/api/v1/camera/stream.mjpg', true]);
  assert.equal(p.connected, true);
  assert.equal(p.previewReady, false);
  assert.ok(api.calls.some(c => c[0] === 'stop' && c[1] === oldSession));
  frame({});
  assert.equal(api.calls.filter(c => c[0] === 'command').length, 1, 'old gesture never replays');
  failure('second stall');
  p.onPageHide();
  await delay(560);
  assert.equal(starts, 2, 'background cancels recovery');
  assert.equal(p.reconnectTimer, -1);
  await p.connectionCleanup;
}
async function testLateStatusCannotAffectNewConnection() {
  const api = withConnection(apiMock());
  const p = page(api);
  p.bootId = 'boot1';
  const pending = deferred();
  let polls = 0;
  api.status = () => { polls++; return pending.promise; };
  const oldPoll = p.pollStatus();
  await p.pollStatus();
  assert.equal(polls, 1, 'status polling never overlaps in one connection');
  p.disconnect();
  p.connected = true;
  p.speed = 55;
  pending.resolve({ bootId: 'old-boot', mode: 'phone', speed: 10,
    camera: { status: 'live' }, lidar: { points: 1, status: 'scanning', health: 'OK' } });
  await oldPoll;
  assert.equal(p.connected, true, 'old boot ID cannot disconnect a new connection');
  assert.equal(p.speed, 55, 'late status cannot overwrite a new connection');
  p.disconnect();
  await p.connectionCleanup;
}

async function testRecoverySurvivesEarlyServerRefusal() {
  const api = withConnection(apiMock());
  const healthyStatus = api.status;
  const p = page(api);
  let frame, failure, starts = 0;
  p.connected = false;
  p.cameraStream.start = (_url, onFrame, _onRate, onFailure) => {
    starts++; frame = onFrame; failure = onFailure;
  };
  try {
    await p.connect();
    frame({});
    await p.beginAction('w', true);
    const oldSession = p.sessionId;
    let probes = 0;
    api.status = async () => {
      if (++probes === 1) { throw new Error('server restarting'); }
      return healthyStatus();
    };
    failure('service unavailable');
    await delay(560);
    assert.equal(probes, 1);
    assert.equal(p.connected, false, 'failed first retry keeps controls offline');
    assert.ok(p.reconnectTimer >= 0, 'server startup gets another bounded chance');
    assert.ok(api.calls.some(c => c[0] === 'stop' && c[1] === oldSession));
    await delay(2200);
    assert.equal(starts, 2, 'preview opens when the server is ready after initial refusal');
    assert.equal(p.connected, true);
    assert.equal(p.previewReady, false);
    frame({});
    assert.equal(p.reconnectAttempt, 0, 'fresh video ends the recovery episode');
    assert.equal(api.calls.filter(c => c[0] === 'command').length, 1, 'held command is never replayed');
  } finally { p.onPageHide(); await p.connectionCleanup; }
}

async function testRecoveryExhaustsAndManualFailuresDoNotLoop() {
  const api = withConnection(apiMock());
  const p = page(api);
  let frame, failure;
  p.connected = false;
  p.cameraStream.start = (_url, onFrame, _onRate, onFailure) => { frame = onFrame; failure = onFailure; };
  try {
    await p.connect();
    frame({});
    let probes = 0;
    api.status = async () => { probes++; throw new Error('server remains offline'); };
    failure('offline');
    await delay(560);
    assert.equal(probes, 1);
    await delay(2100);
    assert.equal(probes, 2);
    await delay(4100);
    assert.equal(probes, 3, 'recovery has a finite request bound');
    assert.equal(p.connectionWanted, false);
    assert.equal(p.reconnectTimer, -1);
    assert.equal(p.connected, false);
    assert.match(p.message, /请手动连接/);
    await delay(600);
    assert.equal(probes, 3, 'exhaustion does not schedule an endless loop');
    await p.connect();
    await delay(600);
    assert.equal(probes, 4, 'manual connection failure never starts automatic recovery');
    assert.equal(p.reconnectTimer, -1);
  } finally { p.onPageHide(); await p.connectionCleanup; }
}

async function testBackgroundCancelsLaterRecoveryAttempt() {
  const api = withConnection(apiMock());
  const p = page(api);
  let frame, failure;
  p.connected = false;
  p.cameraStream.start = (_url, onFrame, _onRate, onFailure) => { frame = onFrame; failure = onFailure; };
  try {
    await p.connect();
    frame({});
    let probes = 0;
    api.status = async () => { probes++; throw new Error('server restarting'); };
    failure('offline');
    await delay(560);
    assert.equal(probes, 1);
    p.onPageHide();
    await delay(2200);
    assert.equal(probes, 1, 'background cancels the pending later retry');
    assert.equal(p.reconnectTimer, -1);
    assert.equal(p.connectionWanted, false);
  } finally { p.onPageHide(); await p.connectionCleanup; }
}
async function testCancelWhileBinding() {
  const api = withConnection(apiMock());
  const p = page(api);
  p.connected = false;
  const pending = deferred();
  const events = [];
  p.networkRoute.bind = async () => { events.push('bind'); await pending.promise; };
  p.networkRoute.release = async () => { events.push('release'); };
  const connecting = p.connect();
  await delay(0);
  p.disconnect();
  pending.resolve();
  await connecting;
  await p.connectionCleanup;
  assert.equal(p.connected, false);
  assert.deepEqual(events, ['bind', 'release'], 'binding is released after a cancelled open finishes');
}
function testMapCalibration() {
  for (const point of [{ x: 0, y: 0 }, { x: 5.5, y: 2.5 }, { x: -1, y: 6 }]) {
    const image = RoomMap.toImage(point);
    const roundTrip = RoomMap.fromImage(image.x, image.y);
    assert.ok(Math.abs(roundTrip.x - point.x) < 1e-9);
    assert.ok(Math.abs(roundTrip.y - point.y) < 1e-9);
  }
  assert.ok(RoomMap.toImage({ x: 0, y: 1 }).y < RoomMap.toImage({ x: 0, y: 0 }).y);
  assert.equal(RoomMap.validPose({ x: 5, y: 2, yaw: 0, age_ms: 1500 }), true);
  assert.equal(RoomMap.validPose({ x: 5, y: 2, yaw: 0, age_ms: 1501 }), false);
  assert.equal(RoomMap.validPose({ x: NaN, y: 2, yaw: 0, age_ms: 0 }), false);
  assert.equal(new PhoneApi().streamUrl(30, 12, 'orange_pi'),
    'http://192.168.8.204:8080/api/v1/camera/stream.mjpg?fps=30&frames=12&source=orange_pi');
  assert.equal(new PhoneApi().frameUrl('astra'),
    'http://192.168.8.204:8080/api/v1/camera/frame.jpg?source=astra');
  assert.equal(RoomMap.holes.length, 0);
  for (const point of [{ x: 1.7, y: 5.85 }, { x: 2.3, y: 5 }, { x: 4.3, y: 5.2 },
    { x: 2.6, y: 4.2 }, { x: 3.9, y: 3.9 }, { x: 2.6, y: 2.8 },
    { x: 6.4, y: 2.2 }, { x: 1.45, y: 2 }, { x: 0.65, y: 1.5 },
    { x: 3.95, y: 0.7 }, { x: 7.55, y: 0.75 }]) {
    assert.equal(RoomMap.isActivityPoint(point), true);
  }
  assert.equal(RoomMap.isActivityPoint({ x: 4.4, y: 3.8 }), false, 'diagonal obstacle boundary');
  assert.equal(RoomMap.isActivityPoint({ x: 1.5, y: 6.45 }), true, 'expanded upper-left edge');
  assert.equal(RoomMap.isActivityPoint({ x: 3.7, y: 2.45 }), false, 'furniture notch');
  assert.equal(RoomMap.isActivityPoint({ x: 8.2, y: 0.35 }), false, 'lower-right notch');
  assert.equal(RoomMap.isActivityPoint({ x: 7, y: 4 }), false);
  assert.equal(PhoneApi.autonomyMessage('goal_unreachable', 'No traversable route', '失败'),
    '目的地不可达，请确认所在区域、通道和障碍物');
  assert.equal(PhoneApi.autonomyMessage(undefined, 'Unknown English error', '导航失败'), '导航失败');
  const deviceActivity = path.resolve(__dirname, '../../AstraPlusCar-device/python/maps/room_activity.json');
  if (fs.existsSync(deviceActivity)) {
    assert.deepEqual(activity, JSON.parse(fs.readFileSync(deviceActivity, 'utf8')));
  }
}

async function testAutonomyCancellation() {
  const api = apiMock();
  const p = page(api);
  p.modelReady = true;
  p.bootId = 'boot';
  const pending = deferred();
  let id = '';
  api.startAutonomy = async (_boot, operationId) => {
    id = operationId;
    return await pending.promise;
  };
  api.stopAutonomy = async (boot, operationId) => { api.calls.push(['auto-stop', boot, operationId]); };
  api.renewAutonomy = async () => { throw Error('late start must never renew'); };
  const start = p.startAutonomy('patrol');
  await delay(0);
  assert.ok(id);
  await p.beginAction('w', true);
  assert.equal(api.calls.length, 0, 'manual control is blocked while an automatic start is pending');
  await p.stopAutonomy();
  pending.resolve({ operationId: id, kind: 'patrol', state: 'armed' });
  await start;
  assert.equal(p.patrolMode, false);
  assert.equal(p.autonomyTimer, -1);
  assert.deepEqual(api.calls, [['auto-stop', 'boot', id]]);
}

async function testDirectMapNavigationAndSpeed() {
  const api = apiMock();
  const p = page(api);
  p.bootId = 'boot';
  p.mapPageActive = true;
  p.mapPose = { x: 5, y: 2, yaw: 0, age_ms: 0 };
  p.mapPoseReceivedAt = Date.now();
  api.startAutonomy = async (_boot, id, kind, _map, goal, speed) => {
    api.calls.push(['auto-start', id, goal.x, goal.y, speed]);
    return { operationId: id, kind, state: 'armed' };
  };
  api.renewAutonomy = async (_boot, id, speed) => {
    api.calls.push(['auto-renew', id, speed]);
    return { operationId: id, kind: 'navigation', state: 'running' };
  };
  api.stopAutonomy = async (_boot, id, force) => { api.calls.push(['auto-stop', id, Boolean(force)]); };
  try {
    p.changeMapSpeed(30);
    await p.requestMapTarget({ x: 6, y: 3 });
    await delay(0);
    const first = p.autonomyId;
    assert.ok(first);
    assert.deepEqual(api.calls[0], ['auto-start', first, 6, 3, 30]);
    assert.deepEqual(api.calls[1], ['auto-renew', first, 30]);
    p.changeMapSpeed(0);
    await p.renewAutonomy(first, 'boot');
    assert.deepEqual(api.calls.at(-1), ['auto-renew', first, 0]);
    p.changeMapSpeed(80);
    const beforeInvalid = api.calls.length;
    await p.requestMapTarget({ x: 7, y: 4 });
    assert.equal(api.calls.length, beforeInvalid, 'invalid targets must not stop or replace a running task');
    await p.requestMapTarget({ x: 2.5, y: 2.8 });
    const second = p.autonomyId;
    assert.notEqual(first, second);
    assert.deepEqual(api.calls.slice(-3), [
      ['auto-stop', first, false], ['auto-start', second, 2.5, 2.8, 80], ['auto-renew', second, 80]
    ]);
  } finally { await p.stopAutonomy(); }
}

async function testLocalizationReset() {
  const api = apiMock();
  const p = page(api);
  p.bootId = 'boot';
  const oldPose = { x: 5.5, y: 2.5, yaw: 0, age_ms: 0 };
  const state = { bootId: 'boot', controlEpoch: 0, mode: 'phone', speed: 40,
    moving: false, controlBusy: false, camera: { status: 'live' },
    lidar: { status: 'scanning', health: 'OK', points: 100, age_seconds: 0 },
    map: { mapId: RoomMap.id, pose: oldPose, localizationResetAvailable: true } };
  p.applyStatus(state);
  const pending = deferred();
  api.resetLocalization = async (boot, epoch, hint) => {
    api.calls.push(['reset', boot, epoch, hint]);
    return pending.promise;
  };
  p.pollStatus = async () => {};
  p.selectLocalizationHint();
  assert.equal(p.localizationPicking, true);
  p.selectLocalizationHint();
  assert.equal(api.calls.length, 0, 'selection requires a point and confirmation');
  const hint = { x: 5.4, y: 2.2 };
  p.localizationHint = hint;
  p.selectLocalizationHint();
  await delay(0);
  assert.deepEqual(api.calls, [['reset', 'boot', 0, hint]]);
  assert.equal(p.mapPose, null);
  p.applyStatus(state);
  assert.equal(p.mapPose, null, 'hide old pose during request');
  pending.resolve({ reset: true, controlEpoch: 1 });
  await delay(0);
  p.applyStatus(state);
  assert.equal(p.mapPose, null, 'discard status from before reset');
  const measured = { x: 5.8, y: 2.5, yaw: -2.1, age_ms: 0 };
  p.applyStatus({ ...state, controlEpoch: 1, map: { ...state.map, pose: measured } });
  assert.deepEqual(p.mapPose, measured, 'display scan-matched pose and heading');
  assert.equal(p.localizationResetMessage, '');
  p.applyStatus({ ...state, controlEpoch: 1, controlBusy: true });
  assert.equal(p.canResetLocalization(), false);

  // If controlEpoch updates while stopCurrent() is awaiting, send the fresh epoch.
  p.applyStatus({ ...state, controlEpoch: 1, controlBusy: false });
  const stopDeferred = deferred();
  const oldStopCurrent = p.stopCurrent.bind(p);
  p.stopCurrent = async () => {
    await stopDeferred.promise;
    return true;
  };
  api.calls.length = 0;
  const resetPromise = p.resetLocalization();
  await delay(0);
  p.applyStatus({ ...state, controlEpoch: 2, controlBusy: false });
  stopDeferred.resolve(true);
  await resetPromise;
  assert.deepEqual(api.calls, [['reset', 'boot', 2, undefined]]);
  p.stopCurrent = oldStopCurrent;

  // Surface server error details instead of swallowing them.
  p.applyStatus({ ...state, controlEpoch: 2, controlBusy: false });
  api.resetLocalization = async () => { throw new Error('所选定位位置无效或超出地图范围'); };
  await p.resetLocalization({ x: 99, y: 99 });
  assert.equal(p.localizationResetMessage, '所选定位位置无效或超出地图范围');
  p.selectLocalizationHint();
  assert.equal(p.localizationResetMessage, '', 'entering picking clears stale error message');
}

async function testAutonomyLingerWarningAndBlockToast() {
  const blockedMsg = '附近持续受阻超过30秒（可能存在实际障碍或地图误差），已自动停止导航';
  assert.equal(PhoneApi.autonomyMessage('path_blocked', blockedMsg, '导航失败'), blockedMsg);
  assert.equal(PhoneApi.autonomyMessage('navigation_stuck', undefined, '导航失败'), '小车长时间徘徊无法脱困，已自动停止导航');
  const toasts = [];
  const api = apiMock();
  const p = page(api);
  p.showConnectionToast = (message, duration = 2000) => { toasts.push([message, duration]); };
  const base = {
    bootId: 'boot', mode: 'phone', speed: 80, moving: true, controlBusy: true,
    camera: { status: 'live' }, lidar: { status: 'scanning', health: 'OK', points: 100, age_seconds: 0 },
    map: { mapId: RoomMap.id, pose: { x: 5.5, y: 2.5, yaw: 0, age_ms: 0 } }
  };
  const warnMsg = '局部受阻，正在持续尝试绕行脱困';
  p.applyStatus({ ...base, autonomy: { operationId: 'nav-warn', kind: 'navigation', state: 'running', message: warnMsg } });
  p.applyStatus({ ...base, autonomy: { operationId: 'nav-warn', kind: 'navigation', state: 'running', message: warnMsg } });
  assert.deepEqual(toasts, [[warnMsg, 2500]], 'linger warning toasts once across repeated polls');
  api.renewAutonomy = async () => ({
    operationId: 'nav-warn', kind: 'navigation', state: 'failed', code: 'path_blocked', message: blockedMsg
  });
  await p.renewAutonomy('nav-warn', 'boot');
  p.applyStatus({ ...base, autonomy: { operationId: 'nav-warn', kind: 'navigation', state: 'failed', code: 'path_blocked', message: blockedMsg } });
  assert.equal(p.autonomyMessage, blockedMsg);
  assert.deepEqual(toasts, [[warnMsg, 2500], [blockedMsg, 3500]], 'terminal blockage toasts once with 3500ms duration');
}

async function testOfflineEmergencyStopConfirmation() {
  const api = withConnection(apiMock());
  const p = page(api);
  p.bootId = 'boot';
  p.autonomyId = 'ongoing';
  p.autonomyKind = 'navigation';
  p.navigationRunning = true;
  p.connected = false;
  p.connectionWanted = true;
  const pending = deferred();
  api.stopAutonomy = async (_boot, id, force, stopId) => {
    api.calls.push(['force', id, force, stopId]);
    return pending.promise;
  };
  p.stopMap();
  await delay(0);
  assert.equal(p.pendingNavStop, true);
  assert.match(p.autonomyMessage, /待确认/);
  const stopId = p.pendingStopId;
  assert.ok(stopId);
  assert.equal(api.calls.filter(c => c[0] === 'force').length, 0);
  p.connected = true;
  const status = {
    bootId: 'boot', controlEpoch: 0, mode: 'phone', speed: 80, moving: true, controlBusy: true,
    camera: { status: 'live', frame_time: null, age_ms: 0 },
    lidar: { status: 'scanning', health: 'OK', points: 100, age_seconds: 0 },
    autonomy: { operationId: 'ongoing', kind: 'navigation', state: 'running', targetSpeed: 80 }
  };
  p.applyStatus(status);
  assert.equal(p.pendingNavStop, true);
  assert.equal(api.calls.filter(c => c[0] === 'force').at(-1)[3], stopId);
  p.applyStatus(status);
  assert.equal(api.calls.filter(c => c[0] === 'force').length, 1);
  pending.resolve({ operationId: 'ongoing', kind: 'navigation', state: 'stopped', controlEpoch: 1 });
  await delay(0);
  assert.equal(p.pendingNavStop, false);
  assert.equal(p.controlEpoch, 1);
  assert.equal(p.autonomyMessage, '已停止');
  p.applyStatus(status);
  assert.equal(p.navigationRunning, false, 'pre-stop status cannot reattach an obsolete task');
  if (p.reconnectTimer >= 0) { clearTimeout(p.reconnectTimer); p.reconnectTimer = -1; }
}

async function testPersistentNavigationAcrossWlanDrop() {
  const api = withConnection(apiMock());
  const p = page(api);
  p.bootId = 'boot';
  p.mapPageActive = true;
  p.connectionWanted = true;
  p.mapPose = { x: 5, y: 2, yaw: 0, age_ms: 0 };
  p.mapPoseReceivedAt = Date.now();
  api.startAutonomy = async (_boot, id, kind, _map, goal) => ({
    operationId: id, kind, state: 'running', goal, path: [{ x: 5, y: 2 }, goal]
  });
  api.renewAutonomy = async () => { throw new Error('wlan dropped'); };
  api.stopAutonomy = async (_boot, id, force) => { api.calls.push(['auto-stop', id, Boolean(force)]); };
  await p.requestMapTarget({ x: 6, y: 3 });
  const navId = p.autonomyId;
  assert.ok(navId);
  assert.equal(p.navigationRunning, true, 'navigation runs even if renew fails');
  assert.equal(p.mapPath.length, 2);
  // WLAN drop must NOT send autonomy/stop and must preserve goal.
  p.connectionLost('wlan lost');
  await p.connectionCleanup;
  assert.equal(api.calls.filter(c => c[0] === 'auto-stop').length, 0, 'WLAN drop must not stop navigation');
  assert.deepEqual(p.mapGoal, { x: 6, y: 3 });
  assert.equal(p.connectionWanted, true);
  // Reconnect and re-attach from status with route & obstacle boxes.
  p.connected = true;
  p.applyStatus({
    bootId: 'boot', mode: 'phone', speed: 80, moving: true, controlBusy: true,
    camera: { status: 'live', frame_time: null, age_ms: 20 },
    lidar: { status: 'scanning', health: 'OK', points: 100, nearest_mm: 500, front_nearest_mm: 500 },
    map: {
      mapId: RoomMap.id,
      pose: { x: 5.4, y: 2.3, yaw: 0.5, age_ms: 50 },
      obstacles: [{ minX: 5.7, minY: 2.4, maxX: 5.9, maxY: 2.6 }]
    },
    autonomy: {
      operationId: navId, kind: 'navigation', state: 'running',
      goal: { x: 6, y: 3 },
      path: [{ x: 5.4, y: 2.3 }, { x: 5.6, y: 2.9 }, { x: 6, y: 3 }]
    }
  });
  assert.equal(p.autonomyId, navId);
  assert.equal(p.navigationRunning, true);
  assert.equal(p.mapPath.length, 3);
  assert.equal(p.mapObstacles.length, 1);
  const oldPath = p.mapPath, oldObstacles = p.mapObstacles;
  const status = {
    bootId: 'boot', mode: 'phone', speed: 80, moving: true, controlBusy: true,
    camera: { status: 'live', frame_time: null, age_ms: 20 },
    lidar: { status: 'scanning', health: 'OK', points: 100, nearest_mm: 500, front_nearest_mm: 500 },
    map: { mapId: RoomMap.id, pose: { x: 5.4, y: 2.3, yaw: 0.5, age_ms: 50 },
      obstacles: [{ minX: 5.7, minY: 2.4, maxX: 5.9, maxY: 2.6 }] },
    autonomy: { operationId: navId, kind: 'navigation', state: 'running', pathRevision: 1,
      goal: { x: 6, y: 3 }, path: [{ x: 5.4, y: 2.3 }, { x: 5.6, y: 2.9 }, { x: 6, y: 3 }] }
  };
  p.applyStatus(status);
  assert.equal(p.mapPath, oldPath, 'identical route retains its observed array');
  assert.equal(p.mapObstacles, oldObstacles, 'identical obstacles retain their observed array');
  status.autonomy.path = [{ x: 5.45, y: 2.3 }, ...status.autonomy.path.slice(1)];
  status.map.obstacles = [];
  p.applyStatus(status);
  assert.equal(p.mapPath[0].x, 5.45, 'the live route start updates even with the same path revision');
  assert.equal(p.mapObstacles.length, 0, 'cleared obstacles disappear immediately');
  // Explicit stop sends force=true.
  p.stopMap();
  await delay(0);
  assert.deepEqual(api.calls.at(-1), ['auto-stop', navId, true]);
  assert.equal(p.navigationRunning, false);
  assert.equal(p.mapPath.length, 0);
  if (p.reconnectTimer >= 0) { clearTimeout(p.reconnectTimer); p.reconnectTimer = -1; }
  if (p.autonomyTimer >= 0) { clearInterval(p.autonomyTimer); p.autonomyTimer = -1; }
}

async function testCameraSwitchInvalidatesOldStream() {
  const api = apiMock();
  api.streamUrl = (...args) => new PhoneApi().streamUrl(...args);
  const p = page(api);
  p.dualCamera = true;
  p.astraReady = p.orangePiReady = true;
  const frames = [];
  p.cameraStream.start = (url, frame) => frames.push({ url, frame });
  p.startCamera(p.connectionGeneration);
  await p.switchCamera();
  assert.equal(p.cameraSource, 'orange_pi');
  assert.equal(p.previewReady, false, 'switching must wait for a fresh frame');
  assert.match(frames[1].url, /source=orange_pi$/);
  frames[0].frame('stale');
  assert.equal(p.cameraFrame, undefined);
  frames[1].frame('fresh');
  assert.equal(p.cameraFrame, 'fresh');
  assert.equal(p.previewReady, true);
}

async function testOverviewAndDriveTransitions() {
  const api = apiMock();
  const p = page(api);
  api.startAutonomy = async (_boot, id, kind) => ({ operationId: id, kind, state: 'armed' });
  api.renewAutonomy = async (_boot, id, _speed) => ({ operationId: id, kind: p.autonomyKind, state: 'running' });
  api.stopAutonomy = async (_boot, id) => { api.calls.push(['auto-stop', id]); };
  const stack = [];
  p.bootId = 'boot';
  p.modelReady = true;
  p.astraReady = true;
  p.pageStack = {
    size: () => stack.length,
    getAllPathName: () => [...stack],
    pushPathByName: name => stack.push(name),
    pop: () => stack.pop()
  };
  p.voiceRecognition = { stop: () => {}, discardPending: () => {}, start: async () => {} };

  // Default launch is unified Overview (mapPageActive=true, driveOpen=false, voicePanelOpen=false).
  assert.equal(p.mapPageActive, true);
  assert.equal(p.driveOpen, false);
  assert.equal(p.voicePanelOpen, false);

  // Starting navigation on Overview works; entering Drive stops active navigation and pushes 'Drive'.
  p.mapPose = { x: 5, y: 2, yaw: 0, age_ms: 0 };
  p.mapPoseReceivedAt = Date.now();
  await p.requestMapTarget({ x: 6, y: 3 });
  const navId = p.autonomyId;
  assert.ok(navId);
  p.openDrive();
  await delay(0);
  assert.equal(p.driveOpen, true);
  assert.equal(p.mapPageActive, false);
  assert.deepEqual(stack, ['Drive']);
  assert.equal(p.autonomyId, '');
  assert.ok(api.calls.some(c => c[0] === 'auto-stop' && c[1] === navId));

  // Voice overlay is disabled while Drive is open.
  await p.toggleVoiceOverlay();
  assert.equal(p.voicePanelOpen, false);
  assert.equal(p.voiceMode, false);

  // Pressing manual action in Drive then closing Drive stops motion and restores Overview.
  await p.beginAction('w', true);
  assert.equal(p.activeKey, 'w');
  p.backFromDrive();
  p.closeDrive();
  await delay(0);
  assert.equal(p.driveOpen, false);
  assert.equal(p.mapPageActive, true);
  assert.equal(p.activeKey, '');
  assert.deepEqual(stack, []);
  assert.ok(api.calls.some(c => c[0] === 'stop'));

  // Patrol blocks tap-to-navigate on the unified map until patrol stops.
  await p.togglePatrol();
  const patrolId = p.autonomyId;
  assert.equal(p.patrolMode, true);
  const beforeBlocked = api.calls.length;
  await p.requestMapTarget({ x: 6, y: 3 });
  assert.equal(api.calls.length, beforeBlocked, 'patrol mode must ignore map navigation taps');
  assert.equal(p.patrolMode, true);
  assert.equal(p.autonomyId, patrolId);
  await p.togglePatrol();
  assert.equal(p.patrolMode, false);

  // Entering Drive while voice overlay is active stops voice and closes overlay.
  await p.toggleVoiceOverlay();
  assert.equal(p.voicePanelOpen, true);
  assert.equal(p.voiceMode, true);
  p.openDrive();
  await delay(0);
  assert.equal(p.voicePanelOpen, false);
  assert.equal(p.voiceMode, false);
  p.backFromDrive();
  p.closeDrive();

  // Global voice overlay toggle and onBackPress dismiss without leaving Overview.
  await p.toggleVoiceOverlay();
  assert.equal(p.voicePanelOpen, true);
  assert.equal(p.voiceMode, true);
  await p.toggleVoiceListening();
  assert.equal(p.voicePanelOpen, true, 'pausing microphone keeps overlay visible');
  assert.equal(p.voiceMode, false);
  assert.equal(p.onBackPress(), true);
  assert.equal(p.voicePanelOpen, false);
  assert.equal(p.mapPageActive, true);
  assert.equal(p.onBackPress(), false);

  // Opening voice overlay while disconnected shows standby panel instead of crashing.
  p.connected = false;
  await p.toggleVoiceOverlay();
  assert.equal(p.voicePanelOpen, true);
  assert.equal(p.voiceMode, false);
  p.closeVoiceOverlay();
  assert.equal(p.voicePanelOpen, false);
}

async function testPatrolDetection() {
  const api = apiMock();
  const p = page(api);
  p.driveOpen = false;
  p.galleryOpen = false;
  p.astraReady = true;
  const person = { label: 'person', confidence: 0.87, box: [0.1, 0.2, 0.6, 0.9], position: { x: 1, y: 2 } };
  const fresh = { available: true, ready: true, age_ms: 50, mapId: RoomMap.id, boxes: [person] };
  api.patrolDetection = async () => ({ ...fresh, boxes: [person, { ...person, box: [0.8, 0.2, 0.6, 0.9] }] });
  await p.pollPatrolDetection();
  assert.equal(p.patrolPeople.length, 1, 'detection runs in Overview regardless of patrol state');
  assert.deepEqual(p.patrolPeople[0].position, person.position);
  p.driveOpen = true;
  api.patrolDetection = async () => ({ ...fresh, mapId: 'different-map' });
  await p.pollPatrolDetection();
  assert.equal(p.patrolPeople.length, 1, 'detection also runs on Drive screen for decoupled Astra boxes');
  assert.equal(p.patrolPeople[0].position, undefined);
  p.galleryOpen = true;
  await p.pollPatrolDetection();
  assert.equal(p.patrolPeople.length, 0, 'detection clears while Gallery is open');
  p.galleryOpen = false;
  p.driveOpen = false;
  api.patrolDetection = async () => ({ ...fresh, age_ms: 2000 });
  await p.pollPatrolDetection();
  assert.equal(p.patrolPeople.length, 0);
  const delayed = deferred();
  api.patrolDetection = () => delayed.promise;
  const request = p.pollPatrolDetection();
  p.modeGeneration += 2;
  delayed.resolve(fresh);
  await request;
  assert.equal(p.patrolPeople.length, 0, 'late response cannot reach a new screen generation');

  p.patrolMode = true;
  p.autonomyId = 'current';
  p.autonomyKind = 'patrol';
  const route = [{ x: 2, y: 3 }, { x: 4, y: 5 }];
  const status = { speed: 40, modelReady: true, camera: { status: 'live' }, lidar: { status: 'waiting' },
    autonomy: { operationId: 'current', kind: 'patrol', state: 'running', goal: route[1], path: route },
    detection: { operationId: 'current', eventId: 'event', label: 'person', message: '巡检发现人员' } };
  p.applyStatus(status);
  p.applyStatus(status);
  assert.deepEqual(p.mapPath, route);
  assert.deepEqual(p.toasts, ['巡检发现人员']);
}

function testMapAdaptiveLayout() {
  const aspect = RoomMap.width / RoomMap.height;
  const viewports = [
    ['MatePad 16:10', 560, 520, MapLayout.DEFAULT_METRICS],
    ['MatePad 16:10 large', 690, 660, MapLayout.DEFAULT_METRICS],
    ['MatePad 3:2', 600, 630, MapLayout.DEFAULT_METRICS],
    ['Phone 20:9', 500, 315, MapLayout.DEFAULT_METRICS],
    ['Phone 19.5:9', 450, 290, MapLayout.DEFAULT_METRICS],
    ['Foldable unfolded', 420, 560, MapLayout.DEFAULT_METRICS],
    ['Ultrawide', 720, 350, MapLayout.DEFAULT_METRICS],
    ['Narrow split', 300, 520, MapLayout.DEFAULT_METRICS],
    ['MatePad 16:10 1.3x font', 560, 520, {
      cardHudHeight: 134,
      barHudHeight: 96,
      horizLegendWidth: 350,
      horizLegendHeight: 38,
      vertLegendWidth: 126,
      vertLegendHeight: 148
    }]
  ];
  const inside = (rect, w, h) =>
    rect.width > 0 && rect.height > 0 &&
    rect.left >= -0.01 && rect.top >= -0.01 &&
    rect.left + rect.width <= w + 0.01 &&
    rect.top + rect.height <= h + 0.01;
  for (const [label, w, h, metrics] of viewports) {
    const res = MapLayout.solveLandscape(w, h, metrics);
    assert.equal(res.collisionFree, true, `${label}: expected collisionFree`);
    assert.ok(res.map.width > 0 && res.map.height > 0, `${label}: non-empty map`);
    assert.ok(Math.abs(res.map.width / res.map.height - aspect) < 1e-6, `${label}: exact aspect ratio`);
    assert.ok(inside(res.map, w, h), `${label}: map inside card`);
    assert.ok(inside(res.hud, w, h), `${label}: hud inside card`);
    assert.ok(inside(res.legend, w, h), `${label}: legend inside card`);
    assert.equal(MapLayout.rectsOverlap(res.hud, res.legend, 7.9), false, `${label}: hud/legend separated`);
    assert.equal(MapLayout.rectOverlapsActivity(res.hud, res.map, 7.9), false, `${label}: hud avoids activity`);
    assert.equal(MapLayout.rectOverlapsActivity(res.legend, res.map, 7.9), false, `${label}: legend avoids activity`);
  }
  const tablet = MapLayout.solveLandscape(560, 520);
  assert.ok(tablet.map.width >= 540, `tablet landscape map should auto-scale to >=540 vp, got ${tablet.map.width}`);

  const tiny = MapLayout.solveLandscape(220, 180);
  assert.ok(Number.isFinite(tiny.map.width) && Number.isFinite(tiny.map.height) && tiny.map.width > 0);
  assert.ok(Number.isFinite(tiny.hud.left) && Number.isFinite(tiny.legend.left));

  for (const [pw, ph] of [[360, 280], [600, 450]]) {
    const port = MapLayout.solvePortrait(pw, ph);
    assert.equal(port.collisionFree, true);
    assert.ok(Math.abs(port.map.width / port.map.height - aspect) < 1e-6);
    assert.ok(Math.abs(port.map.left - (pw - port.map.width) / 2) < 1e-6);
    assert.ok(Math.abs(port.map.top - (ph - port.map.height) / 2) < 1e-6);
  }

  const box = { left: 10, top: 20, width: 100, height: 50 };
  assert.equal(MapLayout.containsPoint(box, 10, 20), true);
  assert.equal(MapLayout.containsPoint(box, 110, 70), true);
  assert.equal(MapLayout.containsPoint(box, 9.9, 25), false);
  assert.equal(MapLayout.containsPoint(box, 50, 70.1), false);
  assert.equal(MapLayout.containsPoint({ left: 0, top: 0, width: 0, height: 0 }, 0, 0), false);
}

(async () => {
  testParser();
  testLandscapeMapping();
  await testPadRelease();
  testHapticsPresets();
  testRadarReadings();
  await testRadarHaptics();
  await testHeldSpeed();
  await testSpeedWhileStarting();
  await testCancelledSessionOpening();
  await testLateSpeedAfterStop();
  await testRouteBeforeStream();
  await testStreamRecoveryNeverResumesMotion();
  await testRecoverySurvivesEarlyServerRefusal();
  await testRecoveryExhaustsAndManualFailuresDoNotLoop();
  await testBackgroundCancelsLaterRecoveryAttempt();
  await testLateStatusCannotAffectNewConnection();
  await testCancelWhileBinding();
  testMapCalibration();
  testMapAdaptiveLayout();
  await testAutonomyCancellation();
  await testDirectMapNavigationAndSpeed();
  await testLocalizationReset();
  await testAutonomyLingerWarningAndBlockToast();
  await testPersistentNavigationAcrossWlanDrop();
  await testOfflineEmergencyStopConfirmation();
  await testCameraSwitchInvalidatesOldStream();
  await testOverviewAndDriveTransitions();
  await testPatrolDetection();
  console.log('MJPEG parser, landscape mapping/gesture release, radar readings/transition haptics, LAN binding, control timing, mode switching and safe stream recovery: OK');
})().catch(error => { console.error(error); process.exitCode = 1; });
