(() => {
  const req = process.mainModule.require.bind(process.mainModule);
  const inspector = req('inspector');
  inspector.close();
  return 'INSPECTOR_CLOSED';
})()
