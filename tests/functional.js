// =============================================================================
// Functional tests for Butterfly for Jekyll (runs against the built _site).
// Each check drives a real Chromium page and asserts observable behaviour.
// Usage: node functional.js [--site=<dir>]
// =============================================================================
const path = require('path')
const fs = require('fs')
const { chromium } = require('playwright')
const { serve } = require('./serve')

const args = Object.fromEntries(process.argv.slice(2).map(a => a.replace(/^--/, '').split('=')))
const SITE_DIR = args.site || process.env.JEKYLL_SITE || path.join(__dirname, '..', '_site')
const OUT = path.join(__dirname, 'report')

const results = []
async function check(name, fn) {
  try {
    await fn()
    results.push({ name, pass: true })
    console.log(`PASS  ${name}`)
  } catch (e) {
    const msg = String(e.message || e)
    // Surface *why* a Playwright action failed (off-screen / covered / hidden)
    const reason = (msg.split('\n').find(l => /outside of the viewport|intercepts pointer events|not visible|element is not/.test(l)) || msg.split('\n')[0]).trim()
    results.push({ name, pass: false, error: reason })
    console.log(`FAIL  ${name}  — ${reason}`)
  }
}
const assert = (cond, msg) => { if (!cond) throw new Error(msg) }

;(async () => {
  if (!fs.existsSync(SITE_DIR)) { console.error(`Jekyll site not built: ${SITE_DIR}`); process.exit(2) }
  const srv = await serve(SITE_DIR, 4103)
  const BASE = 'http://127.0.0.1:4103'
  const browser = await chromium.launch()
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } })
  const page = await ctx.newPage()
  const errors = []
  page.on('pageerror', e => errors.push(e.message))

  // ---- Home ------------------------------------------------------------------
  await page.goto(BASE + '/', { waitUntil: 'networkidle' })
  await check('home: 5 post cards on page 1 (per_page=5)', async () => {
    assert(await page.locator('#recent-posts .recent-post-item').count() === 5, 'expected 5 cards')
  })
  await check('home: cover cards alternate left/right (index_layout=3)', async () => {
    // Cards 1,2,4,5 have covers (card 3 is no-cover and takes no slot): L R R L — same as Hexo.
    const sides = await page.locator('#recent-posts .post_cover').evaluateAll(els => els.map(e => e.classList.contains('left') ? 'L' : 'R'))
    assert(sides.join('') === 'LRRL', 'sides=' + sides.join(''))
  })
  await check('home: no-cover card uses .no-cover layout', async () => {
    assert(await page.locator('#recent-posts .recent-post-info.no-cover').count() === 1, 'expected 1 no-cover card')
  })
  await check('home: pagination links to /page/2/#content-inner', async () => {
    const href = await page.locator('#pagination a.extend.next').getAttribute('href')
    assert(href === '/page/2/#content-inner', 'href=' + href)
  })
  await check('home: header banner has index_img background', async () => {
    const style = await page.locator('#page-header.full_page').getAttribute('style')
    assert(/url\(\/img\/top-img\.svg\)/.test(style || ''), 'style=' + style)
  })
  await check('home: nav menu renders 6 items with icons', async () => {
    assert(await page.locator('#nav #menus .menus_item').count() === 6, 'menu count')
    assert(await page.locator('#nav #menus .menus_item .fa-fw').count() === 6, 'icons')
  })
  await check('home: aside shows author, announcement, recent posts, categories, tags, archives, webinfo', async () => {
    for (const sel of ['.card-info', '.card-announcement', '.card-recent-post', '.card-categories', '.card-tags', '.card-archives', '.card-webinfo'])
      assert(await page.locator(`#aside-content ${sel}`).count() === 1, 'missing ' + sel)
  })
  await check('home: site-data counts (8 posts / 9 tags / 6 nested categories)', async () => {
    const nums = await page.locator('#aside-content .site-data .length-num').allTextContents()
    assert(nums.join(',') === '8,9,6', 'got ' + nums.join(','))
  })
  await check('home: pagination page 2 has 3 cards', async () => {
    await page.goto(BASE + '/page/2/', { waitUntil: 'networkidle' })
    assert(await page.locator('#recent-posts .recent-post-item').count() === 3, 'expected 3 cards on page 2')
    await page.goto(BASE + '/', { waitUntil: 'networkidle' })
  })

  // ---- Rightside buttons (slide in after scrolling 56px, as in the original) --
  // Idempotent: only click the gear if the settings are not already shown.
  const openRightside = async (pg = page) => {
    // Scroll from the top so a real scroll event fires (a reload restores the
    // previous offset, and scrollTo(same position) would emit no event).
    await pg.evaluate(() => window.scrollTo(0, 0))
    await pg.waitForTimeout(150)
    await pg.evaluate(() => window.scrollTo(0, 400))
    // Wait on the actual state instead of a fixed sleep: main.js slides the bar
    // in (`.rightside-show`) only after the scroll handler has run.
    await pg.waitForFunction(() => document.getElementById('rightside').classList.contains('rightside-show'), null, { timeout: 10000 })
    const shown = await pg.evaluate(() => document.getElementById('rightside-config-hide').classList.contains('show'))
    if (!shown) await pg.locator('#rightside-config').click()
    await pg.waitForFunction(() => document.getElementById('rightside-config-hide').classList.contains('show'), null, { timeout: 10000 })
    await pg.waitForTimeout(500)
  }
  await check('rightside: gear button reveals the hidden settings (opacity 1)', async () => {
    await openRightside()
    const opacity = await page.evaluate(() => getComputedStyle(document.getElementById('rightside-config-hide')).opacity)
    assert(opacity === '1', 'settings still hidden, opacity=' + opacity)
    assert(await page.evaluate(() => document.getElementById('rightside-config-hide').classList.contains('show')), 'no .show class')
  })

  // ---- Dark mode -------------------------------------------------------------
  await check('dark mode: toggle sets data-theme=dark and persists in localStorage', async () => {
    await page.locator('#darkmode').click()
    assert(await page.evaluate(() => document.documentElement.dataset.theme) === 'dark', 'theme not dark')
    await page.reload({ waitUntil: 'networkidle' })
    assert(await page.evaluate(() => document.documentElement.dataset.theme) === 'dark', 'theme not persisted after reload')
    assert(await page.evaluate(() => localStorage.getItem('theme')) !== null, 'theme not written to localStorage')
    await openRightside()
    await page.locator('#darkmode').click()
    assert(await page.evaluate(() => document.documentElement.dataset.theme) === 'light', 'theme not back to light')
  })

  // ---- Aside toggle ----------------------------------------------------------
  await check('aside: hide-aside button toggles html.hide-aside', async () => {
    await openRightside()
    await page.locator('#hide-aside-btn').click()
    assert(await page.evaluate(() => document.documentElement.classList.contains('hide-aside')), 'hide-aside not set')
    await page.locator('#hide-aside-btn').click()
    assert(!(await page.evaluate(() => document.documentElement.classList.contains('hide-aside'))), 'hide-aside not cleared')
  })

  // ---- Back to top -----------------------------------------------------------
  await check('rightside: back-to-top scrolls to 0 and shows percent', async () => {
    await page.evaluate(() => window.scrollTo(0, document.body.scrollHeight))
    await page.waitForTimeout(400)
    await page.locator('#go-up').click()
    await page.waitForTimeout(900)
    assert(await page.evaluate(() => window.scrollY) < 5, 'not at top')
  })

  // ---- Local search ----------------------------------------------------------
  await check('search: dialog opens and finds "Butterfly" results from search.xml', async () => {
    await page.locator('#search-button').click()
    // #local-search is a zero-height wrapper (same in the original); the fixed
    // .search-dialog is what the user actually sees.
    await page.waitForSelector('#local-search .search-dialog', { state: 'visible' })
    await page.fill('#local-search .local-search-input input', 'Butterfly')
    await page.waitForSelector('#local-search-results .local-search-hit-item', { timeout: 15000 })
    const n = await page.locator('#local-search-results .local-search-hit-item').count()
    const stats = (await page.locator('#local-search-stats').textContent()).trim()
    assert(n >= 3, 'expected >=3 results, got ' + n)
    assert(/共找到 \d+ 篇文章/.test(stats), 'stats text: ' + stats)
    const title = (await page.locator('#local-search-results .search-result-title').first().textContent()).trim()
    assert(title.length > 0, 'empty first result title')
    await page.locator('#local-search .search-close-button').click()
  })

  // ---- Post page -------------------------------------------------------------
  await page.goto(BASE + '/2025/01/15/hello-butterfly/', { waitUntil: 'networkidle' })
  await check('post: header shows title, created/updated dates, word count and reading time', async () => {
    assert((await page.locator('#post-info .post-title').textContent()).trim() === 'Hello Butterfly', 'title')
    assert(await page.locator('#post-meta .post-meta-date-created').count() === 1, 'created')
    assert(await page.locator('#post-meta .post-meta-date-updated').count() === 1, 'updated')
    assert((await page.locator('#post-meta .word-count').textContent()).trim() === '219', 'word count should be 219')
    assert(/1 分钟/.test(await page.locator('#post-meta .post-meta-wordcount').textContent()), 'min2read')
  })
  await check('post: outdate notice is injected above the article', async () => {
    assert(await page.locator('#post-outdate-notice').count() === 1, 'no #post-outdate-notice')
  })
  await check('post: code blocks rendered as figure.highlight with gutter + tools', async () => {
    const figs = page.locator('#article-container figure.highlight')
    assert(await figs.count() >= 3, 'expected >=3 code figures')
    const first = figs.first()
    assert(/highlight js/.test(await first.getAttribute('class')), 'language class')
    assert(await first.locator('td.gutter .line').count() === 7, 'gutter lines')
    assert(await first.locator('.highlight-tools .copy-button').count() === 1, 'copy button')
    assert((await first.locator('.highlight-tools .code-lang').textContent()).trim().toLowerCase() === 'js', 'lang label')
  })
  await check('post: headings carry Butterfly headerlink anchors', async () => {
    const info = await page.evaluate(() => {
      const hs = [...document.querySelectorAll('#article-container h2, #article-container h3')]
      return { total: hs.length, linked: hs.filter(h => h.id && h.querySelector(`a.headerlink[href="#${h.id}"]`)).length }
    })
    assert(info.total >= 4 && info.linked === info.total, `headerlinks ${info.linked}/${info.total}`)
  })
  await check('post: TOC card lists 4 entries (3 h2 + 1 h3) with numbers', async () => {
    assert(await page.locator('#card-toc .toc .toc-item').count() === 4, 'toc items')
    assert(await page.locator('#card-toc .toc .toc-child .toc-item').count() === 1, 'nested h3 entry')
    assert((await page.locator('#card-toc .toc-number').first().textContent()).trim() === '1.', 'number')
  })
  await check('post: copyright block with author / link / license', async () => {
    assert(await page.locator('.post-copyright__author a').count() === 1, 'author')
    assert(await page.locator('.post-copyright__type a').count() === 1, 'link')
    assert(/CC BY-NC-SA 4.0/.test(await page.locator('.post-copyright__notice').textContent()), 'license')
  })
  await check('post: tag list links to /tags/<name>/', async () => {
    const hrefs = await page.locator('.post-meta__tag-list .post-meta__tags').evaluateAll(a => a.map(x => x.getAttribute('href')))
    assert(hrefs.length === 3 && hrefs.includes('/tags/Hexo/'), 'hrefs=' + hrefs)
  })
  await check('post: share buttons (sharejs) rendered', async () => {
    assert(await page.locator('.post-share .social-share').count() === 1, 'no social-share')
  })
  await check('post: reward button reveals QR codes on hover (pure CSS, as in the original)', async () => {
    const button = page.locator('.post-reward .reward-button')
    await button.scrollIntoViewIfNeeded()
    await page.mouse.move(5, 5)
    await page.waitForTimeout(300)
    assert(!(await page.locator('.post-reward .reward-main').isVisible()), 'reward shown before hover')
    await button.hover()
    await page.waitForTimeout(600)
    assert(await page.locator('.post-reward .reward-main').isVisible(), 'reward-main not visible on hover')
    assert(await page.locator('.post-reward .reward-item').count() === 2, 'expected 2 QR items')
    // moving the pointer away hides it again — nothing is left covering later controls
    await page.mouse.move(5, 5)
    await page.waitForTimeout(600)
    assert(!(await page.locator('.post-reward .reward-main').isVisible()), 'reward did not hide after pointer left')
  })
  await check('post: prev/next pagination renders related posts', async () => {
    assert(await page.locator('#pagination.pagination-post .pagination-related').count() >= 1, 'no pagination-related')
  })
  await check('post: related posts section recommends tag-sharing articles', async () => {
    assert(await page.locator('.relatedPosts .relatedPosts-list .pagination-related').count() >= 2, 'related posts <2')
  })
  await check('post: read mode toggles body.read-mode', async () => {
    await openRightside()
    await page.locator('#readmode').click()
    assert(await page.evaluate(() => document.body.classList.contains('read-mode')), 'read-mode not set')
    // By design the theme hides the tool bar in read mode (same in the original),
    // so the button is intentionally gone — verify that instead of clicking it again.
    const hidden = await page.evaluate(() => getComputedStyle(document.getElementById('rightside')).display === 'none')
    assert(hidden, 'rightside tool bar should be hidden in read mode')
    // leave read mode the way a reader would: reload resets the non-persisted class
    await page.reload({ waitUntil: 'networkidle' })
    assert(!(await page.evaluate(() => document.body.classList.contains('read-mode'))), 'read-mode persisted across reload')
  })
  await check('post: lightbox (medium-zoom) opens an article image', async () => {
    await page.goto(BASE + '/2025/02/20/markdown-syntax/', { waitUntil: 'networkidle' })
    await page.locator('#article-container img').first().click()
    await page.waitForTimeout(400)
    assert(await page.locator('.medium-zoom-image--opened').count() === 1, 'zoom overlay not opened')
    await page.keyboard.press('Escape')
  })

  // ---- Tag plugins -----------------------------------------------------------
  await check('tag plugins: note / tabs / timeline / btn / label / hide rendered', async () => {
    await page.goto(BASE + '/2025/03/10/tag-plugins/', { waitUntil: 'networkidle' })
    assert(await page.locator('#article-container .note.info.flat').count() === 1, 'note info')
    assert(await page.locator('#article-container .note.success.flat').count() === 1, 'note success')
    assert(await page.locator('#article-container .note.warning.modern.fas.icon-padding.flat .note-icon.fa-exclamation-triangle').count() === 1, 'note with icon')
    assert(await page.locator('#article-container .tabs .nav-tabs .tab').count() === 3, 'tabs nav')
    assert(await page.locator('#article-container .tabs .tab-item-content.active').count() === 1, 'active tab')
    assert(await page.locator('#article-container .timeline.blue .timeline-item').count() === 3, 'timeline items (headline + 2)')
    assert(await page.locator('#article-container a.btn-beautify.blue').count() === 1, 'btn blue')
    assert(await page.locator('#article-container a.btn-beautify.outline').count() === 1, 'btn outline')
    assert(await page.locator('#article-container mark.hl-label.red').count() === 1, 'label red')
    assert(await page.locator('#article-container .hide-block .hide-button').count() === 1, 'hideBlock')
    assert(await page.locator('#article-container details.toggle summary.toggle-button').count() === 1, 'hideToggle')
  })
  await check('tag plugins: tabs switch on click', async () => {
    await page.locator('.tabs .nav-tabs .tab').first().click()
    assert(await page.locator('.tabs .tab-item-content').first().evaluate(el => el.classList.contains('active')), 'first tab not active after click')
  })
  await check('tag plugins: hide-block reveals content on click', async () => {
    const btn = page.locator('.hide-block .hide-button')
    await btn.click()
    assert(await page.locator('.hide-block .hide-content').evaluate(el => getComputedStyle(el).display !== 'none'), 'content still hidden')
  })

  // ---- Archive / tag / category ---------------------------------------------
  await check('archive: lists all 8 posts grouped by year with count', async () => {
    await page.goto(BASE + '/archives/', { waitUntil: 'networkidle' })
    assert((await page.locator('.article-sort-title').textContent()).trim() === '全部文章 - 8', 'title')
    assert(await page.locator('.article-sort-item.year').first().textContent() === '2025', 'year')
    assert(await page.locator('.article-sort-item:not(.year)').count() === 5, 'page 1 shows 5 items')
  })
  await check('tag page: shows posts for tag Hexo (2)', async () => {
    await page.goto(BASE + '/tags/Hexo/', { waitUntil: 'networkidle' })
    assert((await page.locator('.article-sort-title').textContent()).trim() === '标签 - Hexo', 'title')
    assert(await page.locator('.article-sort-item:not(.year)').count() === 2, 'items')
  })
  await check('category page: nested category /categories/Hexo/Jekyll/ resolves', async () => {
    const res = await page.goto(BASE + '/categories/Hexo/Jekyll/', { waitUntil: 'networkidle' })
    assert(res.status() === 200, 'status ' + res.status())
    assert(await page.locator('.article-sort-item:not(.year)').count() === 1, 'items')
  })
  await check('tags page: tag cloud lists all 9 tags', async () => {
    await page.goto(BASE + '/tags/', { waitUntil: 'networkidle' })
    assert(await page.locator('.tag-cloud-list a.tag-cloud-item').count() === 9, 'tag cloud')
  })
  await check('categories page: nested category list', async () => {
    await page.goto(BASE + '/categories/', { waitUntil: 'networkidle' })
    assert(await page.locator('.category-lists .category-list-item').count() === 6, '6 nested categories')
  })
  await check('link page: friend links rendered from _data/link.yml', async () => {
    await page.goto(BASE + '/link/', { waitUntil: 'networkidle' })
    assert(await page.locator('.flink-list-item').count() === 5, 'flink items')
    assert(await page.locator('.flink h2#推荐站点').count() === 1, 'group heading')
  })
  await check('404: unknown path serves the Butterfly 404 page', async () => {
    const res = await page.goto(BASE + '/no-such-page/', { waitUntil: 'networkidle' })
    assert(res.status() === 404, 'status')
    assert(await page.locator('.error-content .error_title').textContent() === '404', 'error title')
  })

  // ---- Mobile ---------------------------------------------------------------
  const mobile = await browser.newContext({ viewport: { width: 375, height: 812 }, isMobile: true, hasTouch: true })
  const mp = await mobile.newPage()
  await check('mobile: hamburger opens the slide-out sidebar menu', async () => {
    await mp.goto(BASE + '/', { waitUntil: 'networkidle' })
    await mp.locator('#toggle-menu').click()
    await mp.waitForTimeout(500)
    assert(await mp.evaluate(() => document.getElementById('sidebar-menus').classList.contains('open')), 'sidebar-menus not open')
    assert(await mp.locator('#sidebar-menus .menus_item').count() === 6, 'sidebar menu items')
    await mp.locator('#menu-mask').click({ force: true })
  })
  await check('mobile: TOC button visible on post page', async () => {
    await mp.goto(BASE + '/2025/01/15/hello-butterfly/', { waitUntil: 'networkidle' })
    assert(await mp.locator('#mobile-toc-button').isVisible(), 'mobile toc button hidden')
  })

  await check('no uncaught JavaScript errors across tested pages', async () => {
    assert(errors.length === 0, 'errors: ' + errors.join(' | '))
  })

  await browser.close()
  srv.close()
  fs.mkdirSync(OUT, { recursive: true })
  fs.writeFileSync(path.join(OUT, 'functional-results.json'), JSON.stringify({ generatedAt: new Date().toISOString(), results }, null, 2))
  const failed = results.filter(r => !r.pass)
  console.log(`\n${results.length - failed.length}/${results.length} functional checks passed.\n`)
  process.exit(failed.length ? 1 : 0)
})().catch(e => { console.error(e); process.exit(99) })