import { execFileSync } from 'node:child_process'

const data = JSON.parse(
  execFileSync('xcrun', ['simctl', 'list', '--json', 'runtimes'], { encoding: 'utf8' }),
)
const choices = data.runtimes
  .filter((r) => r.isAvailable && r.name.startsWith('iOS ') && Number.parseInt(r.version, 10) >= 17)
  .sort((a, b) => b.version.localeCompare(a.version, 'en', { numeric: true }))
const runtime = choices[0]
if (!runtime) throw Error('An installed iOS simulator runtime (17+) is required')
const devices = runtime.supportedDeviceTypes.filter(
  (d) => d.productFamily === 'iPhone' || d.name.startsWith('iPhone '),
)
const device =
  ['iPhone 17 Pro', 'iPhone 16 Pro', 'iPhone 15 Pro']
    .map((name) => devices.find((d) => d.name === name))
    .find(Boolean) ?? devices[0]
if (!device) throw Error('No compatible iPhone simulator type')
const id = execFileSync(
  'xcrun',
  ['simctl', 'create', `FieldOps local test ${Date.now()}`, device.identifier, runtime.identifier],
  { encoding: 'utf8' },
).trim()
if (!/^[0-9A-Fa-f-]{36}$/.test(id)) throw Error('Invalid simulator identifier')
console.log(id)
