#!/usr/bin/env node
'use strict';
/**
 * wf - 共享工作流库命令行
 *
 * 用法:
 *   wf list                 列出全部工作流及验证状态
 *   wf show <id>            查看工作流元数据
 *   wf verify <id>          校验工作流（调用前必须先过这一步）
 *   wf use <id>             校验通过后输出步骤（并记录使用）
 *   wf save <目录>          保存/更新一个工作流（自动算校验和、更新索引、提交 git）
 *   wf status               库状态
 */

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');

const LIB = process.env.WF_LIB || 'C:\\Users\\ttkll\\WorkBuddy\\shared-workflows';
const WF_DIR = path.join(LIB, 'workflows');
const INDEX = path.join(LIB, 'INDEX.json');
const USAGE = path.join(LIB, '.usage.log');
const STALE_DAYS = 180;

const REQUIRED = ['id', 'version', 'title', 'status', 'summary', 'steps_file', 'sha256', 'verified_by', 'verified_at', 'verification'];

const c = {
  ok: (s) => `\x1b[32m${s}\x1b[0m`,
  bad: (s) => `\x1b[31m${s}\x1b[0m`,
  warn: (s) => `\x1b[33m${s}\x1b[0m`,
  dim: (s) => `\x1b[2m${s}\x1b[0m`,
};

function die(msg, code = 2) {
  console.error(c.bad(msg));
  process.exit(code);
}

function sha256(file) {
  return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}

const readJson = (p) => JSON.parse(fs.readFileSync(p, 'utf8').replace(/^\uFEFF/, ''));

function nowIso() {
  return new Date().toISOString();
}

function git(args) {
  try {
    return execFileSync('git', ['-C', LIB, ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
  } catch (e) {
    return null;
  }
}

function ensureLib() {
  if (!fs.existsSync(WF_DIR)) fs.mkdirSync(WF_DIR, { recursive: true });
  if (!fs.existsSync(INDEX)) {
    fs.writeFileSync(INDEX, JSON.stringify({ version: 1, updated_at: nowIso(), workflows: {} }, null, 2), 'utf8');
  }
}

function readIndex() {
  ensureLib();
  return readJson(INDEX);
}

function saveIndex(idx) {
  idx.updated_at = nowIso();
  fs.writeFileSync(INDEX, JSON.stringify(idx, null, 2), 'utf8');
}

function loadMeta(id) {
  const metaPath = path.join(WF_DIR, id, 'workflow.json');
  if (!fs.existsSync(metaPath)) die(`找不到工作流: ${id}`);
  let meta;
  try {
    meta = readJson(metaPath);
  } catch (e) {
    die(`workflow.json 解析失败 (${id}): ${e.message}`);
  }
  return { meta, dir: path.join(WF_DIR, id) };
}

/** 返回 {pass:boolean, problems:string[], warnings:string[]} */
function check(id) {
  const problems = [];
  const warnings = [];
  const dir = path.join(WF_DIR, id);
  const metaPath = path.join(dir, 'workflow.json');

  if (!fs.existsSync(dir)) return { problems: [`目录不存在: ${dir}`], warnings };
  if (!fs.existsSync(metaPath)) return { problems: ['缺少 workflow.json'], warnings };

  let meta;
  try {
    meta = readJson(metaPath);
  } catch (e) {
    return { problems: [`workflow.json 不是合法 JSON: ${e.message}`], warnings };
  }

  for (const k of REQUIRED) {
    if (meta[k] === undefined || meta[k] === null || meta[k] === '') problems.push(`缺少必填字段: ${k}`);
  }
  if (meta.id && meta.id !== id) problems.push(`id 与目录名不一致: ${meta.id} != ${id}`);
  if (meta.status !== 'verified') problems.push(`状态不是 verified（当前 ${meta.status}）`);

  const stepsFile = path.join(dir, meta.steps_file || 'WORKFLOW.md');
  if (!fs.existsSync(stepsFile)) {
    problems.push(`缺少步骤文件: ${meta.steps_file || 'WORKFLOW.md'}`);
  } else {
    if (!meta.sha256) {
      problems.push('缺少 sha256');
    } else if (sha256(stepsFile) !== meta.sha256) {
      problems.push('步骤文件已被改动，sha256 不匹配（需重新验证后 save）');
    }
  }

  if (meta.verified_at) {
    const t = Date.parse(meta.verified_at);
    if (Number.isNaN(t)) problems.push('verified_at 不是合法时间');
    else {
      if (t > Date.now() + 60_000) problems.push('verified_at 在未来');
      const ageDays = (Date.now() - t) / 86400000;
      if (ageDays > STALE_DAYS) warnings.push(`验证已过期 ${Math.round(ageDays)} 天，建议重新验证`);
    }
  }

  const v = meta.verification;
  if (v) {
    if (!Array.isArray(v.commands) || v.commands.length === 0) problems.push('verification.commands 为空（必须写明验证用的命令）');
    if (!Array.isArray(v.results) || v.results.length === 0) problems.push('verification.results 为空（必须写明实际结果）');
  }

  if (!meta.provenance) warnings.push('缺少 provenance（来源/许可证），跨项目复用时需补');

  return { problems, warnings };
}

function cmdList() {
  const idx = readIndex();
  const ids = Object.keys(idx.workflows).sort();
  if (ids.length === 0) {
    console.log('工作流库为空。用 wf save <目录> 添加第一个。');
    return;
  }
  console.log(`共享工作流库: ${LIB}\n`);
  console.log('ID'.padEnd(34) + '状态'.padEnd(10) + '版本'.padEnd(9) + '最后验证'.padEnd(22) + '验证者');
  for (const id of ids) {
    const r = check(id);
    const m = idx.workflows[id] || {};
    const st = r.problems.length === 0 ? c.ok('有效') : c.bad('无效');
    console.log(
      id.padEnd(34) + st.padEnd(18) + String(m.version || '-').padEnd(9) +
      String(m.verified_at || '-').slice(0, 19).padEnd(22) + String(m.verified_by || '-')
    );
    for (const p of r.problems) console.log('   ' + c.bad('✗ ' + p));
    for (const w of r.warnings) console.log('   ' + c.warn('! ' + w));
  }
}

function cmdShow(id) {
  const { meta } = loadMeta(id);
  console.log(JSON.stringify(meta, null, 2));
}

function cmdVerify(id) {
  const r = check(id);
  if (r.warnings.length) r.warnings.forEach((w) => console.log(c.warn('WARN  ' + w)));
  if (r.problems.length === 0) {
    console.log(c.ok(`PASS  ${id} 校验通过，可以使用`));
    process.exit(0);
  }
  r.problems.forEach((p) => console.log(c.bad('FAIL  ' + p)));
  console.log(c.bad(`\n${id} 未通过校验，禁止使用。`));
  process.exit(1);
}

function cmdUse(id) {
  const r = check(id);
  if (r.problems.length) {
    r.problems.forEach((p) => console.log(c.bad('FAIL  ' + p)));
    die(`\n${id} 未通过校验，禁止使用。先修复或让维护者重新 save。`);
  }
  const { meta, dir } = loadMeta(id);
  const steps = fs.readFileSync(path.join(dir, meta.steps_file), 'utf8');
  console.log(c.ok(`PASS  ${id} v${meta.version} 校验通过`));
  console.log(c.dim(`验证: ${meta.verified_by} @ ${meta.verified_at}`));
  console.log('');
  console.log(steps);
  fs.appendFileSync(USAGE, `${nowIso()}\t${id}\t${process.env.WF_CALLER || 'unknown'}\n`, 'utf8');
  updateLastUsed(id);
}

function updateLastUsed(id) {
  const idx = readIndex();
  if (idx.workflows[id]) {
    idx.workflows[id].last_used = nowIso();
    saveIndex(idx);
  }
}

function cmdSave(src) {
  const abs = path.resolve(src);
  const metaPath = path.join(abs, 'workflow.json');
  if (!fs.existsSync(metaPath)) die(`源目录缺少 workflow.json: ${abs}`);

  let meta;
  try {
    meta = readJson(metaPath);
  } catch (e) {
    die(`源目录 workflow.json 解析失败: ${e.message}`);
  }
  if (!meta.id) die('workflow.json 缺少 id');
  if (!/^[a-z0-9][a-z0-9-]{1,62}$/.test(meta.id)) die('id 必须是小写字母/数字/连字符，2-63 字符');

  const stepsName = meta.steps_file || 'WORKFLOW.md';
  const stepsPath = path.join(abs, stepsName);
  if (!fs.existsSync(stepsPath)) die(`源目录缺少 ${stepsName}`);

  meta.steps_file = stepsName;
  meta.sha256 = sha256(stepsPath);
  meta.saved_at = nowIso();
  if (meta.status !== 'verified') die(`只能保存已验证的工作流（status=${meta.status}）。验证通过后把 status 设为 verified。`);

  for (const k of REQUIRED) {
    if (meta[k] === undefined || meta[k] === null || meta[k] === '') die(`缺少必填字段: ${k}`);
  }
  if (!Array.isArray(meta.verification.commands) || !meta.verification.commands.length) die('verification.commands 不能为空');
  if (!Array.isArray(meta.verification.results) || !meta.verification.results.length) die('verification.results 不能为空');

  const dst = path.join(WF_DIR, meta.id);
  fs.mkdirSync(dst, { recursive: true });
  for (const f of fs.readdirSync(abs)) {
    const s = path.join(abs, f);
    if (fs.statSync(s).isDirectory()) {
      fs.cpSync(s, path.join(dst, f), { recursive: true, force: true });
    } else {
      fs.copyFileSync(s, path.join(dst, f));
    }
  }
  fs.writeFileSync(path.join(dst, 'workflow.json'), JSON.stringify(meta, null, 2), 'utf8');
  if (meta.status === 'verified') fs.rmSync(path.join(dst, 'DRAFT'), { force: true });

  const idx = readIndex();
  idx.workflows[meta.id] = {
    version: meta.version,
    title: meta.title,
    status: meta.status,
    verified_by: meta.verified_by,
    verified_at: meta.verified_at,
    sha256: meta.sha256,
    path: path.relative(LIB, dst).replace(/\\/g, '/'),
  };
  saveIndex(idx);

  let committed = false;
  if (git(['rev-parse', '--is-inside-work-tree'])) {
    git(['add', '-A']);
    const msg = `${meta.id} v${meta.version}: ${meta.title}`;
    committed = git(['commit', '-m', msg]) !== null;
  }
  console.log(c.ok(`已保存 ${meta.id} v${meta.version}`));
  console.log(c.dim(`  路径: ${dst}`));
  console.log(c.dim(`  sha256: ${meta.sha256}`));
  console.log(c.dim(`  git 提交: ${committed ? '是' : '否（库非 git 仓库或有未配置身份）'}`));
}

function cmdStatus() {
  ensureLib();
  const idx = readIndex();
  const ids = Object.keys(idx.workflows);
  const bad = ids.filter((id) => check(id).problems.length > 0);
  console.log(`库路径: ${LIB}`);
  console.log(`工作流: ${ids.length} 个，无效: ${bad.length} 个`);
  let gitUsable = false;
  try { execFileSync('git', ['--version'], { stdio: 'ignore' }); gitUsable = true; } catch { gitUsable = false; }
  if (!gitUsable) {
    console.log(c.warn('git: 当前环境无法调用 git（多为沙箱限制），保存时不会自动提交'));
  } else {
    const branch = git(['rev-parse', '--abbrev-ref', 'HEAD']);
    const head = git(['rev-parse', '--short', 'HEAD']);
    const dirty = git(['status', '--porcelain']);
    if (branch) {
      console.log(`git: ${branch}@${head}  ${dirty ? c.warn('有未提交改动') : c.ok('干净')}`);
    } else {
      console.log(c.warn('git: 未初始化'));
    }
  }
  if (fs.existsSync(USAGE)) {
    const lines = fs.readFileSync(USAGE, 'utf8').trim().split('\n').filter(Boolean);
    console.log(`累计调用: ${lines.length} 次`);
  }
}

const [cmd, arg] = process.argv.slice(2);
switch (cmd) {
  case 'list':
    cmdList();
    break;
  case 'show':
    if (!arg) die('用法: wf show <id>');
    cmdShow(arg);
    break;
  case 'verify':
    if (!arg) die('用法: wf verify <id>');
    cmdVerify(arg);
    break;
  case 'use':
    if (!arg) die('用法: wf use <id>');
    cmdUse(arg);
    break;
  case 'save':
    if (!arg) die('用法: wf save <目录>');
    cmdSave(arg);
    break;
  case 'status':
    cmdStatus();
    break;
  default:
    console.log(`wf - 共享工作流库

用法:
  wf list                列出全部工作流
  wf show <id>           查看元数据
  wf verify <id>         校验（调用前必须通过）
  wf use <id>            校验后输出步骤
  wf save <目录>         保存已验证的工作流
  wf status              库状态

规则:
  - 只有 status=verified 且带 verification.commands/results 的工作流才能保存
  - 步骤文件改动后 sha256 失效，必须重新验证并 save
  - 其他智能体调用前必须 wf verify，未通过禁止使用`);
    process.exit(cmd ? 2 : 0);
}
