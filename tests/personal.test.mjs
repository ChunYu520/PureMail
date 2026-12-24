import {test, beforeEach} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {registerHooks, stripTypeScriptTypes} from 'node:module'

// Run the installed ArkTS directly. Supply in-memory I/O at the test boundary.
const read = path => readFileSync(path, 'utf8')
const requests = []
let token, respond, cached, cacheFailed
globalThis.AppStorage = {setOrCreate() {}}
globalThis.testUtil = {
  Type:{BASIC_URL_SAFE:1},
  Base64Helper:class {decodeSync(value){return Buffer.from(value,'base64url')}},
  TextDecoder:class {decodeToString(bytes){return bytes.toString('utf8')}}
}
const prefValues=new Map()
const prefStore={
  getSync:(key,initial)=>prefValues.get(key)??initial,
  putSync:(key,value)=>prefValues.set(key,value),
  flush:async()=>{}
}
globalThis.testPreferences={getPreferences:async()=>prefStore}
globalThis.io = {
  http: {
    RequestMethod: {PATCH:'PATCH', POST:'POST', DELETE:'DELETE'}, HttpDataType:{STRING:1},
    createHttp: () => ({destroy(){}, request(url, options) {
      requests.push({url,...options})
      return respond(url,options)
    }})
  },
  AccountStore: {
    async getOAuthToken(){return token},
    async saveOAuthToken(id,value){token=value},
    async saveCachedMail(mail){if(cacheFailed) throw Error('disk'); cached=structuredClone(mail)},
    async saveMovedMail(id,mail){cached=structuredClone(mail)},
    async deleteCachedMail(){cached=null}
  }
}
const services = new Set(['AccountStore','SettingsStore'])
registerHooks({
  resolve(name,context,next) {
    if(name.startsWith('@kit.') || services.has(name.split('/').at(-1)))
      return {shortCircuit:true,url:'fixture:'+name.split('/').at(-1)}
    if(context.parentURL?.endsWith('.ets') && name.startsWith('.')) name+='.ets'
    return next(name,context)
  },
  load(url,context,next){
    if(url.startsWith('fixture:')) return {format:'module',shortCircuit:true,source:
      'export const {http,AccountStore}=globalThis.io; export const preferences=globalThis.testPreferences,image={},util=globalThis.testUtil,cryptoFramework={},workScheduler={},SettingsStore={},NotificationService={},common={},Want={},wantAgent={},notificationManager={}'}
    if(url.endsWith('.ets')) return {format:'module',shortCircuit:true,source:
      stripTypeScriptTypes(read(new URL(url)),{mode:'transform'})}
    return next(url,context)
  }
})
const load = name => import('../entry/src/main/ets/'+name+'.ets')
const {MailItem,MockData,MailAccount,AuthType,Folders} = await load('core/model/MailModels')
const {ReadPresentation: View} = await load('common/ReadPresentation')
const {MailActions} = await load('core/common/mail/MailActions')
const {GraphMailService} = await load('core/common/mail/GraphMailService')
const {OutgoingMail} = await load('core/common/mail/OutgoingMail')
const {OAuthToken} = await load('core/common/oauth/OAuthModels')
const {OAuthManager} = await load('core/common/oauth/OAuthManager')
const {OAuthProviders} = await load('core/common/oauth/OAuthProviders')
const {CoreFeatures} = await load('core/common/CoreFeatures')
const {Product} = await load('core/common/Product')
const {MailAi} = await load('core/common/MailAi')
let a,b,changes,warnings
const open = m => View.opened(m,()=>changes++,msg=>warnings.push(msg))
beforeEach(()=>{
  requests.length=0
  changes=0
  warnings=[]
  cached=null
  cacheFailed=false
  respond=async()=>({responseCode:200})
  token=Object.assign(new OAuthToken(),{provider:'microsoft',accessToken:'test',refreshToken:'old',expiresAt:Date.now()+300000})
  MockData.accounts=['a','b'].map(id=>Object.assign(new MailAccount(),{id,oauthProvider:'microsoft',authType:AuthType.OAuth2}))
  MockData.mails=MockData.accounts.map(({id})=>Object.assign(new MailItem(),{accountId:id,id:id+':1',serverId:'1',isStarred:true}))
  ;[a,b]=MockData.mails
})
test('personal identity, permissions and flags',()=>{
  assert.equal(Product.bundle,'com.yuki.puremail')
  assert.deepEqual(Object.keys(CoreFeatures).filter(k=>CoreFeatures[k]),['adaptiveLayout','multiWindow','forms','hdsVisual','remoteCamera'])
  const config=OAuthProviders.byKey('outlook')
  assert.equal(OAuthProviders.REDIRECT_URI,'http://localhost:53682/')
  assert.ok(!config.scopes.some(s=>s.includes('Calendars')))
  assert.equal(OAuthProviders.acceptsToken('a','microsoft','international'),false)
  const manifest=read('entry/src/main/module.json5')
  assert.match(manifest,/\$profile:form_config_personal/)
  assert.match(manifest,/MailWindowAbility/)
  assert.doesNotMatch(manifest+read('entry/src/main/resources/base/profile/route_map.json'),/PRIVACY_WINDOW|TodayMeetings|form_config\.json|Calendars\.Read/)
  const profile=JSON.parse(read('entry/src/main/resources/base/profile/form_config_personal.json'))
  assert.equal(profile.forms.length,3)
  assert.ok(profile.forms.every(f=>f.src==='./ets/card/PureMailCard.ets'))
})
test('delayed PATCH, quick return, reopen and cross-account counts',async()=>{
  const gate=Promise.withResolvers()
  respond=()=>gate.promise
  const task=open(a)
  await open(a)
  assert.equal(a.isRead,false)
  assert.equal(View.unread('inbox','a'),0)
  assert.equal(View.unread('starred','a'),0)
  assert.equal(View.unread('inbox','b'),1)
  gate.resolve({responseCode:200})
  await task
  await open(a)
  assert.equal(requests.length,1)
  assert.equal(requests[0].method,'PATCH')
  assert.deepEqual(JSON.parse(requests[0].extraData),{isRead:true})
  assert.equal(cached.isRead,true)
  assert.equal(changes,1)
  assert.equal(warnings.length,0)
})
test('offline rollback then successful retry',async()=>{
  respond=async()=>{throw Error('offline')}
  await open(a)
  assert.equal(changes,2)
  assert.equal(View.unread('inbox','a'),1)
  assert.equal(warnings.length,1)
  respond=async()=>({responseCode:200})
  await open(a)
  assert.equal(cached.isRead,true)
})
test('server rejection rolls back, disk failure after success reports stale cache',async()=>{
  respond=async()=>({responseCode:403})
  await open(a)
  assert.equal(View.isRead(a),false)
  cacheFailed=true
  respond=async()=>({responseCode:200})
  await open(a)
  assert.equal(View.isRead(a),true)
  assert.match(warnings[1],/缓存/)
})
test('expired token refresh keeps provider and previous refresh token',async()=>{
  token.expiresAt=0
  respond=async()=>({responseCode:200,result:'{"access_token":"new"}'})
  assert.equal(await OAuthManager.getAccessToken(MockData.accounts[0]),'new')
  assert.equal(token.provider,'microsoft')
  assert.equal(token.refreshToken,'old')
  assert.match(requests[0].extraData,/grant_type=refresh_token/)
})
test('flags, archive, trash and permanent deletion are scoped to one account',async()=>{
  await MailActions.setFlag(a,'star',false)
  assert.equal(a.isStarred,false)
  respond=async()=>({responseCode:201,result:JSON.stringify({id:'m'+requests.length})})
  await MailActions.fileMail(a,Folders.ARCHIVE)
  assert.equal(cached.folder,'archive')
  await MailActions.fileMail(a,Folders.TRASH)
  assert.equal(cached.folder,'trash')
  await MailActions.fileMail(a,Folders.TRASH,true)
  assert.equal(requests.at(-1).method,'DELETE')
  assert.deepEqual(MockData.mails,[b])
})
test('search uses attachment names and current account',()=>{
  a.attachments=[{name:'report.pdf'}]
  assert.deepEqual(MailAi.search(MockData.mailsByFolder('inbox','a'),'report',true,true),[a])
})
test('send, reply and forward Graph envelopes with attachment, no external transport',async()=>{
  for(const subject of ['test','Re: test','Fwd: test']){
    const mail=Object.assign(new OutgoingMail(),{subject,to:'test@example.invalid',body:'test',
      attachments:[{name:'test.txt',contentType:'text/plain',contentBytes:'YQ=='}]})
    await GraphMailService.send('test',mail)
    const req=requests.at(-1)
    assert.match(req.url,/\/me\/sendMail$/)
    const {message}=JSON.parse(req.extraData)
    assert.equal(message.subject,subject)
    assert.equal(message.attachments[0].contentBytes,'YQ==')
  }
})

test('personal OAuth callback validates state and recovers the account identity',async()=>{
  const flow={config:OAuthProviders.byKey('microsoft'),redirectUri:OAuthProviders.REDIRECT_URI,
    state:'local', verifier:'fixture'}
  const claims=Buffer.from(JSON.stringify({preferred_username:'me@example.invalid',sub:'id'})).toString('base64url')
  respond=async()=>({responseCode:200,result:JSON.stringify({access_token:'test',id_token:'x.'+claims+'.y'})})
  await assert.rejects(OAuthManager.complete(flow,flow.redirectUri+'?state=wrong&code=1'))
  assert.equal(requests.length,0)
  const result=await OAuthManager.complete(flow,flow.redirectUri+'?state=local&code=1')
  assert.equal(result.email,'me@example.invalid')
  assert.equal(result.provider,'microsoft')
})
test('notification target is consumed once and ignores enterprise reminders',async()=>{
  const {NotificationService}=await load('core/common/NotificationService')
  const parameters={puremailAccountId:'a',puremailMailId:'a:1'}
  NotificationService.captureLaunch({action:Product.bundle+'.OPEN_INBOX', parameters})
  assert.equal(NotificationService.takeLaunch().mailId,'a:1')
  assert.equal(NotificationService.takeLaunch().accountId,'')
  NotificationService.captureLaunch({parameters:{...parameters,puremailReminder:true}})
  assert.equal(NotificationService.takeLaunch().accountId,'')
})
test('a queued write uses the refreshed mail object and remains ordered with mark unread',async()=>{
  const task=open(a)
  const replacement=Object.assign(new MailItem(),a)
  MockData.mails=[replacement,b]
  const undo=MailActions.setFlag(replacement,'read',false)
  await Promise.all([task,undo])
  assert.deepEqual(requests.map(r=>JSON.parse(r.extraData).isRead),[true,false])
  assert.equal(cached.isRead,false)
  assert.equal(View.unread('inbox','a'),1)
})
test('phone and tablet use the same original sidebar breakpoint',async()=>{
  const {AdaptiveLayout}=await load('core/common/harmony/AdaptiveLayout')
  assert.equal(AdaptiveLayout.MEDIUM_MIN_VP,600)
  assert.equal(AdaptiveLayout.classify(599),'compact')
  assert.equal(AdaptiveLayout.classify(600),'medium')
  assert.equal(AdaptiveLayout.classify(1100),'expanded')
})

test('version triple tap opens developer settings and login has no tap delay',()=>{
  const pages='entry/src/main/ets/pages/'
  const routes=JSON.parse(read('entry/src/main/resources/base/profile/route_map.json')).routerMap
  assert.ok(routes.some(r=>r.name==='DeveloperSettings' && r.buildFunction==='DeveloperSettingsBuilder'))
  assert.match(read(pages+'About.ets'),/TapGesture\(\{ count: 3 \}\)[\s\S]*?row\[0\] === '版本'[\s\S]*?pushPathByName\('DeveloperSettings'/)
  const login=read(pages+'AddAccount.ets')
  assert.doesNotMatch(login,/LoginTaps|loginTaps|TapGesture/)
  assert.match(login,/DeveloperPreference.enterpriseLogin\(context\)/)
  assert.match(login,/OAuthManager.prepare\(work \? OAuthProviders.WORK_LOGIN : 'outlook'/)
})
test('enterprise registration defaults off, persists and rolls back on save failure',async()=>{
  const {DeveloperPreference:p}=await load('common/DeveloperPreference')
  prefValues.clear()
  assert.equal(await p.enterpriseLogin({}),false)
  await p.setEnterpriseLogin({},true)
  assert.equal(await p.enterpriseLogin({}),true)
  const flush=prefStore.flush
  prefStore.flush=async()=>{throw Error('disk')}
  try {
    await assert.rejects(p.setEnterpriseLogin({},false))
    assert.equal(await p.enterpriseLogin({}),true)
  } finally {prefStore.flush=flush}
  await p.setEnterpriseLogin({},false)
  assert.equal(await p.enterpriseLogin({}),false)
})
test('work login uses the requested registration for authorization, exchange and refresh only',async()=>{
  const {OAuthClient}=await load('core/common/oauth/OAuthClient')
  const clientId='4963b30a-3c71-419e-9111-bea180b130c5'
  const config=OAuthProviders.byKey(OAuthProviders.WORK_LOGIN)
  const personal=OAuthProviders.byKey('outlook')
  assert.notEqual(personal.clientId,clientId)
  assert.deepEqual(config.scopes,personal.scopes)
  assert.equal(CoreFeatures.organization,false)
  const redirect=OAuthProviders.REDIRECT_URI
  const auth=new URL(OAuthClient.buildAuthUrl(config,redirect,'state','challenge','',false))
  assert.equal(auth.searchParams.get('client_id'),clientId)
  assert.equal(auth.searchParams.get('redirect_uri'),redirect)
  assert.equal(auth.pathname,'/organizations/oauth2/v2.0/authorize')
  const claims=Buffer.from(JSON.stringify({preferred_username:'work@example.invalid'})).toString('base64url')
  respond=async()=>({responseCode:200,result:JSON.stringify({
    access_token:'test',refresh_token:'refresh',id_token:'x.'+claims+'.y'
  })})
  const result=await OAuthManager.complete({config,redirectUri:redirect,state:'state',verifier:'test'},
    redirect+'?state=state&code=fixture')
  token=result.token
  assert.equal(token.provider,OAuthProviders.WORK_LOGIN)
  token.expiresAt=0
  await OAuthManager.getAccessToken(MockData.accounts[0])
  assert.equal(requests.length,2)
  for(const req of requests){
    assert.equal(req.url,'https://login.microsoftonline.com/organizations/oauth2/v2.0/token')
    assert.equal(new URLSearchParams(req.extraData).get('client_id'),clientId)
  }
  assert.equal(token.provider,OAuthProviders.WORK_LOGIN)
  assert.equal(OAuthProviders.byKey('outlook').clientId,personal.clientId)
})
