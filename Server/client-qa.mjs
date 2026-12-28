// The real Swift HTTP client runs as a child. Only the mail delivery step is
// faked, over a private pipe. No test codes or bearer tokens are logged.
import { once } from 'node:events'
import { spawn } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { relative } from 'node:path'
import { service } from './service.mjs'

const root = fileURLToPath(new URL('../.build/QA/', import.meta.url))
const client = process.argv[2]
if (!client || !/^run\.[a-zA-Z0-9]+\/check$/.test(relative(root,client))) throw Error('Use Scripts/community.sh')
let child
const {server} = service({
  file: ':memory:',
  async mail({email, purpose, code}) {
    if (!email.endsWith('@example.invalid') || !/^\d{8}$/.test(code)) throw Error('Unexpected test mail')
    child.stdin.write(JSON.stringify({email, purpose, code}) + '\n')
  }
})
server.listen(0, '127.0.0.1')
await once(server, 'listening')
try {
  child = spawn(client, [String(server.address().port)], {
    stdio: ['pipe', 'inherit', 'inherit'], timeout: 45000,
    env: Object.fromEntries(['HOME','CFFIXED_USER_HOME','TMPDIR','NO_PROXY','no_proxy'].map(k => [k, process.env[k]]))
  })
  child.stdin.on('error', () => child.kill())
  for (const signal of ['SIGINT','SIGTERM']) process.once(signal, () => child.kill())
  const [status] = await once(child, 'exit')
  process.exitCode = status ?? 1
} finally {
  const closed = once(server, 'close')
  server.close()
  server.closeAllConnections()
  await closed
}
