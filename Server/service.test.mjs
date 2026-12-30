// All HTTP requests terminate at our loopback port. No provider credentials,
// outgoing mail, account files, user defaults or production database are used.
import { test } from 'node:test'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { chmodSync, linkSync, mkdirSync, mkdtempSync, rmSync, statSync, symlinkSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { setTimeout as delay } from 'node:timers/promises'
import { createHash, scryptSync } from 'node:crypto'
import { service,ownerInvite } from './service.mjs'
import { privateDatabase } from './storage.mjs'

const minute = 60_000
const day = 1440 * minute
const password = 'synthetic fixture phrase 1'
const replacement = 'synthetic fixture phrase 2'
const verifier = 'local-only-synthetic-verifier-for-orbit-testing'
const hash = (value, encoding = 'hex') => createHash('sha256').update(value).digest(encoding)

async function fixture(t, overrides = {}, file=':memory:') {
  let now = Date.UTC(2026, 11, 28, 12)
  const mailbox = []
  const challenges = new Set()
  const google = {
    authorize(state, challenge) {
      challenges.add(challenge)
      // No browser navigates to this test URL.
      return 'https://identity.invalid/authorize?state=' + state
    },
    async exchange(code, proof) {
      if (!challenges.delete(hash(proof, 'base64url'))) throw Error('Missing provider proof')
      if (code === 'fail') throw Error('Provider offline')
      return {sub: 'local-' + code, email_verified: code !== 'unverified',
              email: code + '@example.invalid', name: code}
    }
  }
  const { server, db, sweep } = service({
    mail: async data => { mailbox.push(data) }, google, ...overrides,
    file, clock: () => now
  })
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  async function close() {
    if (!server.listening) return
    const closed = once(server, 'close')
    server.close()
    server.closeAllConnections()
    await closed
  }
  t.after(close)
  const origin = 'http://127.0.0.1:' + server.address().port
  async function request(path, body = {}, token, status = 200, options = {}) {
    const url = new URL('/v1/' + path, origin)
    assert.equal(url.origin, origin)
    const headers = { 'Content-Type': 'application/json' }
    if (token) headers.Authorization = 'Bearer ' + token
    const response = await fetch(url, {
      method: 'POST', headers, body: JSON.stringify(body), ...options,
      redirect: 'manual', signal: AbortSignal.timeout(4000)
    })
    const text = await response.text()
    assert.equal(response.status, status, path + ' returned ' + response.status + ' instead of ' + status)
    assert.equal(response.headers.get('Cache-Control'), 'no-store')
    assert.equal(response.headers.get('Referrer-Policy'), 'no-referrer')
    assert.equal(response.headers.get('X-Content-Type-Options'), 'nosniff')
    if (status === 302) return new URL(response.headers.get('Location'))
    const data = JSON.parse(text)
    if (status >= 400) assert.deepEqual(Object.keys(data), ['error'])
    return data
  }
  async function email(address, purpose = 'signup') {
    const data = await request('email', {email: address, purpose})
    assert.deepEqual(Object.keys(data), ['challenge'])
    assert.match(data.challenge, /^[a-zA-Z0-9_-]{43}$/)
    const item = mailbox.at(-1)
    assert.equal(item.email, address.trim().toLowerCase())
    assert.equal(item.purpose, purpose)
    if (item.code !== null) assert.match(item.code, /^\d{8}$/)
    return {email: address, code: item.code, challenge: data.challenge}
  }
  async function start() {
    const {url} = await request('google/start', {challenge: hash(verifier)})
    const state = new URL(url).searchParams.get('state')
    assert.ok(state)
    return state
  }
  async function callback(state, code, status = 302) {
    const result = await request('google/return?' + new URLSearchParams({state, code}), {}, null, status,
                                 {method:'GET', body:undefined})
    if (status !== 302) return result
    assert.equal(result.protocol, 'orbitstudy:')
    assert.equal(result.hostname, 'auth')
    assert.equal(result.pathname, '/complete')
    assert.deepEqual([...result.searchParams.keys()], ['ticket'])
    const ticket = result.searchParams.get('ticket')
    assert.ok(ticket)
    return {ticket, verifier}
  }
  async function login(code, status = 200) {
    return request('google/finish', await callback(await start(), code), null, status)
  }
  const friend = (user, other, action, status = 200) =>
    request('friend', {code: other.me.code, action}, user.token, status)
  const view = (user, status = 200) => request('view', {}, user.token, status)
  const presence = (user, state, seconds, enable, status = 200) =>
    request('presence', {state, seconds, enable}, user.token, status)

  // Wait for the HTTP handler to receive the request before triggering its wake-up.
  async function whileWaiting(user, cursor, trigger, status = 200) {
    const arrival = once(server, 'request', {signal: AbortSignal.timeout(1500)})
    let finished = false
    const pending = request('view', {cursor}, user.token, status).finally(() => { finished = true })
    await arrival
    await delay(20)
    assert.equal(finished, false, 'A matching cursor should wait for an update')
    await trigger()
    return pending
  }
  return {db, close, mailbox, request, email, start, callback, login, friend, view, presence, whileWaiting,
          inviteCode:(purpose,address)=>ownerInvite(db,purpose,address,now),advance(ms) { now += ms }, sweep}
}

const privateOptions={mail:null,google:null,privateAccounts:true}
test('private database rejects shared paths, alternate links and loose permissions without changing them',()=>{
  const dir=mkdtempSync(join(tmpdir(),'OrbitStorage.'))
  const file=join(dir,'test.sqlite')
  try {
    assert.equal(privateDatabase(file,true), file)
    assert.equal(statSync(file).mode & 0o777, 0o600)
    const alias=join(dir,'alias')
    symlinkSync(file,alias)
    assert.throws(()=>privateDatabase(alias))
    const copy=join(dir,'second')
    linkSync(file,copy)
    assert.throws(()=>privateDatabase(file),/private service database/)
    rmSync(copy)
    assert.equal(privateDatabase(file),file)
    chmodSync(file,0o640)
    assert.throws(()=>privateDatabase(file),/private service database/)
    assert.equal(statSync(file).mode & 0o777,0o640)
    chmodSync(file,0o600)
    chmodSync(dir,0o750)
    assert.throws(()=>privateDatabase(file),/private directory/)
    assert.equal(statSync(dir).mode & 0o777,0o750)
  } finally {rmSync(dir,{recursive:true,force:true})}
})

test('private host command writes a one-time code into a running isolated SQLite service',async t=>{
  // SQLite must not enter a workspace snapshot while its owner command
  // checks for a single link. Keep the production ownership checks intact.
  const dir=mkdtempSync(join(tmpdir(),'OrbitPrivate.'))
  let testServer
  try {
    const location=dir+'/Library/Application Support/OrbitServer'
    mkdirSync(location,{recursive:true,mode:0o700})
    const file=privateDatabase(location+'/server.sqlite',true)
    testServer=await fixture(t,privateOptions,file)
    const account='join@example.invalid'
    const invite=purpose=>execFileSync(process.execPath,[
      fileURLToPath(new URL('./invite.mjs',import.meta.url)),purpose,account
    ],{env:{ORBIT_DB:file},encoding:'utf8',stdio:['ignore','pipe','pipe']}).trim()
    const menu=input=>execFileSync('/bin/bash',['-p',fileURLToPath(new URL('./Orbit.command',import.meta.url))],
      {env:{HOME:dir,PATH:process.env.PATH,ORBIT_DB:dir+'/ignored.sqlite'},input,encoding:'utf8',timeout:4000,stdio:['pipe','pipe','pipe']})
    const screen=menu('2\n'+account+'\n'+account+'\n\n')
    assert.equal(screen.includes(account),false)
    const code=screen.match(/(?:[A-F0-9]{8}-){3}[A-F0-9]{8}/)?.[0]
    assert.ok(code)
    const record=await testServer.request('signup',{firstName:'Bir',lastName:'Kişi',email:account,password,code})
    assert.equal(record.me.name,'Bir Kişi')
    assert.throws(()=>invite('signup'))
    assert.match(invite('reset'),/^([A-F0-9]{8}-){3}[A-F0-9]{8}$/)
    const previous=testServer.db.prepare('SELECT proof FROM owner_codes').get().proof
    menu('3\nHAYIR\n')
    assert.equal(testServer.db.prepare('SELECT proof FROM owner_codes').get().proof,previous)
    const reset=menu('3\nEVET\n'+account+'\n'+account+'\n\n')
    assert.match(reset,/(?:[A-F0-9]{8}-){3}[A-F0-9]{8}/)
    assert.notEqual(testServer.db.prepare('SELECT proof FROM owner_codes').get().proof,previous)
  } finally {
    await testServer?.close()
    rmSync(dir,{recursive:true,force:true})
  }
})

test('private registration needs an owner invitation for this address and both names',async t=>{
  const {db,request,inviteCode,view}=await fixture(t,privateOptions)
  assert.deepEqual(await request('options'),{version:1,emailEnabled:false,googleEnabled:false,inviteEnabled:true})
  const input={firstName:'Ada',lastName:'Öz',email:'ada@example.invalid',password}
  await request('signup',input,null,400)
  await request('email',{email:input.email,purpose:'signup'},null,503)
  await request('google/start',{},null,503)
  await request('invite',input,null,401)
  const stale=inviteCode('signup',input.email)
  const code=inviteCode('signup',input.email)
  assert.match(code,/^([A-F0-9]{8}-){3}[A-F0-9]{8}$/)
  assert(!JSON.stringify(db.prepare('SELECT * FROM owner_codes').all()).includes(code.replaceAll('-','')))
  await request('signup',{...input,code:stale},null,400)
  await request('signup',{...input,code,lastName:'  '},null,400)
  await request('signup',{...input,code,email:'another@example.invalid'},null,400)
  await request('reset',{...input,code},null,400)
  const account=await request('signup',{...input,code:code.toLowerCase()})
  assert.equal(account.me.name,'Ada Öz')
  assert.equal(account.me.sharing,false)
  assert.equal((await view(account)).me.email,input.email)
  await request('signup',{...input,code},null,400)
  assert.throws(()=>inviteCode('signup',input.email))
  assert.equal(db.prepare('SELECT count(*) AS n FROM owner_codes').get().n,0)
  const raw=db.prepare('SELECT * FROM users').get()
  assert.equal(raw.hash,scryptSync(password,raw.salt,64,{N:131072,r:8,p:1,maxmem:192*1024*1024}).toString('hex'))
  assert(!JSON.stringify(raw).includes(password))
})

test('owner codes expire, password reset is one-use and revokes all sessions while preserving friendships',async t=>{
  const {inviteCode,request,view,friend,advance,sweep,db}=await fixture(t,privateOptions)
  const input={firstName:'A',lastName:'B',email:'a@example.invalid',password}
  const expired=inviteCode('signup',input.email)
  advance(day)
  await request('signup',{...input,code:expired},null,400)
  sweep()
  assert.equal(db.prepare('SELECT count(*) AS n FROM owner_codes').get().n,0)
  const a=await request('signup',{...input,code:inviteCode('signup',input.email)})
  const a2=await request('login',{email:input.email,password})
  const b=await request('signup',{...input,email:'b@example.invalid',firstName:'B',code:inviteCode('signup','b@example.invalid')})
  await friend(a,b,'invite');await friend(b,a,'accept')
  const stale=inviteCode('reset',input.email)
  advance(15*minute)
  await request('reset',{...input,code:stale,password:replacement},null,400)
  const change={email:input.email,code:inviteCode('reset',input.email),password:replacement}
  await request('reset',{...change,email:b.me.email},null,400)
  assert.deepEqual(await request('reset',change),{ok:true})
  await request('reset',change,null,400)
  await view(a,401);await view(a2,401)
  await request('login',{email:input.email,password},null,401)
  const renewed=await request('login',{email:input.email,password:replacement})
  assert.deepEqual(renewed.me,a.me)
  assert.equal(renewed.friends[0].code,b.me.code)
})

test('server restart keeps accounts and accepted edges but drops presence and unused codes', async t => {
  const dir=mkdtempSync(join(tmpdir(),'OrbitPersistence.'))
  const file=dir+'/test.sqlite'
  const first=await fixture(t,{},file)
  let second
  try {
    const a=await first.login('one')
    const b=await first.login('two')
    await first.friend(a,b,'invite')
    await first.friend(b,a,'accept')
    await first.presence(a,'study',222,true)
    assert.equal((await first.view(b)).friends[0].seconds,222)
    const pending=await first.email('unused@example.invalid')
    await first.close()
    second=await fixture(t,{},file)
    const after=await second.view(b)
    assert.equal(after.me.code,b.me.code)
    assert.deepEqual(after.friends,[{name:a.me.name,code:a.me.code,relation:'friend',state:'away'}])
    assert.equal((await second.view(a)).me.sharing,false)
    await second.request('signup',{...pending,name:'Test',password},null,400)
    assert.equal((await second.login('one')).me.code,a.me.code)
  } finally {
    await first.close()
    await second?.close()
    rmSync(dir,{recursive:true,force:true})
  }
})

test('email signup, salted scrypt, session digests and reset across devices', async t => {
  const {request, email, view, presence, db, login, whileWaiting} = await fixture(t)
  const credentials = await email('  Ada@Example.invalid ')
  const entry = {...credentials, name: ' Ada ', password}
  await request('signup', {...entry, password: 'too short'}, null, 400)
  await request('signup', {...entry, name: 'Invalid\nlabel'}, null, 400)
  const account = await request('signup', entry)
  assert.equal(account.me.email, 'ada@example.invalid')
  assert.equal(account.me.name, 'Ada')
  assert.equal(account.me.sharing, false)
  assert.match(account.me.code, /^[A-F0-9]{12}$/)
  assert.deepEqual(account.friends, [])
  await request('signup', entry, null, 400)
  assert.equal((await email(account.me.email)).code, null)
  const user = () => db.prepare('SELECT * FROM users WHERE email=?').get(account.me.email)
  const original = user()
  assert.match(original.salt, /^[a-f0-9]{32}$/)
  assert.equal(original.hash, scryptSync(password, original.salt, 64,
    {N: 131072, r: 8, p: 1, maxmem: 192 * 1024 * 1024}).toString('hex'))
  assert.equal(JSON.stringify(original).includes(password), false)
  assert.equal(db.prepare('SELECT id FROM sessions').get().id, hash(account.token))
  await login('ada', 409) // A verified Google email must not silently link to a password account.
  const details = {email: account.me.email, password}
  await request('login', {...details, password: replacement}, null, 401)
  const second = await request('login', details)
  assert.notEqual(second.token, account.token)
  const active = await presence(account, 'study', 42, true)
  const reset = {...await email(details.email, 'reset'), password: replacement}
  const result = await whileWaiting(account, active.cursor, async () => {
    assert.deepEqual(await request('reset', reset), {ok:true})
  }, 401)
  assert.equal(result.error, 'session')
  assert.notEqual(user().salt, original.salt)
  assert.notEqual(user().hash, original.hash)
  assert.equal(db.prepare('SELECT count(*) AS n FROM sessions').get().n, 0)
  await view(account, 401)
  await view(second, 401)
  await request('reset', reset, null, 400)
  await request('login', details, null, 401)
  const restored = await request('login', {...details, password: replacement})
  assert.equal(restored.me.code, account.me.code)
  assert.equal(restored.me.sharing, false)
})

test('codes are purpose-bound, single use and expire at ten minutes', async t => {
  const {email, request, advance, db} = await fixture(t)
  const address = 'local@example.invalid'
  const stale = {...await email(address), name: 'Local', password}
  const current = {...await email(address), name: 'Local', password}
  await request('signup', stale, null, 400)
  await request('reset', current, null, 400)
  await request('signup', {...current, email:'other@example.invalid'}, null, 400)
  for (let i = 0; i < 5; i++) {
    await request('signup', {...current, code:'invalid'}, null, 400)
  }
  await request('signup', current, null, 400)
  const fresh = {...await email(address), name: 'Local', password}
  assert.equal((await email(address, 'reset')).code, null)
  await request('email', {email:address, purpose:'signup'}, null, 429)
  advance(10 * minute)
  await request('signup', fresh, null, 400)
  assert.equal(db.prepare('SELECT count(*) AS n FROM users').get().n, 0)
})

test('malformed requests, unauthenticated access and unavailable mail or Google', async t => {
  const {request} = await fixture(t, {google:null, mail:async () => { throw Error('mail unavailable') }})
  await request('view', {}, null, 401)
  await request('view', {}, 'no-session', 401)
  await request('view', {}, null, 400, {body:'not json'})
  await request('view', [], null, 400)
  await request('view', {name:'x'.repeat(8200)}, null, 413)
  await request('view', {}, null, 400, {headers:{'Content-Type':'text/plain'}})
  await request('email', {email:'invalid', purpose:'signup'}, null, 400)
  await request('email', {email:'test@example.invalid', purpose:'signup'}, null, 503)
  assert.deepEqual(await request('options'),{version:1,emailEnabled:true,googleEnabled:false})
  await request('google/start', {challenge:hash(verifier)}, null, 503)
})

test('Google callback, app verifier, one-time ticket, verified identity, expiry and logout', async t => {
  const {request, start, callback, login, view, advance, email, db} = await fixture(t)
  await request('google/start', {challenge:'short'}, null, 400)
  await callback('missing', 'user', 400)
  for (const code of ['unverified','fail','']) {
    const state = await start()
    const result = await request('google/return?' + new URLSearchParams({state, code}), {}, null, 302,
                                 {method:'GET', body:undefined})
    assert.equal(result.href,'orbitstudy://auth/complete?error='+(code?'google':'cancelled'))
    await callback(state, 'user', 400)
  }
  const expired = await start()
  advance(5 * minute)
  await callback(expired, 'user', 400)
  const old = await callback(await start(), 'user')
  advance(minute)
  await request('google/finish', old, null, 400)
  const state = await start()
  const ticket = await callback(state, 'user')
  await callback(state, 'user', 400)
  await request('google/finish', {...ticket, verifier:'different'}, null, 400)
  const account = await request('google/finish', ticket)
  await request('google/finish', ticket, null, 400)
  assert.equal(db.prepare('SELECT hash FROM users').get().hash, null)
  assert.equal((await email(account.me.email, 'reset')).code, null)
  const next = await login('user')
  assert.equal(next.me.code, account.me.code)
  await request('logout', {}, account.token)
  await view(account, 401)
  await view(next)
  advance(30 * day)
  await view(next, 401)
})

test('long Google names keep whole characters at the length limit', async t => {
  let name
  const {login} = await fixture(t, {google: {
    authorize: state => 'https://identity.invalid/authorize?state=' + state,
    exchange: async code => ({sub: code, email_verified: true, email: code + '@example.invalid', name})
  }})
  for (const [code, value, expected] of [
    ['fits', 'a'.repeat(46) + '\u{1f30a}b', 'a'.repeat(46) + '\u{1f30a}'],
    ['cut', 'a'.repeat(47) + '\u{1f30a}', 'a'.repeat(47)],
    ['blank', '\u200b', 'Orbit']
  ]) {
    name = value
    assert.equal((await login(code)).me.name, expected)
  }
})

test('only accepted friends see study data, with immediate revocation', async t => {
  const {request, login, friend, view, presence, db} = await fixture(t)
  const ada = await login('ada')
  const lin = await login('lin')
  const mat = await login('mat')
  await presence(ada, 'study', 5400, true)
  assert.deepEqual((await view(lin)).friends, [])
  await friend(ada, ada, 'invite', 404)
  await friend(ada, lin, 'accept', 400)
  const code = ada.me.code.toLowerCase().match(/.{4}/g).join('-')
  const sent = await request('friend', {action:'invite', code}, lin.token)
  const summary = {name:ada.me.name, code:ada.me.code}
  assert.deepEqual(sent.friends, [{...summary, relation:'sent', state:'away'}])
  assert.deepEqual((await view(ada)).friends,
    [{name:lin.me.name, code:lin.me.code, relation:'received', state:'away'}])
  await friend(lin, ada, 'invite', 409)
  await friend(ada, lin, 'invite', 409)
  await friend(lin, ada, 'accept', 400)
  await friend(lin, ada, 'decline', 400)
  await friend(ada, lin, 'cancel', 400)
  await friend(ada, lin, 'decline')
  await friend(lin, ada, 'invite')
  await friend(lin, ada, 'cancel')
  assert.deepEqual((await view(ada)).friends, [])
  await friend(ada, lin, 'invite')
  await friend(mat, ada, 'accept', 400)
  const accepted = await friend(lin, ada, 'accept')
  assert.deepEqual(accepted.friends, [{...summary, relation:'friend', state:'study', seconds:5400}])
  assert.deepEqual((await view(mat)).friends, [])
  assert.equal(JSON.stringify(accepted).includes(ada.me.email), false)
  await friend(ada, lin, 'cancel', 400)
  await friend(ada, lin, 'remove')
  await presence(ada, 'break', 5500)
  assert.deepEqual((await view(lin)).friends, [])
  assert.equal(db.prepare('SELECT count(*) AS n FROM edges').get().n, 0)
  // This database has no columns for activity, elapsed time or study history.
  const tables = db.prepare("SELECT sql FROM sqlite_master WHERE type='table'").all()
  for (const {sql} of tables) assert.doesNotMatch(sql, /\b(presence|seconds|state|activity)\b/i)
})

test('long polls wake for invitations, study, breaks, abrupt exit and removal', async t => {
  const {login, view, friend, presence, whileWaiting, advance, sweep} = await fixture(t)
  const a = await login('a')
  const b = await login('b')
  const invitation = await whileWaiting(b, b.cursor, () => friend(a, b, 'invite'))
  assert.equal(invitation.friends[0].relation, 'received')
  const accepted = await friend(b, a, 'accept')
  assert.equal(accepted.friends[0].state, 'away')
  await presence(a, 'study', 1, false, 409)
  for (const seconds of [-1, 0.5, 90001, null, '60']) await presence(a, 'study', seconds, true, 400)
  await presence(a, 'unknown', 1, true, 400)
  const studying = await whileWaiting(b, accepted.cursor, () => presence(a, 'study', 0, true))
  assert.equal(studying.friends[0].state, 'study')
  assert.equal(studying.friends[0].seconds, 0)
  const paused = await whileWaiting(b, studying.cursor, () => presence(a, 'break', 120))
  assert.equal(paused.friends[0].state, 'break')
  assert.equal(paused.friends[0].seconds, 120)
  advance(minute - 1)
  assert.equal((await view(b)).friends[0].state, 'break')
  const offline = await whileWaiting(b, paused.cursor, () => {
    advance(1)
    sweep()
  })
  assert.equal(offline.friends[0].state, 'away')
  assert.equal('seconds' in offline.friends[0], false)
  await presence(a, 'break', 120, false, 409)
  const reconnected = await whileWaiting(b, offline.cursor, () => presence(a, 'idle', 120, true))
  assert.equal(reconnected.friends[0].state, 'idle')
  const removed = await whileWaiting(b, reconnected.cursor, () => friend(a, b, 'remove'))
  assert.deepEqual(removed.friends, [])
})

test('a delayed listener sees changes across sweeps and same-value renewal after expiry', async t => {
  const {login, view, request, friend, presence, whileWaiting, advance, sweep} = await fixture(t)
  const student = await login('study')
  const observer = await login('observer')
  const prior = observer.cursor
  await friend(student, observer, 'invite')
  sweep()
  const pending = await request('view', {cursor:prior}, observer.token)
  assert.equal(pending.friends[0].relation, 'received')
  await friend(observer, student, 'accept')
  await presence(student, 'study', 7200, true)
  advance(minute)
  const expired = await view(observer)
  assert.equal(expired.friends[0].state, 'away')
  // The same session and values return before the periodic sweep has run.
  const back = await whileWaiting(observer, expired.cursor, () => presence(student, 'study', 7200, true))
  assert.equal(back.friends[0].state, 'study')
  assert.equal(back.friends[0].seconds, 7200)
})

test('another device can take over, old heartbeats and old sign-out cannot override it', async t => {
  const {login, view, request, friend, presence, whileWaiting} = await fixture(t)
  const first = await login('student')
  const second = await login('student')
  const other = await login('other')
  await friend(first, other, 'invite')
  await friend(other, first, 'accept')
  await presence(first, 'study', 10, true)
  await presence(second, 'break', 20, false, 409)
  await presence(second, 'break', 20, true)
  assert.equal((await view(first)).me.sharing, false)
  await request('presence',{state:'study',seconds:29,enable:true,resume:true},first.token,409)
  await presence(first, 'study', 30, false, 409)
  await presence(first, 'away')
  await request('logout', {}, first.token)
  const active = await view(other)
  assert.equal(active.friends[0].state, 'break')
  assert.equal(active.friends[0].seconds, 20)
  const hidden = await whileWaiting(other, active.cursor, () => presence(second, 'away'))
  assert.equal(hidden.friends[0].state, 'away')
  await presence(second, 'study', 35, false, 409)
  await presence(second, 'study', 40, true)
  await request('logout', {}, second.token)
  assert.equal((await view(other)).friends[0].state, 'away')
})
