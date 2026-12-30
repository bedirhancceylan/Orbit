import { DatabaseSync } from 'node:sqlite'
import { randomBytes, randomInt, scrypt, createHash, timingSafeEqual } from 'node:crypto'
import { promisify } from 'node:util'
import { createServer } from 'node:http'
import { isIP } from 'node:net'

const token = () => randomBytes(32).toString('base64url')
const digest = x => createHash('sha256').update(x).digest('hex')
const compare = (a,b) => a.length === b.length && timingSafeEqual(Buffer.from(a),Buffer.from(b))
const derive = promisify(scrypt)
const str = x => typeof x === 'string' ? x : ''
const min = 60000, day = 1440*min
function check(ok, error='input', status=400) {
  if (!ok) throw Object.assign(new Error(error), {publicError:error,status})
}
function address(value) {
  const email = str(value).trim().toLowerCase()
  check(email.length<=254 && /^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,63}$/.test(email),'email')
  return email
}
function label(value) {
  const name = str(value).trim().normalize('NFC')
  check(name.length>0 && name.length<=48 && !/[\p{C}\p{Zl}\p{Zp}]/u.test(name),'name')
  return name
}

// Local operator only. No HTTP route can issue, enumerate or display codes.
// The database keeps the proof, never the code shown to the operator.
export function ownerInvite(db,purpose,recipient,now=Date.now()) {
  const email=address(recipient)
  check(['signup','reset'].includes(purpose))
  const account=db.prepare('SELECT salt FROM users WHERE email=?').get(email)
  check(purpose==='signup'?!account:!!account?.salt,'account')
  const code=randomBytes(16).toString('hex').toUpperCase()
  const expires=now+(purpose==='reset'?15*min:day)
  db.prepare('INSERT OR REPLACE INTO owner_codes(email,purpose,proof,expires,previous) VALUES(?,?,?,?,?)')
    .run(email,purpose,digest(code),expires,account?.salt??null)
  return code.match(/.{8}/g).join('-')
}

// Single process per database. Only account, session and friendship records survive restart.
export function service({file=':memory:', mail, google, clock=Date.now, trustedProxy=false, privateAccounts=false}={}) {
  if (privateAccounts && (mail || google)) throw Error('Private access excludes external sign-in providers')
  const db = new DatabaseSync(file)
  db.exec('PRAGMA foreign_keys=ON; PRAGMA busy_timeout=3000; PRAGMA secure_delete=ON; PRAGMA journal_mode=WAL;')
  db.exec('CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY AUTOINCREMENT,code TEXT UNIQUE NOT NULL,email TEXT UNIQUE NOT NULL,name TEXT NOT NULL,google TEXT UNIQUE,salt TEXT,hash TEXT,CHECK((google IS NULL AND hash IS NOT NULL AND salt IS NOT NULL) OR (google IS NOT NULL AND hash IS NULL AND salt IS NULL)));'+
    'CREATE TABLE IF NOT EXISTS sessions(id TEXT PRIMARY KEY,user INTEGER REFERENCES users(id) ON DELETE CASCADE,expires INTEGER NOT NULL);'+
    'CREATE INDEX IF NOT EXISTS expiry ON sessions(expires);'+
    'CREATE INDEX IF NOT EXISTS userSessions ON sessions(user);'+
    'CREATE TABLE IF NOT EXISTS edges(a INTEGER REFERENCES users(id) ON DELETE CASCADE,b INTEGER REFERENCES users(id) ON DELETE CASCADE,sender INTEGER NOT NULL,accepted INTEGER NOT NULL DEFAULT 0,PRIMARY KEY(a,b),CHECK(a<b));'+
    'CREATE INDEX IF NOT EXISTS incoming ON edges(b);')
  if(privateAccounts) db.exec('CREATE TABLE IF NOT EXISTS owner_codes(email TEXT NOT NULL,purpose TEXT NOT NULL,proof TEXT NOT NULL,expires INTEGER NOT NULL,previous TEXT,PRIMARY KEY(email,purpose))')
  const sql = new Map()
  function query(statement) {
    if (!sql.has(statement)) sql.set(statement,db.prepare(statement))
    return sql.get(statement)
  }
  const limits=new Map(), codes=new Map(), flows=new Map(), tickets=new Map()
  const online=new Map(), versions=new Map(), waiting=new Map()
  const nonce=token()
  let active=0
  async function key(password,salt) {
    check(active<2,'busy',503)
    active++
    try {
      return (await derive(password,salt,64,{N:131072,r:8,p:1,maxmem:192*1024*1024})).toString('hex')
    } finally { active-- }
  }
  function limit(id,n,period=min) {
    let window=limits.get(id)
    if (!window || window.until<=clock()) {
      check(limits.size<50000,'busy',503)
      limits.set(id,window={until:clock()+period,count:0})
    }
    check(++window.count<=n,'limit',429)
  }
  const byEmail=email=>query('SELECT * FROM users WHERE email=?').get(email)
  const userID=id=>query('SELECT * FROM users WHERE id=?').get(id)
  function create(email,name,sub=null,salt=null,hash=null) {
    check(!byEmail(email),'use_login',409)
    const code=randomBytes(6).toString('hex').toUpperCase()
    return userID(query('INSERT INTO users(code,email,name,google,salt,hash) VALUES(?,?,?,?,?,?)').run(code,email,name,sub,salt,hash).lastInsertRowid)
  }
  const edges=id=>query('SELECT u.id,u.code,u.name,e.sender,e.accepted FROM edges e JOIN users u ON u.id=CASE WHEN e.a=? THEN e.b ELSE e.a END WHERE e.a=? OR e.b=? ORDER BY u.name,u.id').all(id,id,id)
  function changed(id) {
    versions.set(id,token())
    for (const end of waiting.get(id)?.values() ?? []) end()
  }
  function broadcast(id) {
    changed(id)
    for (const e of edges(id)) if (e.accepted) changed(e.id)
  }
  function disconnect(id,sid) {
    const p=online.get(id)
    if (p && (!sid || p.sid===sid)) {online.delete(id);broadcast(id)}
  }
  function sweep() {
    for (const map of [limits,codes,flows,tickets]) for (const [k,v] of map) if (v.until<=clock()) map.delete(k)
    for (const [id,p] of online) if (p.until<=clock()) disconnect(id)
    query('DELETE FROM sessions WHERE expires<=?').run(clock())
    if(privateAccounts) query('DELETE FROM owner_codes WHERE expires<=?').run(clock())
    for (const id of versions.keys()) if (!waiting.has(id) && !online.has(id)) versions.delete(id)
  }
  const cleaner=setInterval(sweep,5000).unref()
  function view(user,sid) {
    const p=online.get(user.id)
    if (!versions.has(user.id)) versions.set(user.id,token())
    return {cursor:versions.get(user.id),me:{name:user.name,code:user.code,email:user.email,sharing:p?.sid===sid && p.until>clock()},
      friends:edges(user.id).map(({id,code,name,sender,accepted})=>{
        const live=accepted && online.get(id)
        const info=live && live.until>clock() ? {state:live.state,seconds:live.seconds} : {state:'away'}
        return {code,name,relation:accepted?'friend':sender===user.id?'sent':'received',...info}
      })}
  }
  function session(user) {
    const value=token(), sid=digest(value)
    query('INSERT INTO sessions(id,user,expires) VALUES(?,?,?)').run(sid,user.id,clock()+30*day)
    return {token:value,...view(user,sid)}
  }
  function authorized(sid) {
    const result=query('SELECT u.*,s.expires FROM users u JOIN sessions s ON s.user=u.id WHERE s.id=? AND s.expires>?').get(sid,clock())
    check(result,'session',401)
    return result
  }
  async function account(path,b,ip) {
    const email=address(b.email), owner=byEmail(email)
    if (path==='email') {
      check(mail,'mail',503)
      check(['signup','reset'].includes(b.purpose))
      limit('send'+ip,15,10*min);limit('mail'+email,4,10*min)
      const challenge=token(), code=String(randomInt(100000000)).padStart(8,'0')
      const eligible=b.purpose==='reset'?!!owner?.hash:!owner
      // Send to the same address in either case, with no account-existence signal in the API response.
      for (const [k,c] of codes) if (c.email===email && c.purpose===b.purpose) codes.delete(k)
      codes.set(challenge,{email,purpose:b.purpose,until:clock()+10*min,attempts:0,
        proof:eligible?digest(challenge+code):null,original:owner?.hash})
      try { await mail({email,purpose:b.purpose,code:eligible?code:null,google:!!owner?.google}) }
      catch { codes.delete(challenge);check(false,'mail',503) }
      return {challenge}
    }
    const password=str(b.password)
    check(password && password.length<=512,'password')
    if (path==='login') {
      limit('login'+ip,30);limit('attempt'+email,10,10*min)
      const candidate=await key(password,owner?.salt??nonce)
      check(owner?.hash && compare(candidate,owner.hash) && userID(owner.id)?.hash===candidate,'login',401)
      limits.delete('attempt'+email)
      return session(owner)
    }
    check([...password].length>=15 && password.trim().length>0,'password')
    const name=path==='signup'? (privateAccounts || b.firstName!=null || b.lastName!=null
      ? label(label(b.firstName)+' '+label(b.lastName)) : label(b.name)) : null
    if (privateAccounts) {
      limit('owner-code'+ip,30,10*min)
      const supplied=str(b.code).replace(/[\s-]/g,'').toUpperCase()
      const item=query('SELECT * FROM owner_codes WHERE email=? AND purpose=?').get(email,path)
      check(item && item.expires>clock() && /^[A-F0-9]{32}$/.test(supplied) &&
        compare(digest(supplied),item.proof) && (path==='signup'?!owner:!!owner?.salt && item.previous===owner.salt),'invite')
      const salt=randomBytes(16).toString('hex'), hash=await key(password,salt)
      // Consume and modify atomically, including competing requests and an
      // operator replacing a code while scrypt runs off the event loop.
      let result
      db.exec('BEGIN IMMEDIATE')
      try {
        check(query('DELETE FROM owner_codes WHERE email=? AND purpose=? AND proof=? AND expires>?')
          .run(email,path,item.proof,clock()).changes===1,'invite')
        if (path==='signup') result=session(create(email,name,null,salt,hash))
        else {
          check(query('UPDATE users SET salt=?,hash=? WHERE id=? AND salt=?')
            .run(salt,hash,owner.id,item.previous).changes===1,'invite')
          query('DELETE FROM sessions WHERE user=?').run(owner.id)
          result={ok:true}
        }
        db.exec('COMMIT')
      } catch (error) {db.exec('ROLLBACK');throw error}
      if(path==='reset') {limits.delete('attempt'+email);disconnect(owner.id);changed(owner.id)}
      return result
    }
    const item=codes.get(b.challenge)
    check(item && item.email===email && item.purpose===path && item.until>clock(),'code')
    check(active<2,'busy',503)
    if (++item.attempts>=5) codes.delete(b.challenge)
    check(item.proof && /^[0-9]{8}$/.test(str(b.code)) && compare(digest(b.challenge+b.code),item.proof),'code')
    codes.delete(b.challenge)
    const salt=randomBytes(16).toString('hex'), hash=await key(password,salt)
    if (path==='signup') return session(create(email,name,null,salt,hash))
    check(owner?.hash && item.original===owner.hash && userID(owner.id)?.hash===owner.hash,'code')
    db.exec('BEGIN IMMEDIATE')
    try {
      query('UPDATE users SET salt=?,hash=? WHERE id=?').run(salt,hash,owner.id)
      query('DELETE FROM sessions WHERE user=?').run(owner.id)
      db.exec('COMMIT')
    } catch (error) {db.exec('ROLLBACK'); throw error}
    limits.delete('attempt'+email)
    disconnect(owner.id);changed(owner.id)
    return {ok:true}
  }
  async function oauth(path,b) {
    check(google,'google',503)
    if(path==='google/start') {
      check(/^[0-9a-f]{64}$/.test(str(b.challenge)))
      const state=token(), verifier=token()
      flows.set(state,{challenge:b.challenge,verifier,until:clock()+5*min})
      return {url:google.authorize(state,createHash('sha256').update(verifier).digest('base64url'))}
    }
    if(path==='google/return') {
      const flow=flows.get(b.state)
      flows.delete(b.state)
      check(flow && flow.until>clock(),'google')
      if(!str(b.code)) return {redirect:'orbitstudy://auth/complete?error=cancelled'}
      const g=await google.exchange(b.code,flow.verifier).catch(()=>null)
      if(!(g?.email_verified===true && str(g.sub) && g.sub.length<=255)) return {redirect:'orbitstudy://auth/complete?error=google'}
      const ticket=token()
      tickets.set(digest(ticket),{challenge:flow.challenge,until:clock()+min,sub:g.sub,email:address(g.email),name:g.name})
      return {redirect:'orbitstudy://auth/complete?ticket='+ticket}
    }
    const id=digest(str(b.ticket)), item=tickets.get(id)
    check(item && item.until>clock() && compare(digest(str(b.verifier)),item.challenge),'google')
    tickets.delete(id)
    let user=query('SELECT * FROM users WHERE google=?').get(item.sub)
    if (!user) {
      check(!byEmail(item.email),'use_login',409)
      const name=str(item.name).normalize('NFC').replace(/[\p{C}\p{Zl}\p{Zp}]/gu,'')
        .trim().slice(0,48).replace(/[\ud800-\udbff]$/,'')
      user=create(item.email,label(name||'Orbit'),item.sub)
    }
    return session(user)
  }
  function friendship(user,b) {
    limit('friend'+user.id,30)
    const other=query('SELECT id FROM users WHERE code=?').get(str(b.code).replace(/[- ]/g,'').toUpperCase())
    check(other && other.id!==user.id,'friend',404)
    const [a,z]=[Math.min(user.id,other.id),Math.max(user.id,other.id)]
    const edge=query('SELECT * FROM edges WHERE a=? AND b=?').get(a,z)
    if(b.action==='invite') {
      check(!edge && edges(user.id).length<150 && edges(other.id).length<150,'duplicate',409)
      query('INSERT INTO edges(a,b,sender) VALUES(?,?,?)').run(a,z,user.id)
    } else if (b.action==='accept') {
      check(edge && !edge.accepted && edge.sender===other.id,'friend')
      query('UPDATE edges SET accepted=1 WHERE a=? AND b=?').run(a,z)
    } else {
      check(edge && (edge.accepted ? b.action==='remove' : b.action===(edge.sender===user.id?'cancel':'decline')),'friend')
      query('DELETE FROM edges WHERE a=? AND b=?').run(a,z)
    }
    changed(user.id);changed(other.id)
  }
  async function poll(id,sid,res) {
    return new Promise(resolve=>{
      if(!waiting.has(id)) waiting.set(id,new Map())
      const list=waiting.get(id)
      const end=()=>{
        clearTimeout(expiry);res.off('close',end);list.delete(sid)
        if (!list.size) waiting.delete(id)
        resolve()
      }
      if (list.has(sid)) {resolve();return}
      const expiry=setTimeout(end,22000)
      list.set(sid,end);res.once('close',end)
    })
  }
  async function route(path,b,ip,sid,res) {
    if(path==='options') return {version:1,emailEnabled:!!mail,googleEnabled:!!google,...(privateAccounts?{inviteEnabled:true}:{})}
    if (['email','login','signup','reset','google/start','google/return','google/finish'].includes(path)) {
      limit('auth'+ip,80)
      return path.startsWith('google/')?oauth(path,b):account(path,b,ip)
    }
    const user=authorized(sid)
    limit('account'+user.id,180)
    if (path==='view') {
      if (b.cursor && b.cursor===versions.get(user.id)) await poll(user.id,sid,res)
      return view(authorized(sid),sid)
    }
    if (path==='logout') {
      query('DELETE FROM sessions WHERE id=?').run(sid)
      disconnect(user.id,sid);changed(user.id)
      return {ok:true}
    }
    if (path==='friend') friendship(user,b)
    else if(path==='presence') {
      if (b.state==='away') disconnect(user.id,sid)
      else {
        check(['idle','study','break'].includes(b.state) && Number.isInteger(b.seconds) && b.seconds>=0 && b.seconds<=90000)
        const old=online.get(user.id)
        // Heartbeats cannot re-enable a share after revocation or a device change.
        check(!b.resume || !old || old.until<=clock() || old.sid===sid,'disabled',409)
        check(b.enable===true || (old?.sid===sid && old.until>clock()),'disabled',409)
        online.set(user.id,{sid,state:b.state,seconds:b.seconds,until:Math.min(clock()+min,user.expires)})
        if(old?.until<=clock() || old?.state!==b.state || old?.seconds!==b.seconds || old?.sid!==sid) broadcast(user.id)
      }
    } else check(false,'missing',404)
    return view(user,sid)
  }
  const server=createServer({maxHeaderSize:8192,requestTimeout:12000},async(req,res)=>{
    res.setHeader('Cache-Control','no-store');res.setHeader('Referrer-Policy','no-referrer')
    res.setHeader('Content-Type','application/json');res.setHeader('X-Content-Type-Options','nosniff')
    try {
      const forwarded=str(req.headers['x-real-ip'])
      const ip=trustedProxy && isIP(forwarded) ? forwarded : req.socket.remoteAddress
      limit('src'+ip,600)
      const url=new URL(req.url,'http://localhost')
      check(url.pathname.startsWith('/v1/'))
      const path=url.pathname.slice(4)
      let b
      if(req.method==='GET' && path==='google/return') b=Object.fromEntries(url.searchParams)
      else {
        check(req.method==='POST' && !url.search && path!=='google/return' && /^application\/json(?:;|$)/i.test(req.headers['content-type']||''))
        let n=0;const chunks=[]
        for await (const c of req) {n+=c.length;check(n<=8192,'size',413);chunks.push(c)}
        try {b=JSON.parse(Buffer.concat(chunks).toString())}catch {check(false)}
        check(b && typeof b==='object' && !Array.isArray(b))
      }
      const auth=str(req.headers.authorization)
      const data=await route(path,b,ip,auth.startsWith('Bearer ')?digest(auth.slice(7)):'',res)
      if(data.redirect) {res.writeHead(302,{Location:data.redirect});res.end()}
      else res.end(JSON.stringify(data))
    } catch(e) {
      if (res.destroyed) return
      res.statusCode=e.status||500
      res.end(JSON.stringify({error:e.publicError||'server'}))
    }
  })
  server.on('close',()=>{clearInterval(cleaner);db.close()})
  return {server,db,sweep}
}
