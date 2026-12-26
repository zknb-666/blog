// =============================================================================
// Visual regression: Butterfly for Jekyll vs. the Hexo Butterfly benchmark.
//   1. Screenshot the same URL on both sites (animations frozen, dynamic
//      timestamps blanked) and compute a pixel diff with pixelmatch.
//   2. Compare the DOM structure signature (tag + class chain of #body-wrap).
// Usage: node visual-compare.js [--hexo=<dir>] [--jekyll=<dir>] [--threshold=0.1]
// =============================================================================
const fs = require('fs')
const path = require('path')
const { chromium } = require('playwright')
const { PNG } = require('pngjs')
const pixelmatch = require('pixelmatch')
const { serve } = require('./serve')

const args = Object.fromEntries(process.argv.slice(2).map(a => a.replace(/^--/, '').split('=')))
const HEXO_DIR = args.hexo || process.env.HEXO_PUBLIC || path.join(require('os').tmpdir(), 'hexo-bench', 'public')
const JEKYLL_DIR = args.jekyll || process.env.JEKYLL_SITE || path.join(__dirname, '..', '_site')
const THRESHOLD = parseFloat(args.threshold || '0.1') // max allowed diff ratio (0..1) per page
const VIEWPORT = { width: 1280, height: 800 }
const OUT = path.join(__dirname, 'report')

const PAGES = [
  { name: 'home', path: '/' },
  { name: 'home-page2', path: '/page/2/' },
  { name: 'post-hello', path: '/2025/01/15/hello-butterfly/' },
  { name: 'post-markdown', path: '/2025/02/20/markdown-syntax/' },
  { name: 'post-tag-plugins', path: '/2025/03/10/tag-plugins/' },
  { name: 'post-no-cover', path: '/2025/06/30/no-cover/' },
  { name: 'archive', path: '/archives/' },
  { name: 'archive-year', path: '/archives/2025/' },
  { name: 'tag', path: '/tags/Hexo/' },
  { name: 'category', path: '/categories/Hexo/' },
  { name: 'category-nested', path: '/categories/Hexo/Jekyll/' },
  { name: 'tags-page', path: '/tags/' },
  { name: 'categories-page', path: '/categories/' },
  { name: 'link', path: '/link/' },
  { name: 'about', path: '/about/' },
  { name: '404', path: '/404.html' }
]

// Make both pages deterministic before a screenshot.
const STABILIZE = () => {
  const style = document.createElement('style')
  style.textContent = '*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important}'
  document.head.appendChild(style)
  document.querySelectorAll('#last-push-date,#runtimeshow').forEach(el => {
    el.textContent = ''
    el.removeAttribute('data-lastPushDate')
    el.removeAttribute('data-publishDate')
  })
  window.scrollTo(0, 0)
}

const STRUCTURE = () => {
  const root = document.querySelector('#body-wrap')
  if (!root) return []
  const out = []
  // Inside `figure.highlight` compare the skeleton (figure/table/tr/td/pre) but
  // not the spans within <pre>: those come from different highlight engines
  // (highlight.js vs Rouge) and legitimately tokenize differently.
  const walk = (el, depth, inCodePre) => {
    if (el.tagName === 'SCRIPT' || el.tagName === 'NOSCRIPT') return
    const cls = el.getAttribute('class') || ''
    const norm = cls.split(/\s+/).filter(Boolean).filter(c => !/^(active|is-active|loaded)$/.test(c)).sort().join('.')
    out.push(`${' '.repeat(depth)}${el.tagName.toLowerCase()}${norm ? '.' + norm : ''}${el.id ? '#' + el.id : ''}`)
    const skipChildren = el.closest('figure.highlight') && el.tagName === 'PRE'
    if (skipChildren) return
    for (const c of el.children) walk(c, depth + 1)
  }
  walk(root, 0, false)
  return out
}

async function shot(browser, base, urlPath, file) {
  const page = await browser.newPage({ viewport: VIEWPORT, deviceScaleFactor: 1 })
  const errors = []
  page.on('pageerror', e => errors.push(e.message))
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()) })
  await page.goto(base + urlPath, { waitUntil: 'networkidle', timeout: 60000 })
  await page.waitForTimeout(500)
  await page.evaluate(STABILIZE)
  await page.screenshot({ path: file, fullPage: true })
  const structure = await page.evaluate(STRUCTURE)
  await page.close()
  return { structure, errors }
}

function diffPng(a, b, out) {
  const imgA = PNG.sync.read(fs.readFileSync(a))
  const imgB = PNG.sync.read(fs.readFileSync(b))
  const w = Math.max(imgA.width, imgB.width)
  const h = Math.max(imgA.height, imgB.height)
  const norm = img => {
    const n = new PNG({ width: w, height: h })
    PNG.bitblt(img, n, 0, 0, img.width, img.height, 0, 0)
    return n
  }
  const A = norm(imgA)
  const B = norm(imgB)
  const diff = new PNG({ width: w, height: h })
  const n = pixelmatch(A.data, B.data, diff.data, w, h, { threshold: 0.1, includeAA: false })
  fs.writeFileSync(out, PNG.sync.write(diff))
  return { pixels: n, total: w * h, ratio: n / (w * h), heightA: imgA.height, heightB: imgB.height }
}

function lcsDiff(a, b) {
  // simple LCS-based line diff; returns counts of structurally different lines
  const m = a.length, n = b.length
  const dp = Array.from({ length: m + 1 }, () => new Array(n + 1).fill(0))
  for (let i = m - 1; i >= 0; i--) for (let j = n - 1; j >= 0; j--)
    dp[i][j] = a[i] === b[j] ? dp[i + 1][j + 1] + 1 : Math.max(dp[i + 1][j], dp[i][j + 1])
  return { common: dp[0][0], onlyA: m - dp[0][0], onlyB: n - dp[0][0] }
}

;(async () => {
  if (!fs.existsSync(HEXO_DIR)) { console.error(`Hexo benchmark not found: ${HEXO_DIR}`); process.exit(2) }
  if (!fs.existsSync(JEKYLL_DIR)) { console.error(`Jekyll site not built: ${JEKYLL_DIR}`); process.exit(2) }
  fs.mkdirSync(OUT, { recursive: true })
  const hexoSrv = await serve(HEXO_DIR, 4101)
  const jekyllSrv = await serve(JEKYLL_DIR, 4102)
  const browser = await chromium.launch()
  const results = []
  console.log(`\nVisual comparison: Hexo (${HEXO_DIR}) vs Jekyll (${JEKYLL_DIR})\n`)
  for (const p of PAGES) {
    const fA = path.join(OUT, `${p.name}.hexo.png`)
    const fB = path.join(OUT, `${p.name}.jekyll.png`)
    const fD = path.join(OUT, `${p.name}.diff.png`)
    const [a, b] = await Promise.all([
      shot(browser, 'http://127.0.0.1:4101', p.path, fA),
      shot(browser, 'http://127.0.0.1:4102', p.path, fB)
    ])
    const px = diffPng(fA, fB, fD)
    const st = lcsDiff(a.structure, b.structure)
    const structRatio = (a.structure.length + b.structure.length) === 0 ? 0 : 2 * st.common / (a.structure.length + b.structure.length)
    const pass = px.ratio <= THRESHOLD && structRatio >= 0.9 && b.errors.length === 0
    results.push({ page: p.path, pixelDiff: +px.ratio.toFixed(4), structureMatch: +structRatio.toFixed(4), domA: a.structure.length, domB: b.structure.length, onlyHexo: st.onlyA, onlyJekyll: st.onlyB, heightHexo: px.heightA, heightJekyll: px.heightB, jsErrors: b.errors, pass })
    console.log(`${pass ? 'PASS' : 'FAIL'}  ${p.path.padEnd(40)} pixel=${(px.ratio * 100).toFixed(3).padStart(7)}%  dom=${(structRatio * 100).toFixed(2).padStart(6)}%  (hexo ${a.structure.length} / jekyll ${b.structure.length} nodes)${b.errors.length ? '  JS errors: ' + b.errors.length : ''}`)
  }
  await browser.close()
  hexoSrv.close(); jekyllSrv.close()
  const failed = results.filter(r => !r.pass)
  fs.writeFileSync(path.join(OUT, 'visual-results.json'), JSON.stringify({ threshold: THRESHOLD, generatedAt: new Date().toISOString(), results }, null, 2))
  console.log(`\n${results.length - failed.length}/${results.length} pages within threshold (${THRESHOLD * 100}% pixels, 90% DOM structure). Report: ${OUT}\n`)
  process.exit(failed.length ? 1 : 0)
})().catch(e => { console.error(e); process.exit(99) })