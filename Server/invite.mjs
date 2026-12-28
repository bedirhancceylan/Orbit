// Invoke only in the local service owner's terminal. This never sends mail.
import { DatabaseSync } from 'node:sqlite'
import { readFileSync } from 'node:fs'
import { privateDatabase } from './storage.mjs'
import { ownerInvite } from './service.mjs'

process.umask(0o077)
const [, , purpose, recipient]=process.argv
let db
try {
  if (process.argv.length!==4 || !['signup','reset'].includes(purpose)) {
    throw Object.assign(new Error(),{publicError:'usage'})
  }
  const email=recipient==='--stdin'?readFileSync(0,'utf8').trim():recipient
  db=new DatabaseSync(privateDatabase(process.env.ORBIT_DB))
  db.exec('PRAGMA busy_timeout=3000; PRAGMA secure_delete=ON;')
  const code=ownerInvite(db,purpose,email)
  console.log(code)
  console.error(purpose==='signup'
    ? 'Davet 24 saat geçerli. Kodu yalnızca davet ettiğin kişiye güvenli bir kanaldan ilet.'
    : 'Sıfırlama kodu 15 dakika geçerli. Kodu yalnızca kimliğini doğruladığın hesap sahibine ilet.')
} catch (error) {
  const message={
    usage:'ORBIT_DB=/…/server.sqlite node Server/invite.mjs signup|reset e-posta',
    email:'Geçerli bir e-posta adresi gir.',
    account:purpose==='signup'?'Adres zaten kayıtlı.':'Bu adreste parola kullanan bir hesap yok.'
  }[error.publicError]
  console.error(message ?? 'Özel sunucu veritabanı açılamadı. Önce sunucuyu çalıştır ve ORBIT_DB dizinini kontrol et.')
  process.exitCode=1
} finally {db?.close()}
