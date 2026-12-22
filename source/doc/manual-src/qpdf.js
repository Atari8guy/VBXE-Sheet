const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  await p.goto('file://' + __dirname + '/qref.html');
  await p.pdf({ path: __dirname + '/qref.pdf', width: '11in', height: '8.5in', printBackground: true, preferCSSPageSize: true });
  await b.close();
})();
