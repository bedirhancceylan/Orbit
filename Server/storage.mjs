import { dirname,isAbsolute } from 'node:path'
import { lstatSync,fstatSync,constants,openSync,closeSync } from 'node:fs'

// Shared by the loopback server and the local owner command. Neither command
// follows a link to a different database or changes an existing file's mode.
export function privateDatabase(file,create=false) {
  if (!file || !isAbsolute(file)) throw Error('ORBIT_DB must be an absolute path in a private directory')
  function owned(stat) {return stat.uid===process.getuid() && !(stat.mode & 0o077)}
  const dir=lstatSync(dirname(file))
  if (!dir.isDirectory() || !owned(dir)) throw Error('Use a private directory owned by this service (0700)')
  const fd=openSync(file,constants.O_RDWR|constants.O_NOFOLLOW|(create ? constants.O_CREAT:0),0o600)
  try {
    const stat=fstatSync(fd)
    if (!stat.isFile() || stat.nlink!==1 || !owned(stat)) throw Error('Use a private service database (0600)')
  } finally {closeSync(fd)}
  return file
}
