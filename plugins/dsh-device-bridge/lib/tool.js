/**
 * Minimal local implementation of DSH's `defineTool`:
 * - converts the compact parameter spec into JSON Schema
 * - validates required fields and primitive types before execution
 *
 * The plugin keeps this local so the bundle installs without depending on
 * `@deepseek-ai/dsh-tools` (which a linked local package cannot resolve).
 */

function typeOf(value) {
  if (Array.isArray(value)) return 'array'
  if (value === null) return 'null'
  return typeof value
}

function validate(schema, args) {
  const problems = []
  const properties = schema.properties ?? {}
  const required = schema.required ?? []
  const input = args ?? {}

  for (const key of required) {
    if (input[key] === undefined || input[key] === null) problems.push(`missing required property "${key}"`)
  }
  for (const [key, value] of Object.entries(input)) {
    if (value === undefined || value === null) continue
    const spec = properties[key]
    if (!spec) continue // undeclared keys are tolerated, matching the host registry
    if (spec.type && typeOf(value) !== spec.type) {
      problems.push(`"${key}" must be ${spec.type}, got ${typeOf(value)}`)
      continue
    }
    if (spec.enum && !spec.enum.includes(value)) {
      problems.push(`"${key}" must be one of ${spec.enum.join(', ')}`)
    }
  }
  return problems
}

/** Convert one compact parameter spec entry into JSON Schema. */
function toJsonSchema(spec) {
  const out = {}
  if (spec.type) out.type = spec.type
  if (spec.description) out.description = spec.description
  if (spec.enum) out.enum = spec.enum
  if (spec.items) out.items = toJsonSchema(spec.items)
  return out
}

export function defineTool(options) {
  const properties = {}
  const required = []
  for (const [name, spec] of Object.entries(options.parameters ?? {})) {
    properties[name] = toJsonSchema(spec)
    if (spec.required) required.push(name)
  }
  const schema = { type: 'object', properties }
  if (required.length > 0) schema.required = required

  const outputSchema = typeof options.output.schema === 'object' && options.output.schema !== null
    ? options.output.schema
    : { type: String(options.output.schema ?? 'string') }

  return {
    name: options.name,
    description: options.description,
    parameters: schema,
    output: {
      schema: outputSchema,
      render: options.output.render,
    },
    async execute(args, exec) {
      const problems = validate(schema, args)
      if (problems.length > 0) {
        const error = new Error(`invalid arguments for ${options.name}: ${problems.join('; ')}`)
        error.name = 'ToolArgsError'
        throw error
      }
      return options.execute(args, exec)
    },
  }
}
