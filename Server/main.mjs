import { service } from './service.mjs'
import { privateDatabase } from './storage.mjs'
process.umask(0o077)
const {ORBIT_DB, PUBLIC_ORIGIN, GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, MAIL_FROM, RESEND_API_KEY, PORT='8075'}=process.env
const privateAccounts=process.env.ORBIT_PRIVATE==='1'
if (!privateAccounts) {
  if (!PUBLIC_ORIGIN?.startsWith('https://') || new URL(PUBLIC_ORIGIN).origin!==PUBLIC_ORIGIN) throw Error('Provide PUBLIC_ORIGIN as an HTTPS origin without a trailing slash')
  if (!(GOOGLE_CLIENT_ID && GOOGLE_CLIENT_SECRET) && !(RESEND_API_KEY && MAIL_FROM)) throw Error('Configure Google or mail, or start private access with ORBIT_PRIVATE=1')
}
if (!/^\d{1,5}$/.test(PORT) || +PORT<1 || +PORT>65535) throw Error('Invalid loopback PORT')
const redirect_uri=PUBLIC_ORIGIN+'/v1/google/return'
async function send(url,opts) {
  const response=await fetch(url,{...opts,signal:AbortSignal.timeout(9000),redirect:'error'})
  if (!response.ok) throw Error('Provider unavailable')
  return response.json()
}
const google=!privateAccounts && GOOGLE_CLIENT_ID && GOOGLE_CLIENT_SECRET ? {
  authorize(state,code_challenge) {
    const q=new URLSearchParams({client_id:GOOGLE_CLIENT_ID,redirect_uri,response_type:'code',scope:'openid email profile',prompt:'select_account',state,code_challenge,code_challenge_method:'S256'})
    return 'https://accounts.google.com/o/oauth2/v2/auth?'+q
  },
  async exchange(code,code_verifier) {
    const result=await send('https://oauth2.googleapis.com/token',{method:'POST',body:new URLSearchParams({
      client_id:GOOGLE_CLIENT_ID,client_secret:GOOGLE_CLIENT_SECRET,code,code_verifier,redirect_uri,grant_type:'authorization_code'
    })})
    if(!result.access_token) throw Error('No Google access token')
    return send('https://openidconnect.googleapis.com/v1/userinfo',{headers:{Authorization:'Bearer '+result.access_token}})
  }
}:null
const mail=!privateAccounts && RESEND_API_KEY && MAIL_FROM ? async({email,purpose,code,google})=>{
  const subject=purpose==='signup'?'Orbit · Hesap doğrulama':'Orbit · Parola sıfırlama'
  const text=code?'Kodun '+code+'. Bu kodu 10 dakika içinde Orbit’e gir. Kimseyle paylaşma.':
    google?'Bu adres için Google ile devam et.':purpose==='signup'?'Bu adres zaten kayıtlı. Parolanı unuttuysan Orbit’te sıfırlayabilirsin.':'Bu adres için Orbit’te önce hesap oluştur.'
  await send('https://api.resend.com/emails',{method:'POST',headers:{Authorization:'Bearer '+RESEND_API_KEY,'Content-Type':'application/json'},
    body:JSON.stringify({from:MAIL_FROM,to:[email],subject,text:text+'\nBu işlemi sen başlatmadıysan bu mesajı yok sayabilirsin.'})})
}:null
const {server}=service({file:privateDatabase(ORBIT_DB,true),google,mail,privateAccounts,trustedProxy:!privateAccounts})
server.on('error',error=>{
  console.error(error.code==='EADDRINUSE'?PORT+' numaralı port dolu. Sunucu zaten açık olabilir.':'Orbit sunucusu başlatılamadı.')
  process.exitCode=1
  server.close()
})
server.listen(Number(PORT),'127.0.0.1',()=>console.log('Orbit · 127.0.0.1:'+PORT))
for (const signal of ['SIGINT','SIGTERM']) process.on(signal,()=>{server.close();server.closeAllConnections()})
