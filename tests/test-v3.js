// 贪吃蛇 v3 验证：纯函数断言 + DOM 桩冒烟 + 存档往返
const fs = require('fs');
const vm = require('vm');
const path = require('path');

const v3 = 'D:/lenovo/Documents/贪吃蛇小游戏-v3.html';
const html = fs.readFileSync(v3, 'utf8');
const code = html.match(/<script>([\s\S]*)<\/script>/)[1];

// —— 从源码中截取函数体（按大括号配对）——
function extractFn(src, name) {
  const start = src.indexOf('function ' + name + '(');
  if (start < 0) throw new Error('missing fn ' + name);
  let i = src.indexOf('{', start);
  let depth = 0;
  for (let j = i; j < src.length; j++) {
    if (src[j] === '{') depth++;
    else if (src[j] === '}') {
      depth--;
      if (depth === 0) return src.slice(start, j + 1);
    }
  }
  throw new Error('unbalanced ' + name);
}

const prelude = `
const COLS = 20, ROWS = 20, FAST_MS = 60, SLOW_MS = 2000, LEVEL_STEP = 5, LEVEL_DELTA_MS = 40;
`;
const fns = ['levelForScore', 'targetInterval', 'validateProgress'].map((n) => extractFn(code, n)).join('\n');
const sandbox = {};
vm.createContext(sandbox);
vm.runInContext(prelude + fns + '\nthis.api = { levelForScore, targetInterval, validateProgress };', sandbox);
const { levelForScore, targetInterval, validateProgress } = sandbox.api;

let pass = 0, fail = 0;
const ok = (cond, msg) => { if (cond) { pass++; } else { fail++; console.log('FAIL:', msg); } };

// 1. 关卡
ok(levelForScore(0) === 1, 'level(0)=1');
ok(levelForScore(4) === 1, 'level(4)=1');
ok(levelForScore(5) === 2, 'level(5)=2');
ok(levelForScore(9) === 2, 'level(9)=2');
ok(levelForScore(10) === 3, 'level(10)=3');

// 2. 目标间隔
ok(targetInterval(600, 1) === 600, 'target(600,1)=600');
ok(targetInterval(600, 2) === 560, 'target(600,2)=560');
ok(targetInterval(600, 3) === 520, 'target(600,3)=520');
ok(targetInterval(600, 99) === 60, 'target 封顶 60');
ok(targetInterval(100, 1) === 100, 'base=100 保持');
ok(targetInterval(100, 2) === 60, 'base=100 第二关即封顶');

// 3. 存档校验
const now = Date.now();
const good = {
  version: 1, savedAt: now, status: 'paused',
  game: {
    score: 12, level: 3,
    snake: [{ x: 4, y: 6 }, { x: 3, y: 6 }],
    dir: { x: 1, y: 0 }, queue: [{ x: 0, y: -1 }],
    food: { x: 10, y: 8 }, baseStepMs: 600, manualStepMs: null
  },
  best: 12
};
const clone = (o) => JSON.parse(JSON.stringify(o));
ok(validateProgress(clone(good), now) !== null, '合法快照通过');

const bad1 = clone(good); bad1.version = 2;
ok(validateProgress(bad1, now) === null, '版本不符拒绝');

const bad2 = clone(good); bad2.game.level = 2;
ok(validateProgress(bad2, now) === null, '关卡与分数不一致拒绝');

const bad3 = clone(good); bad3.game.snake = [{ x: 99, y: 0 }];
ok(validateProgress(bad3, now) === null, '蛇越界拒绝');

const bad4 = clone(good); bad4.game.snake = [{ x: 1, y: 1 }, { x: 1, y: 1 }];
ok(validateProgress(bad4, now) === null, '蛇段重复拒绝');

const bad5 = clone(good); bad5.game.food = { x: 4, y: 6 };
ok(validateProgress(bad5, now) === null, '食物与蛇重叠拒绝');

const bad6 = clone(good); bad6.game.dir = { x: 1, y: 1 };
ok(validateProgress(bad6, now) === null, '非法方向拒绝');

const bad7 = clone(good); bad7.game.queue = [{ x: 1, y: 0 }, { x: 0, y: 1 }, { x: -1, y: 0 }];
ok(validateProgress(bad7, now) === null, '队列超长拒绝');

const bad8 = clone(good); bad8.savedAt = now - 31 * 24 * 3600 * 1000;
ok(validateProgress(bad8, now) === null, '过期存档拒绝');

const bad9 = clone(good); bad9.game.baseStepMs = 5;
ok(validateProgress(bad9, now) === null, '速度越界拒绝');

// 4. DOM 桩跑整段脚本（启动无异常）
function makeClassList() {
  const s = new Set();
  return {
    add: (c) => s.add(c), remove: (c) => s.delete(c),
    toggle: (c, on) => { if (on === undefined) { s.has(c) ? s.delete(c) : s.add(c); } else if (on) s.add(c); else s.delete(c); },
    contains: (c) => s.has(c)
  };
}
function makeEl(id) {
  return {
    id, textContent: '', value: '72', dataset: {}, style: {}, tagName: 'DIV',
    classList: makeClassList(), listeners: {},
    addEventListener(t, f) { (this.listeners[t] = this.listeners[t] || []).push(f); },
    setAttribute() {}, getAttribute() { return null; },
    querySelector() { return makeEl(id + '-h2'); },
    querySelectorAll() { return []; },
    focus() {}, blur() {}
  };
}
const els = {};
const store = {};
els.game = makeEl('game');
els.game.getContext = () => new Proxy({}, { get: () => () => {} });
global.document = {
  getElementById: (id) => (els[id] = els[id] || makeEl(id)),
  querySelectorAll: () => [],
  addEventListener() {},
  activeElement: null,
  hidden: false
};
global.window = { addEventListener(t, f) { (this._l = this._l || {})[t] = f; } };
global.performance = { now: () => Date.now() };
global.requestAnimationFrame = () => 0;
global.localStorage = {
  getItem: (k) => (k in store ? store[k] : null),
  setItem: (k, v) => { store[k] = String(v); },
  removeItem: (k) => { delete store[k]; }
};
global.AudioContext = function () {
  return {
    createOscillator: () => ({ connect() {}, start() {}, stop() {}, frequency: {}, type: '' }),
    createGain: () => ({ connect() {}, gain: { setValueAtTime() {}, exponentialRampToValueAtTime() {} } }),
    currentTime: 0, destination: {}
  };
};
try {
  vm.runInThisContext(code, { filename: 'snake-v3.js' });
  ok(true, '整段脚本可执行');
} catch (e) {
  ok(false, '整段脚本执行异常: ' + e.message);
}

// 5. 模拟开始游戏 + 一帧，确认无异常
try {
  const kd = global.window._l && global.window._l.keydown;
  if (kd) kd({ code: 'Space', repeat: false, target: { tagName: 'BODY' }, preventDefault() {} });
  ok(true, '空格开局无异常');
} catch (e) {
  ok(false, '开局异常: ' + e.message);
}

console.log(`\nRESULT pass=${pass} fail=${fail}`);
process.exit(fail ? 1 : 0);
