// 用法: node cdp-eval.js --file <expr.js> [--ws <ws-url>]
// 表达式文件内容作为 Runtime.evaluate 的 expression
const fs = require('fs');

function parseArgs(argv) {
  const out = { file: null, ws: null, expr: null };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--file') out.file = argv[++i];
    else if (argv[i] === '--ws') out.ws = argv[++i];
    else if (argv[i] === '--expr') out.expr = argv[++i];
  }
  return out;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const expr = args.file ? fs.readFileSync(args.file, 'utf8') : args.expr;
  if (!expr) throw new Error('no expression');
  let wsUrl = args.ws;
  if (!wsUrl) {
    const list = await (await fetch('http://127.0.0.1:9229/json/list')).json();
    wsUrl = list[0].webSocketDebuggerUrl;
  }
  const ws = new WebSocket(wsUrl);
  const pending = new Map();
  let id = 0;
  ws.addEventListener('message', (ev) => {
    const msg = JSON.parse(ev.data);
    if (msg.id && pending.has(msg.id)) {
      const { resolve, reject } = pending.get(msg.id);
      pending.delete(msg.id);
      if (msg.error) reject(new Error(JSON.stringify(msg.error)));
      else resolve(msg.result);
    }
  });
  await new Promise((res, rej) => {
    ws.addEventListener('open', res, { once: true });
    ws.addEventListener('error', rej, { once: true });
  });
  const send = (method, params = {}) =>
    new Promise((resolve, reject) => {
      const msgId = ++id;
      pending.set(msgId, { resolve, reject });
      ws.send(JSON.stringify({ id: msgId, method, params }));
    });
  await send('Runtime.enable');
  const result = await send('Runtime.evaluate', {
    expression: expr,
    awaitPromise: true,
    returnByValue: true,
    userGesture: true,
  });
  const val = result.result?.value ?? result;
  console.log(typeof val === 'string' ? val : JSON.stringify(val, null, 2));
  if (result.exceptionDetails) {
    console.error('EXC', JSON.stringify(result.exceptionDetails.text));
    process.exitCode = 2;
  }
  ws.close();
}

main().catch((e) => {
  console.error('CDP_ERR', e.message);
  process.exit(1);
});
