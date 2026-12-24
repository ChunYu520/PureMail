import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { createHash } from 'node:crypto'
import assert from 'node:assert/strict'

process.chdir(fileURLToPath(new URL('..', import.meta.url)))
const remote = 'https://github.com/ChunYu520/PureMail-Core.git'
const git = (...args) => execFileSync('git', ['--no-optional-locks', '-C', '.core', ...args], {encoding:'utf8'}).trim()
const read = f => fs.readFileSync(f, 'utf8')
const sha = read('core.lock').trim()
assert.match(sha, /^[0-9a-f]{40}$/)
if (!fs.existsSync('.core')) {
  execFileSync('git', ['clone', '--no-checkout', remote, '.core'])
  git('checkout', '--detach', sha)
}
assert.equal(git('remote','get-url','origin'), remote)
assert.equal(git('rev-parse','HEAD'), sha)
assert.equal(git('status','--porcelain','--ignored'), '', 'Expected a clean Core dependency')
const flags = JSON.parse(read('features.json'))
assert.deepEqual(Object.keys(flags).filter(k => flags[k]), ['adaptiveLayout'])
const { installCore } = await import('../.core/tools/install.mjs')
const { applyHarmonyManifest } = await import('../.core/tools/harmony.mjs')
const stage = fs.mkdtempSync('.stage-')
const index = '.local/generated.json'
const previous = fs.existsSync(index) ? JSON.parse(read(index)) : {}
const next = {}
const hash = file => createHash('sha256').update(fs.readFileSync(file)).digest('hex')
try {
  fs.cpSync('host', stage+'/ets/common', {recursive:true})
  const plan = installCore(stage, flags)
  assert.deepEqual(plan.permissions, [])
  const manifest = JSON.parse(read('entry/src/main/module.json5').replace(/,\s*([}\]])/g, '$1'))
  const original = structuredClone(manifest)
  applyHarmonyManifest(manifest, flags)
  assert.deepEqual(manifest, original)
  assert.deepEqual(manifest.module.requestPermissions, [{name:'ohos.permission.INTERNET'}])
  const outputs = new Map()
  for (const entry of fs.readdirSync(stage, {recursive:true, withFileTypes:true})) {
    if (!entry.isFile()) continue
    const src = path.join(entry.parentPath, entry.name)
    const relative = path.relative(stage,src).replaceAll('\\','/')
    // No forms or launcher shortcuts are registered in this product.
    if (relative.startsWith('resources/base/profile/')) continue
    const dest = 'entry/src/main/'+relative.replace(/^ets\//,'ets/core/').replace(/^resources\/rawfile\//,'resources/rawfile/core/')
    assert.match(dest, /^entry\/src\/main\/(ets\/core\/|resources\/(rawfile\/core\/|(?:base|dark)\/element\/harmony_))/)
    next[dest] = hash(src)
    if (fs.existsSync(dest)) {
      const current = hash(dest)
      if (current === next[dest]) continue
      assert.equal(current, previous[dest], 'Local edit detected: '+dest)
    }
    outputs.set(dest,src)
  }
  for (const dest of Object.keys(previous)) assert.ok(dest in next, 'Review obsolete output: '+dest)
  for (const [dest,src] of outputs) {
    fs.mkdirSync(path.dirname(dest), {recursive:true})
    fs.copyFileSync(src,dest)
  }
  fs.mkdirSync('.local',{recursive:true})
  fs.writeFileSync(index, JSON.stringify(next,null,2)+'\n')
  console.log('PureMail',sha,plan.modules,outputs.size,'files updated')
} finally {
  fs.rmSync(stage,{recursive:true})
}
