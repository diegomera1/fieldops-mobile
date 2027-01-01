import { operator } from './operator.mjs'

const peer = await operator()
try {
  console.log('Simulated second inspector', await peer.edit())
} finally {
  await peer.logout()
}
