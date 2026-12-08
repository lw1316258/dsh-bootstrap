import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { defineTool } from './lib/tool.js'

export const name = 'computer-use'
export const inject = ['tools']


const execFileAsync = promisify(execFile)
const scriptPath = join(dirname(fileURLToPath(import.meta.url)), 'lib', 'win.ps1')

function buildArgs(action, params) {
  const args = ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', scriptPath, '-Action', action]
  for (const [key, value] of Object.entries(params ?? {})) {
    if (value === undefined || value === null) continue
    if (typeof value === 'boolean') {
      if (value) args.push(`-${key}`)
      continue
    }
    args.push(`-${key}`, String(value))
  }
  return args
}

async function runAction(action, params, timeoutMs) {
  let stdout
  try {
    ({ stdout } = await execFileAsync('powershell.exe', buildArgs(action, params), {
      windowsHide: true,
      timeout: timeoutMs,
      maxBuffer: 4 * 1024 * 1024,
    }))
  } catch (error) {
    const detail = (error.stdout || '').trim() || error.message
    throw new Error(`computer_${action} failed: ${detail}`)
  }
  const text = String(stdout).trim()
  if (!text) throw new Error(`computer_${action} returned no output`)
  let parsed
  try {
    parsed = JSON.parse(text)
  } catch {
    return text
  }
  if (parsed && parsed.ok === false) throw new Error(`computer_${action}: ${parsed.error ?? 'unknown error'}`)
  return JSON.stringify(parsed)
}

const textOutput = {
  schema: { type: 'string' },
  render: (_args, value) => [{ type: 'text', text: String(value) }],
}

export function apply(ctx, config) {
  if (config?.enabled === false) return
  const timeoutMs = config?.actionTimeoutMs ?? 20000

  const register = (tool) => ctx.tools.register(tool)

  register(defineTool({
    name: 'computer_screenshot',
    description: 'Capture the primary screen (or a rectangle of it) to a PNG file and return its path and size. '
      + 'Read the returned path with the image reader to look at it. Captures what is actually on screen, including other windows.',
    parameters: {
      path: { type: 'string', description: 'Absolute PNG path to write. Defaults to a new file in the system temp directory.' },
      region: { type: 'string', description: 'Optional crop as "x,y,width,height" in screen pixels; omit for the whole primary screen.' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('screenshot', { Path: args.path, Region: args.region }, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_screen_size',
    description: 'Return the primary screen size in pixels as {"width","height"}.',
    parameters: {},
    output: textOutput,
    async execute() {
      return runAction('screen_size', {}, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_mouse_move',
    description: 'Move the mouse pointer to absolute screen coordinates. Moves only; it does not click.',
    parameters: {
      x: { type: 'number', required: true, description: 'Absolute X in screen pixels.' },
      y: { type: 'number', required: true, description: 'Absolute Y in screen pixels.' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('move', { X: Math.round(args.x), Y: Math.round(args.y) }, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_click',
    description: 'Click at screen coordinates (or at the current pointer when x/y are omitted). '
      + 'This really presses the mouse button, so confirm the target coordinates are correct first.',
    parameters: {
      x: { type: 'number', description: 'Absolute X in screen pixels; omit to click in place.' },
      y: { type: 'number', description: 'Absolute Y in screen pixels; omit to click in place.' },
      button: { type: 'string', enum: ['left', 'right', 'middle'], description: 'Mouse button; default left.' },
      double: { type: 'boolean', description: 'Double-click when true.' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('click', {
        X: args.x === undefined ? -1 : Math.round(args.x),
        Y: args.y === undefined ? -1 : Math.round(args.y),
        Button: args.button ?? 'left',
        Double: args.double === true,
      }, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_drag',
    description: 'Press the left button at one point, move to another, and release. Use for selecting text or dragging windows.',
    parameters: {
      x1: { type: 'number', required: true, description: 'Start X.' },
      y1: { type: 'number', required: true, description: 'Start Y.' },
      x2: { type: 'number', required: true, description: 'End X.' },
      y2: { type: 'number', required: true, description: 'End Y.' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('drag', {
        X: Math.round(args.x1), Y: Math.round(args.y1),
        X2: Math.round(args.x2), Y2: Math.round(args.y2),
      }, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_scroll',
    description: 'Scroll the active window with the mouse wheel. Positive scrolls up, negative down; one step is one wheel notch.',
    parameters: {
      amount: { type: 'number', required: true, description: 'Wheel notches; positive is up.' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('scroll', { Amount: Math.round(args.amount) }, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_type',
    description: 'Type text into the focused window using synthetic keystrokes. '
      + 'Special SendKeys characters such as + ^ % ~ ( ) { } must be escaped as {+} {^} {%} {~} {(} {)} {{} {}}. '
      + 'Focus the target window first; text goes wherever the cursor is.',
    parameters: {
      text: { type: 'string', required: true, description: 'Text to type (SendKeys syntax).' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('type', { Text: args.text }, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_key',
    description: 'Send a key combination to the focused window, for example "^s" for Ctrl+S or "{ENTER}" for Enter.',
    parameters: {
      keys: { type: 'string', required: true, description: 'SendKeys expression, e.g. "^s", "%{F4}", "{ESC}".' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('key', { Keys: args.keys }, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_windows',
    description: 'List visible top-level windows with their title, handle, and process id. Use it to find a window to focus.',
    parameters: {},
    output: textOutput,
    async execute() {
      return runAction('windows', {}, timeoutMs)
    },
  }))

  register(defineTool({
    name: 'computer_focus',
    description: 'Bring the first visible window whose title contains the given text to the foreground.',
    parameters: {
      title: { type: 'string', required: true, description: 'Case-insensitive substring of the window title.' },
    },
    output: textOutput,
    async execute(args) {
      return runAction('focus', { Title: args.title }, timeoutMs)
    },
  }))
}
