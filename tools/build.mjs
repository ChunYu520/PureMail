import fs from 'node:fs'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import './assemble.mjs'

const studio = process.env.DEVECO_HOME || 'C:/Program Files/Huawei/DevEco Studio'
process.env.DEVECO_SDK_HOME ??= studio+'/sdk'
process.env.JAVA_HOME = studio+'/jbr'
process.env.PATH = studio+'/tools/node;'+studio+'/tools/ohpm/bin;'+process.env.PATH
const run = (tool,...args) => execFileSync(studio+'/tools/node/node.exe',
  [studio+'/tools/'+tool,...args], {stdio:'inherit'})
if (process.argv.includes('--install')) run('ohpm/bin/pm-cli.js','install')
run('hvigor/bin/hvigorw.js','--mode','module','-p','module=entry@default','-p',
  'product=default','-p','buildMode=debug','assembleHap','--no-daemon')

const output = 'entry/build/default/outputs/default/'
const app = JSON.parse(fs.readFileSync(output+'pack.info','utf8')).summary.app
const expected = JSON.parse(fs.readFileSync('AppScope/app.json5','utf8')).app
assert.equal(app.bundleName,'com.yuki.puremail')
assert.equal(app.version.code,expected.versionCode)
assert.equal(app.version.name,expected.versionName)
const signed = output+'entry-default-signed.hap'
assert.ok(fs.existsSync(signed),'Missing signed test HAP')
execFileSync(studio+'/jbr/bin/java.exe', ['-jar',
  studio+'/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar',
  'verify-app','-inFile',signed,'-outCertChain','.local/test.cer','-outProfile','.local/test.p7b'],
  {stdio:'inherit'})
