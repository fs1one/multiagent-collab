(() => {
  const fs = process.mainModule.require('fs');
  const req = process.mainModule.require.bind(process.mainModule);
  const { BrowserWindow } = req('electron');
  const text = fs
    .readFileSync('D:/lenovo/Documents/collab/runtime/prompt.txt', 'utf8')
    .replace(/\r\n/g, '\n')
    .trim();
  const wc = BrowserWindow.getAllWindows()[0].webContents;
  const js = (s) => wc.executeJavaScript(s);
  return (async () => {
    wc.focus();
    const focused = await js(`(() => {
      const el = document.querySelector('[contenteditable="true"]');
      if (!el) return 'NO_EDITOR';
      el.focus();
      return 'FOCUSED';
    })()`);
    await new Promise((r) => setTimeout(r, 250));
    wc.insertText(text);
    await new Promise((r) => setTimeout(r, 700));
    const after = await js(`(() => {
      const el = document.querySelector('[contenteditable="true"]');
      return el ? { len: el.innerText.length, head: el.innerText.slice(0, 40) } : { gone: true };
    })()`);
    return { focused, after };
  })();
})()
