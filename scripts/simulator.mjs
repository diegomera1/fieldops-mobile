import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync, writeFileSync } from 'node:fs'

const demo = process.argv.includes('--demo')
const compactDark = process.argv.includes('--compact-dark')
if (demo && compactDark) throw Error('Compact checks require a new disposable simulator')
const saved = '.local/demo-device.json'
if (demo && existsSync(saved)) {
  const previous = JSON.parse(readFileSync(saved, 'utf8'))
  const ledger = JSON.parse(
    execFileSync('xcrun', ['simctl', 'list', '-j', 'devices', 'available'], { encoding: 'utf8' }),
  )
  const match = Object.values(ledger.devices)
    .flat()
    .find(
      (d) => d.udid === previous.id && d.name === previous.name && /^FieldOps Demo [0-9]+$/.test(d.name),
    )
  if (!match)
    throw Error(
      'The dedicated simulator is no longer available. Preserve .local/demo-device.json before creating a new demo.',
    )
  console.log(match.udid)
  process.exit(0)
}

const data = JSON.parse(
  execFileSync('xcrun', ['simctl', 'list', '--json', 'runtimes'], { encoding: 'utf8' }),
)
const choices = data.runtimes
  .filter((r) => r.isAvailable && r.name.startsWith('iOS ') && Number.parseInt(r.version, 10) >= 17)
  .sort((a, b) => b.version.localeCompare(a.version, 'en', { numeric: true }))
const compactName = 'iPhone SE (3rd generation)'
const runtime = compactDark
  ? choices.find((r) => r.supportedDeviceTypes.some((d) => d.name === compactName))
  : choices[0]
if (compactDark && !runtime)
  throw Error(`Install an iOS 17+ simulator runtime supporting ${compactName}`)
if (!runtime) throw Error('An installed iOS simulator runtime (17+) is required')
const devices = runtime.supportedDeviceTypes.filter(
  (d) => d.productFamily === 'iPhone' || d.name.startsWith('iPhone '),
)
const device = compactDark
  ? devices.find((d) => d.name === compactName)
  : (['iPhone 17 Pro', 'iPhone 16 Pro', 'iPhone 15 Pro']
      .map((name) => devices.find((d) => d.name === name))
      .find(Boolean) ?? devices[0])
if (!device) throw Error('No compatible iPhone simulator type')
const name = (demo ? 'FieldOps Demo ' : 'FieldOps local test ') + Date.now()
const id = execFileSync('xcrun', ['simctl', 'create', name, device.identifier, runtime.identifier], {
  encoding: 'utf8',
}).trim()
if (!/^[0-9A-Fa-f-]{36}$/.test(id)) throw Error('Invalid simulator identifier')
if (demo) writeFileSync(saved, JSON.stringify({ id, name }), { flag: 'wx', mode: 0o600 })
console.log(id)
