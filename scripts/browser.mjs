import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { resolve, extname, sep } from 'node:path';
import { chromium } from 'playwright';

const root = resolve('dist');
const mime = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8' };
const server = createServer(async (request, response) => {
  try {
    const name = new URL(request.url, 'http://localhost').pathname.replace(/^\/hook-book\//, '');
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
const catalog = JSON.parse(await readFile(new URL('../catalog/book.json', import.meta.url), 'utf8'));
const techniques = catalog.techniques.length;
const iosTechniques = catalog.techniques.filter(entry => entry.platform === 'iOS').length;
const base = `http://127.0.0.1:${server.address().port}/hook-book/`;
let browser;

try {
  browser = await chromium.launch({ executablePath: process.env.BOOK_CHROME || undefined });
  const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  const visible = () => page.locator('[data-technique]:visible').count();

  await page.goto(base);
  await page.getByRole('heading', { name: 'Spear & Shield', exact: true }).waitFor();
  const readingGuide = page.locator('main');
  for (const chapter of Object.values(catalog.reading).flat()) {
    const filename = chapter.split('/').at(-1) + '.html';
    assert(await readingGuide.locator(`a[href="${filename}"]`).count() > 0,
      `Reading guide is missing ${chapter}`);
  }
  assert.equal(await page.locator('script[src$="-index.js"]').count(), 0);
  await page.getByRole('searchbox', { name: 'Search the book' }).fill('obsolete method');
  await page.getByRole('searchbox', { name: 'Search the book' }).press('Enter');
  await page.locator('#search-results').getByRole('link', {
    name: 'Android ART method interception'
  }).waitFor();

  await page.goto(base + 'search.html?q=' + encodeURIComponent('OPEN_TRACE_STATUS=5'));
  const results = page.locator('#search-results');
  const evidence = results.getByRole('link', { name: 'Experiments and environment records', exact: true });
  assert.equal(await evidence.getAttribute('href'), 'experiments.html#windows-etw');
  assert((await results.innerText()).includes('open_trace_status=5'));
  await evidence.click();
  assert(page.url().endsWith('experiments.html#windows-etw'));
  await page.locator('#windows-etw').waitFor();

  await page.goto(base + 'search.html?q=' + encodeURIComponent('BOOK_ART_FILTERS=1'));
  assert.equal(await results.getByRole('link', {
    name: 'Android ART class redefinition and active frames', exact: true,
  }).getAttribute('href'), 'android-art-redefinition.html#compiler-filter-controls');
  await page.goto(base + 'search.html?q=' + encodeURIComponent('no-result-fixture-4e3a'));
  await page.getByText('0 matching pages', { exact: true }).waitFor();
  assert.equal(await results.locator('li').count(), 0);
  await page.goto(base + 'search.html?q=%20');
  await page.getByText('Enter a query above.', { exact: true }).waitFor();

  await page.goto(base + 'atlas.html');
  assert.equal(await page.locator('script[src="atlas-index.js"]').count(), 1);
  assert.equal(await page.locator('script[src="search-index.js"]').count(), 0);
  assert.equal(await visible(), techniques);
  assert.equal(await page.locator('select[data-field]').count(), 8);
  for (const field of await page.locator('select[data-field]').all()) {
    const value = await field.locator('option').nth(1).getAttribute('value');
    await field.selectOption(value);
    assert((await visible()) > 0 && (await visible()) <= techniques);
    await field.selectOption('');
  }
  const atlasPlatform = page.getByLabel('Platform', { exact: true });
  const atlasQuery = page.getByLabel('Filter techniques');
  const atlasMechanism = page.getByLabel('Mechanism', { exact: true });
  await atlasPlatform.selectOption('iOS');
  assert.equal(await visible(), iosTechniques);
  assert.equal(new URL(page.url()).searchParams.get('platform'), 'iOS');
  const iosLoader = catalog.techniques.filter(entry =>
    entry.platform === 'iOS' && entry.mechanism === 'Loader binding').length;
  assert.equal(await atlasMechanism.locator('option[value="Loader binding"]').textContent(),
    `Loader binding (${iosLoader})`);
  await atlasMechanism.selectOption('Loader binding');
  assert.equal(await visible(), iosLoader);
  const macLoader = catalog.techniques.filter(entry =>
    entry.platform === 'macOS' && entry.mechanism === 'Loader binding').length;
  assert.equal(await atlasPlatform.locator('option[value="macOS"]').textContent(), `macOS (${macLoader})`);
  await atlasQuery.fill('JVMTI');
  assert.equal(await visible(), 0);
  assert.equal(await atlasMechanism.locator('option[value="Loader binding"]').textContent(),
    'Loader binding (0)');
  await page.getByRole('button', { name: 'Clear filters' }).click();
  await page.getByText(`${techniques} techniques`, { exact: true }).waitFor();
  assert.equal(new URL(page.url()).search, '');

  const atlasEntry = catalog.techniques.find(entry => entry.id === 'ios-imported-binding');
  const atlasLink = new URL('atlas.html', base);
  atlasLink.search = new URLSearchParams({
    q: 'arm64e', platform: 'iOS', experiment: atlasEntry.experiment, ref: 'browser-check',
  });
  await page.goto(atlasLink.href);
  assert.equal(await visible(), 1);
  assert.equal(await atlasQuery.inputValue(), 'arm64e');
  assert.equal(await atlasPlatform.inputValue(), 'iOS');
  assert.equal(await page.getByLabel('Experiment status', { exact: true }).inputValue(), atlasEntry.experiment);
  await page.reload();
  assert.equal(await visible(), 1);
  await page.locator('[data-technique="ios-imported-binding"] h2 a').click();
  await page.getByRole('heading', { level: 1, name: 'iOS Mach-O imported-symbol rebinding' }).waitFor();
  await page.goBack();
  assert.equal(page.url(), atlasLink.href);
  assert.equal(await visible(), 1);
  await page.getByRole('button', { name: 'Clear filters' }).click();
  assert.equal(await visible(), techniques);
  assert.equal(new URL(page.url()).search, '?ref=browser-check');
  await page.goto(base + 'atlas.html?platform=unknown-platform&q=obsolete-fake-query');
  assert.equal(await atlasPlatform.inputValue(), '');
  assert.equal(await visible(), 0);
  await page.goto(base + 'ios-imported-binding.html');
  await page.locator('main').getByRole('link', { name: 'IOS-DYLD', exact: true }).first().click();
  assert(page.url().endsWith('references.html#ios-dyld'));
  await page.goto(base + 'windows-entry-detour.html');
  await page.locator('.onward').getByRole('link', { name: 'Windows PE import and export binding' }).click();
  await page.getByRole('heading', { level: 1, name: 'Windows PE import and export binding' }).waitFor();
  await page.locator('.onward').getByRole('link', { name: 'Windows COM interface dispatch' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows window subclass callbacks' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows thread message hook chains' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows CLR profiling and ReJIT' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows kernel process, object and registry callbacks' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows filesystem, network and device filters' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows hotpatch-ready function layout' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows vectored exception handlers' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows first-chance debug events' }).click();
  await page.locator('.onward').getByRole('link', { name: 'Windows ETW provider and consumer observation' }).click();
  await page.getByRole('heading', { level: 1, name: 'Windows ETW provider and consumer observation' }).waitFor();
  await page.locator('.onward').getByRole('link', { name: 'macOS overview' }).click();
  await page.locator('.onward').getByRole('link', { name: 'macOS Objective-C implementation replacement' }).click();

  await page.setViewportSize({ width: 375, height: 812 });
  for (const document of ['index', 'coverage', 'experiments', 'ios-imported-binding', 'android-binder-boundary', 'macos-dyld-shared-cache', 'macos-library-validation', 'deployment-boundaries', 'android-static-dex', 'windows-etw', 'ios-overview', 'atlas']) {
    await page.goto(base + document + '.html');
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
      `Horizontal page overflow on ${document}`);
  }
  await page.goto(atlasLink.href);
  assert.equal(await visible(), 1);
  assert.equal(await atlasQuery.inputValue(), 'arm64e');
  await page.locator('.sidebar summary').click();
  assert(await page.getByRole('navigation', { name: 'Book contents' }).isVisible());
  await page.goto(base + 'edition.html');
  await page.getByRole('heading', { name: 'Editions and errata', exact: true }).waitFor();
  await page.locator('footer').getByRole('link', { name: 'License', exact: true }).click();
  await page.getByRole('heading', { name: 'Licensing and attribution', exact: true }).waitFor();
  if (process.env.BOOK_CAPTURE) {
    await mkdir('tmp/preview', { recursive: true });
    await page.goto(base + 'atlas.html');
    await page.screenshot({ path: 'tmp/preview/atlas-mobile.png', fullPage: true });
    await page.setViewportSize({ width: 1440, height: 1000 });
    await page.goto(base + 'macos-objc-imp.html');
    await page.screenshot({ path: 'tmp/preview/chapter-desktop.png' });
  }
  const staticPage = await browser.newPage({ javaScriptEnabled: false });
  await staticPage.goto(atlasLink.href);
  assert.equal(await staticPage.locator('[data-technique]:visible').count(), techniques);
  assert.equal(await staticPage.locator('#atlas-controls').isVisible(), false);
  await staticPage.locator('[data-technique="ios-imported-binding"] h2 a').click();
  await staticPage.getByRole('heading', { level: 1, name: 'iOS Mach-O imported-symbol rebinding' }).waitFor();
  await staticPage.close();

  assert.deepEqual(errors, []);
  console.log('Desktop and mobile navigation, Atlas links and counts, search, citations and static Atlas fallback passed.');
} finally {
  await browser?.close();
  await new Promise(complete => server.close(complete));
}
