import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { resolve, extname, sep } from 'node:path';
import { chromium } from 'playwright';

const root = resolve('dist');
const mime = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8', '.pdf': 'application/pdf', '.epub': 'application/epub+zip' };
const server = createServer(async (request, response) => {
  try {
    const name = new URL(request.url, 'http://localhost').pathname.replace(/^\/book\//, '');
    const file = resolve(root, name || 'index.html');
    assert(file.startsWith(root + sep));
    const bytes = await readFile(file);
    response.writeHead(200, { 'Content-Type': mime[extname(file)] ?? 'application/octet-stream' });
    response.end(bytes);
  } catch {
    response.writeHead(404).end();
  }
});
await new Promise((ready, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', ready);
});
const base = `http://127.0.0.1:${server.address().port}/book/`;
let browser;

try {
  browser = await chromium.launch({ executablePath: process.env.BOOK_CHROME || undefined });
  const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
  await page.goto(base + 'print.html');
  await page.evaluate(() => document.fonts.ready);
  await page.pdf({ path: 'dist/the-hook-book.pdf', preferCSSPageSize: true,
    printBackground: true, tagged: true, outline: true, displayHeaderFooter: true,
    headerTemplate: '<span></span>',
    footerTemplate: '<div style="width:100%;font:9px system-ui;text-align:center"><span class="pageNumber"></span></div>' });
  console.log('Built PDF.');
  if (process.argv.includes('--verify')) {
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    const visible = () => page.locator('[data-technique]:visible').count();

    await page.goto(base);
    await page.getByRole('heading', { name: 'Spear & Shield', exact: true }).waitFor();
    await page.getByRole('searchbox', { name: 'Search the book' }).fill('obsolete method');
    await page.getByRole('searchbox', { name: 'Search the book' }).press('Enter');
    await page.locator('#search-results').getByRole('link', {
      name: 'Android ART method interception'
    }).waitFor();

    await page.goto(base + 'atlas.html');
    assert.equal(await visible(), 4);
    assert.equal(await page.locator('select[data-field]').count(), 8);
    for (const field of await page.locator('select[data-field]').all()) {
      const value = await field.locator('option').nth(1).getAttribute('value') ??
        await field.locator('option').nth(1).textContent();
      await field.selectOption(value);
      assert((await visible()) > 0 && (await visible()) <= 4);
      await field.selectOption('');
    }
    await page.getByLabel('Platform', { exact: true }).selectOption('iOS');
    assert.equal(await visible(), 1);
    await page.getByLabel('Filter techniques').fill('JVMTI');
    assert.equal(await visible(), 0);
    await page.getByRole('button', { name: 'Clear filters' }).click();
    await page.getByText('4 techniques', { exact: true }).waitFor();
    await page.locator('[data-technique="ios-imported-binding"] h2 a').click();
    await page.getByRole('heading', { level: 1, name: 'iOS Mach-O imported-symbol rebinding' }).waitFor();
    await page.locator('main').getByRole('link', { name: 'IOS-DYLD', exact: true }).first().click();
    assert(page.url().endsWith('references.html#ios-dyld'));

    await page.setViewportSize({ width: 375, height: 812 });
    for (const document of ['index', 'coverage', 'experiments', 'ios-imported-binding', 'atlas']) {
      await page.goto(base + document + '.html');
      assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
        `Horizontal page overflow on ${document}`);
    }
    await page.locator('.sidebar summary').click();
    assert(await page.getByRole('navigation', { name: 'Book contents' }).isVisible());
    await page.goto(base + 'edition.html');
    for (const extension of ['pdf', 'epub']) {
      const response = await page.request.get(base + 'the-hook-book.' + extension);
      assert(response.ok());
    }
    if (process.env.BOOK_CAPTURE) {
      await mkdir('tmp/preview', { recursive: true });
      await page.goto(base + 'atlas.html');
      await page.screenshot({ path: 'tmp/preview/atlas-mobile.png', fullPage: true });
      await page.setViewportSize({ width: 1440, height: 1000 });
      await page.goto(base + 'macos-objc-imp.html');
      await page.screenshot({ path: 'tmp/preview/chapter-desktop.png' });
    }
    assert.deepEqual(errors, []);
    console.log('Desktop and mobile navigation, all Atlas filters, search, citations and downloads passed.');
  }
} finally {
  await browser?.close();
  await new Promise(complete => server.close(complete));
}
