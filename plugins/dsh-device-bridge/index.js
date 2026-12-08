import { execFile, spawn } from 'node:child_process'
import { promisify } from 'node:util'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { defineTool } from './lib/tool.js'

export const name = 'device-bridge'
export const inject = ['tools']

const execFileAsync = promisify(execFile)
const here = dirname(fileURLToPath(import.meta.url))

const DEFAULT_ADB = 'C:\\Users\\ttkll\\.dsh\\devices\\platform-tools\\adb.exe'
const DEFAULT_SCRCPY = 'C:\\Users\\ttkll\\.dsh\\devices\\scrcpy\\scrcpy.exe'

const textOutput = {
  schema: { type: 'string' },
  render: (_args, value) => [{ type: 'text', text: String(value) }],
}

export function apply(ctx, config) {
  if (config?.enabled === false) return
  const adb = config?.adbPath || DEFAULT_ADB
  const scrcpy = config?.scrcpyPath || DEFAULT_SCRCPY
  const timeoutMs = config?.actionTimeoutMs ?? 30000

  async function runAdb(args, serial) {
    const full = serial ? ['-s', serial, ...args] : args
    try {
      const { stdout, stderr } = await execFileAsync(adb, full, {
        windowsHide: true,
        timeout: timeoutMs,
        maxBuffer: 8 * 1024 * 1024,
      })
      return String(stdout || '').trim() || String(stderr || '').trim()
    } catch (error) {
      const detail = (error.stderr || error.stdout || error.message || '').toString().trim()
      throw new Error(`adb ${args.join(' ')} failed: ${detail}`)
    }
  }

  async function listDevices() {
    const out = await runAdb(['devices', '-l'])
    const lines = out.split(/\r?\n/).slice(1).filter((l) => l.trim())
    return lines.map((line) => {
      const [serial, state, ...rest] = line.split(/\s+/)
      const detail = rest.join(' ')
      const model = /model:(\S+)/.exec(detail)?.[1] ?? null
      return { serial, state, model }
    })
  }

  async function resolveSerial(serial) {
    if (serial) return serial
    const devices = await listDevices()
    const ready = devices.filter((d) => d.state === 'device')
    if (ready.length === 0) throw new Error('没有已授权的安卓设备：插上 USB、打开开发者选项里的"USB 调试"，并在手机上点"允许"')
    if (ready.length > 1) throw new Error(`连接了多台设备（${ready.map((d) => d.serial).join(', ')}），请用 serial 参数指定`)
    return ready[0].serial
  }

  const register = (tool) => ctx.tools.register(tool)

  register(defineTool({
    name: 'device_list',
    description: 'List Android devices visible to ADB with serial, state, and model. State "device" means ready; "unauthorized" means the phone has not accepted the debugging prompt.',
    parameters: {},
    output: textOutput,
    async execute() {
      const devices = await listDevices()
      return JSON.stringify({ count: devices.length, devices })
    },
  }))

  register(defineTool({
    name: 'device_screenshot',
    description: 'Capture the Android device screen to a PNG file and return its path. Read the path with the image reader to look at it.',
    parameters: {
      path: { type: 'string', description: 'Absolute PNG path to write; defaults to a new file in the temp directory.' },
      serial: { type: 'string', description: 'Target device serial; required only when several devices are connected.' },
    },
    output: textOutput,
    async execute(args) {
      const serial = await resolveSerial(args.serial)
      const out = args.path || join(process.env.TEMP || '.', `android-${Date.now()}.png`)
      const { execFile: execFileCb } = await import('node:child_process')
      const buffer = await new Promise((resolve, reject) => {
        const child = spawn(adb, ['-s', serial, 'exec-out', 'screencap', '-p'], { windowsHide: true })
        const chunks = []
        child.stdout.on('data', (c) => chunks.push(c))
        child.on('error', reject)
        child.on('close', (code) => (code === 0 ? resolve(Buffer.concat(chunks)) : reject(new Error(`screencap exited ${code}`))))
      })
      const { writeFileSync } = await import('node:fs')
      writeFileSync(out, buffer)
      return JSON.stringify({ path: out, bytes: buffer.length, serial })
    },
  }))

  register(defineTool({
    name: 'device_tap',
    description: 'Tap the screen at device pixels.',
    parameters: {
      x: { type: 'number', required: true, description: 'X in device pixels.' },
      y: { type: 'number', required: true, description: 'Y in device pixels.' },
      serial: { type: 'string', description: 'Target device serial.' },
    },
    output: textOutput,
    async execute(args) {
      const serial = await resolveSerial(args.serial)
      await runAdb(['shell', 'input', 'tap', String(Math.round(args.x)), String(Math.round(args.y))], serial)
      return JSON.stringify({ ok: true, action: 'tap', x: Math.round(args.x), y: Math.round(args.y), serial })
    },
  }))

  register(defineTool({
    name: 'device_swipe',
    description: 'Swipe from one point to another over a duration.',
    parameters: {
      x1: { type: 'number', required: true, description: 'Start X.' },
      y1: { type: 'number', required: true, description: 'Start Y.' },
      x2: { type: 'number', required: true, description: 'End X.' },
      y2: { type: 'number', required: true, description: 'End Y.' },
      durationMs: { type: 'number', description: 'Swipe duration in milliseconds; default 300.' },
      serial: { type: 'string', description: 'Target device serial.' },
    },
    output: textOutput,
    async execute(args) {
      const serial = await resolveSerial(args.serial)
      const duration = Math.max(50, Math.round(args.durationMs ?? 300))
      await runAdb(['shell', 'input', 'swipe',
        String(Math.round(args.x1)), String(Math.round(args.y1)),
        String(Math.round(args.x2)), String(Math.round(args.y2)), String(duration)], serial)
      return JSON.stringify({ ok: true, action: 'swipe', durationMs: duration, serial })
    },
  }))

  register(defineTool({
    name: 'device_text',
    description: 'Type ASCII text into the focused field. The Android input command cannot type non-ASCII characters; for Chinese use the scrcpy window instead.',
    parameters: {
      text: { type: 'string', required: true, description: 'ASCII text to type; spaces are sent as %s.' },
      serial: { type: 'string', description: 'Target device serial.' },
    },
    output: textOutput,
    async execute(args) {
      const serial = await resolveSerial(args.serial)
      const escaped = args.text.replace(/ /g, '%s')
      await runAdb(['shell', 'input', 'text', escaped], serial)
      return JSON.stringify({ ok: true, action: 'text', length: args.text.length, serial })
    },
  }))

  register(defineTool({
    name: 'device_key',
    description: 'Send a key event by Android keycode name, for example KEYCODE_HOME, KEYCODE_BACK, KEYCODE_ENTER, KEYCODE_WAKEUP.',
    parameters: {
      keycode: { type: 'string', required: true, description: 'Android keycode, e.g. KEYCODE_BACK.' },
      serial: { type: 'string', description: 'Target device serial.' },
    },
    output: textOutput,
    async execute(args) {
      const serial = await resolveSerial(args.serial)
      await runAdb(['shell', 'input', 'keyevent', args.keycode], serial)
      return JSON.stringify({ ok: true, action: 'key', keycode: args.keycode, serial })
    },
  }))

  register(defineTool({
    name: 'device_shell',
    description: 'Run a shell command on the device and return its output. Use for read-only inspection such as "wm size" or "dumpsys battery"; avoid destructive commands.',
    parameters: {
      command: { type: 'string', required: true, description: 'Shell command, e.g. "wm size".' },
      serial: { type: 'string', description: 'Target device serial.' },
    },
    output: textOutput,
    async execute(args) {
      const serial = await resolveSerial(args.serial)
      const out = await runAdb(['shell', args.command], serial)
      return JSON.stringify({ serial, output: out.slice(0, 8000) })
    },
  }))

  register(defineTool({
    name: 'device_mirror',
    description: 'Open the scrcpy mirror window for a device: live screen plus real mouse and keyboard, including Chinese input. Returns the launched process id.',
    parameters: {
      serial: { type: 'string', description: 'Target device serial.' },
      maxSize: { type: 'number', description: 'Optional maximum window dimension in pixels, e.g. 1024.' },
    },
    output: textOutput,
    async execute(args) {
      const serial = await resolveSerial(args.serial)
      const argv = ['-s', serial, '--stay-awake']
      if (args.maxSize) argv.push('--max-size', String(Math.round(args.maxSize)))
      const child = spawn(scrcpy, argv, { windowsHide: false, detached: true, stdio: 'ignore' })
      child.unref()
      return JSON.stringify({ ok: true, pid: child.pid, serial, scrcpy })
    },
  }))
}
