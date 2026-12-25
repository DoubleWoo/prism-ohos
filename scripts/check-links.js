#!/usr/bin/env node
/**
 * 文档链接检查。
 *
 * 扫描仓库内所有 Markdown 的相对链接与图片引用，确认目标文件真实存在。
 * 外链（http/https/mailto）与纯锚点跳过——外链可用性受网络影响，不适合放进 CI。
 *
 * 用法：node scripts/check-links.js
 */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

/** 不参与检查的目录：依赖、构建产物、本地留存 */
const SKIP_DIRS = new Set([
  'oh_modules',
  'node_modules',
  'build',
  '.git',
  '.hvigor',
  '.idea',
  '.preview',
  '.cxx',
  '.shots',
  '.refs',
  'raw',
  'legacy-vector',
  'legacy-material'
]);

/** Markdown 链接 [text](target) */
const MD_LINK = /\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g;
/** HTML 引用 src="..." / href="..." */
const HTML_REF = /(?:src|href)=["']([^"']+)["']/g;

function walk(dir, out) {
  let entries;
  try {
    entries = fs.readdirSync(dir, { withFileTypes: true });
  } catch (e) {
    return;
  }
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (!SKIP_DIRS.has(entry.name)) {
        walk(full, out);
      }
    } else if (entry.isFile() && entry.name.toLowerCase().endsWith('.md')) {
      out.push(full);
    }
  }
}

/** 判断是否为需要跳过的外部/锚点链接 */
function isExternal(target) {
  return target.length === 0 ||
    target.startsWith('#') ||
    target.startsWith('http://') ||
    target.startsWith('https://') ||
    target.startsWith('mailto:') ||
    target.startsWith('//') ||
    target.startsWith('data:');
}

const files = [];
walk(ROOT, files);

let broken = 0;
let checked = 0;

for (const file of files) {
  const text = fs.readFileSync(file, 'utf8');
  const dir = path.dirname(file);
  const rel = path.relative(ROOT, file);

  const targets = [];
  let m;
  while ((m = MD_LINK.exec(text)) !== null) {
    targets.push(m[1]);
  }
  while ((m = HTML_REF.exec(text)) !== null) {
    targets.push(m[1]);
  }

  for (const raw of targets) {
    if (isExternal(raw)) {
      continue;
    }
    // 丢掉锚点部分，只校验文件本身
    const withoutAnchor = raw.split('#')[0];
    if (withoutAnchor.length === 0) {
      continue;
    }
    let decoded;
    try {
      decoded = decodeURIComponent(withoutAnchor);
    } catch (e) {
      decoded = withoutAnchor;
    }
    const target = path.resolve(dir, decoded);
    checked++;
    if (!fs.existsSync(target)) {
      broken++;
      console.error(`${rel} -> ${raw}`);
    }
  }
}

if (broken > 0) {
  console.error('');
  console.error(`检查 ${checked} 个本地引用，${broken} 个目标不存在`);
  process.exit(1);
}

console.log(`检查 ${files.length} 份文档、${checked} 个本地引用，全部存在`);