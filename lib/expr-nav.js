(() => {
  const req = process.mainModule.require.bind(process.mainModule);
  const { BrowserWindow } = req('electron');
  const wc = BrowserWindow.getAllWindows()[0].webContents;
  return wc.executeJavaScript(`(() => {
    const btn = Array.from(document.querySelectorAll('button')).find((b) => (b.innerText || '').trim() === '新建任务');
    if (btn) btn.click();
    return btn ? 'CLICKED' : 'NO_BTN';
  })()`).then((r) => new Promise((res) => setTimeout(() => res(r), 1200)));
})()
