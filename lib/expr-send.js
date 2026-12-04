(() => {
  const req = process.mainModule.require.bind(process.mainModule);
  const { BrowserWindow } = req('electron');
  const wc = BrowserWindow.getAllWindows()[0].webContents;
  const js = (s) => wc.executeJavaScript(s);
  return (async () => {
    wc.focus();
    await js(`(() => { const el = document.querySelector('[contenteditable="true"]'); if (el) el.focus(); return !!el; })()`);
    await new Promise((r) => setTimeout(r, 200));
    wc.sendInputEvent({ type: 'keyDown', keyCode: 'Enter' });
    wc.sendInputEvent({ type: 'char', keyCode: '\r' });
    wc.sendInputEvent({ type: 'keyUp', keyCode: 'Enter' });
    await new Promise((r) => setTimeout(r, 1500));
    const state = await js(`(() => {
      const el = document.querySelector('[contenteditable="true"]');
      return { editorEmpty: el ? el.innerText.trim().length < 5 : true };
    })()`);
    return state;
  })();
})()
