// Build (if Ruby is available) and run visual + functional test suites.
// Usage: node run-all.js [--skip-build]
const { spawnSync } = require('child_process')
const path = require('path')
const fs = require('fs')

const root = path.join(__dirname, '..')
const skipBuild = process.argv.includes('--skip-build')
const env = { ...process.env, PATH: [process.env.RUBY_BIN, 'C:/Ruby40-x64/bin', process.env.PATH].filter(Boolean).join(';') }

if (!skipBuild) {
  console.log('Building Jekyll site…')
  const r = spawnSync('bundle', ['exec', 'jekyll', 'build', '--trace', '--destination', '_site'], { cwd: root, env, stdio: 'inherit', shell: true })
  if (r.status !== 0) { console.error('Jekyll build failed'); process.exit(r.status || 1) }
}
if (!fs.existsSync(path.join(root, '_site', 'index.html'))) {
  console.error('_site/index.html not found — build the site first'); process.exit(2)
}
const v = spawnSync('node', [path.join(__dirname, 'visual-compare.js')], { cwd: __dirname, stdio: 'inherit' })
const f = spawnSync('node', [path.join(__dirname, 'functional.js')], { cwd: __dirname, stdio: 'inherit' })
console.log(`\nSummary: visual=${v.status === 0 ? 'PASS' : 'FAIL'}  functional=${f.status === 0 ? 'PASS' : 'FAIL'}`)
process.exit(v.status === 0 && f.status === 0 ? 0 : 1)