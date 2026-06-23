const puppeteer = require('puppeteer-core');
const { marked }  = require('marked');
const fs   = require('fs');
const path = require('path');

const DOCS = path.join(__dirname, '..', '..', 'docs');
const OUT  = path.join(DOCS, 'pdf');
if (!fs.existsSync(OUT)) fs.mkdirSync(OUT, { recursive: true });

const FILES = [
  { in: 'GUIA_DEFENSA.md',   out: 'GUIA_DEFENSA.pdf' },
  { in: 'FLUJOS_TECNICOS.md', out: 'FLUJOS_TECNICOS.pdf' },
  { in: 'CASOS_PRUEBA.md',   out: 'CASOS_PRUEBA.pdf' },
  { in: 'CAPTURAS.md',       out: 'CAPTURAS.pdf' },
];

const CSS = `
  * { box-sizing: border-box; }
  body {
    font-family: 'Segoe UI', Arial, sans-serif;
    font-size: 13px;
    line-height: 1.6;
    color: #1a1a2e;
    margin: 0;
    padding: 32px 48px;
    max-width: 960px;
  }
  h1 { font-size: 26px; color: #0d47a1; border-bottom: 3px solid #0d47a1; padding-bottom: 8px; margin-top: 0; }
  h2 { font-size: 20px; color: #1565c0; border-bottom: 1px solid #90caf9; padding-bottom: 4px; margin-top: 28px; }
  h3 { font-size: 16px; color: #1976d2; margin-top: 20px; }
  h4 { font-size: 14px; color: #333; margin-top: 16px; }
  code {
    background: #f0f4ff;
    padding: 1px 5px;
    border-radius: 3px;
    font-family: 'Consolas', monospace;
    font-size: 11.5px;
    color: #c62828;
  }
  pre {
    background: #1e2a3a;
    color: #e8eaf6;
    padding: 14px 18px;
    border-radius: 6px;
    overflow-x: auto;
    font-size: 11px;
    line-height: 1.5;
    margin: 12px 0;
  }
  pre code { background: none; color: #e8eaf6; padding: 0; font-size: 11px; }
  table {
    border-collapse: collapse;
    width: 100%;
    margin: 14px 0;
    font-size: 12px;
  }
  th {
    background: #1565c0;
    color: white;
    padding: 8px 12px;
    text-align: left;
    font-weight: 600;
  }
  td {
    padding: 7px 12px;
    border-bottom: 1px solid #e3e8f0;
  }
  tr:nth-child(even) td { background: #f5f7ff; }
  blockquote {
    border-left: 4px solid #90caf9;
    margin: 12px 0;
    padding: 8px 16px;
    background: #e3f2fd;
    color: #0d47a1;
    border-radius: 0 4px 4px 0;
  }
  hr { border: none; border-top: 1px solid #dee2e6; margin: 24px 0; }
  ul, ol { padding-left: 22px; }
  li { margin: 3px 0; }
  a { color: #1976d2; }
  strong { color: #0d47a1; }
`;

function wrapHtml(title, body) {
  return `<!DOCTYPE html><html lang="es"><head>
<meta charset="utf-8">
<title>${title}</title>
<style>${CSS}</style>
</head><body>${body}</body></html>`;
}

(async () => {
  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox']
  });

  for (const file of FILES) {
    const mdPath  = path.join(DOCS, file.in);
    const pdfPath = path.join(OUT, file.out);
    if (!fs.existsSync(mdPath)) { console.log('No encontrado: ' + file.in); continue; }

    const md   = fs.readFileSync(mdPath, 'utf8');
    const body = marked(md);
    const html = wrapHtml(file.in.replace('.md',''), body);

    const page = await browser.newPage();
    await page.setContent(html, { waitUntil: 'domcontentloaded' });
    await page.pdf({
      path: pdfPath,
      format: 'A4',
      margin: { top: '18mm', bottom: '18mm', left: '18mm', right: '18mm' },
      printBackground: true
    });
    await page.close();
    const kb = Math.round(fs.statSync(pdfPath).size / 1024);
    console.log('PDF generado: ' + file.out + ' (' + kb + ' KB)');
  }

  await browser.close();
  console.log('\nTodos los PDFs guardados en docs/pdf/');
})().catch(err => { console.error(err); process.exit(1); });
