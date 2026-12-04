(() => {
  const req = process.mainModule.require.bind(process.mainModule);
  const { BrowserWindow } = req('electron');
  const wc = BrowserWindow.getAllWindows()[0].webContents;
  return wc.executeJavaScript('document.body.innerText');
})()
