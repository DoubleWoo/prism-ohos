/**
 * Prism release 闸公共检测核心（纯函数，无副作用，不调用 process.exit）。
 * 供 CLI 脚本 scripts/check-prism.js 与 hvigor 插件 hvigor/check-prism-plugin.ts 共用。
 *
 * 检测策略：从工程根目录递归遍历所有 oh-package.json5 / oh-package-lock.json5，
 * 命中「@prism/ohos 作为依赖 key 出现」即判定违规。
 *
 * 两个必须守住的细节（早期版本都踩过）：
 * 1) 不能只扫固定路径。真实工程的依赖通常写在模块级（entry/oh-package.json5），
 *    根目录那份只放工程配置，写死路径等于漏检。
 * 2) 不能把模块自身的 name 字段当成依赖。主 HAR 的 oh-package.json5 里
 *    name 就是 @prism/ohos，误判会让 Prism 自己无法打 release 包。
 *    因此只匹配「引号包裹的 @prism/ohos 后紧跟冒号」的 key 形式，并先剔除 name 声明。
 */
const fs = require('fs');
const path = require('path');

/** 依赖清单文件名（只认这两种） */
const DEP_FILES = new Set(['oh-package.json5', 'oh-package-lock.json5']);

/**
 * 跳过目录：依赖缓存、构建产物、IDE 状态。
 * 这些目录里可能残留历史 oh-package.json5，扫进来会造成误报和拖慢构建。
 */
const SKIP_DIRS = new Set([
  'oh_modules',
  'node_modules',
  'build',
  'dist',
  '.hvigor',
  '.idea',
  '.preview',
  '.cxx',
  '.git',
  'build-cache'
]);

/** 递归深度上限，防御异常目录结构与符号链接环 */
const MAX_DEPTH = 12;
/** 单次检测最多读取的清单文件数，防御超大工程拖死构建 */
const MAX_FILES = 20000;

/**
 * 去掉 // 与块注释，避免注释里出现的包名造成误报。
 * 保留前导字符，防止把 URL 里的 // 当成注释起点。
 */
function stripComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|[^:])\/\/.*$/gm, '$1');
}

/**
 * 剔除 "name": "..." 声明。
 * 主 HAR 自己的 oh-package.json5 里 name 就是 @prism/ohos，必须先摘掉再匹配。
 */
function stripNameFields(text) {
  return text.replace(/["']name["']\s*:\s*["'][^"']*["']/g, '');
}

/**
 * 依赖 key 匹配：
 * - 必须被引号完整包裹（允许 "oh_modules/@prism/ohos" 这种 lock 文件路径前缀）
 * - 后面紧跟冒号（是 key 不是值）
 * - 排除 @prism/ohos-no-op
 */
const DEP_KEY_PATTERN = /["'][^"']*@prism\/ohos(?!-no-op)["']\s*:/;

/**
 * 扫描单个清单文件，返回是否依赖主包。
 */
function fileDependsOnPrism(filePath) {
  let content;
  try {
    content = fs.readFileSync(filePath, 'utf8');
  } catch (e) {
    return false;
  }
  const cleaned = stripNameFields(stripComments(content));
  return DEP_KEY_PATTERN.test(cleaned);
}

/**
 * 递归遍历目录，收集命中文件。
 * @param {string} dir 当前目录
 * @param {string[]} hits 命中结果累加
 * @param {{scanned: number}} budget 已扫描文件计数
 * @param {number} depth 当前深度
 */
function walk(dir, hits, budget, depth) {
  if (depth > MAX_DEPTH || budget.scanned >= MAX_FILES) {
    return;
  }
  let entries;
  try {
    entries = fs.readdirSync(dir, { withFileTypes: true });
  } catch (e) {
    // 无权限或目录已消失，跳过即可，不影响其它分支
    return;
  }
  for (const entry of entries) {
    if (budget.scanned >= MAX_FILES) {
      return;
    }
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (SKIP_DIRS.has(entry.name)) {
        continue;
      }
      walk(fullPath, hits, budget, depth + 1);
    } else if (entry.isFile() && DEP_FILES.has(entry.name)) {
      budget.scanned++;
      if (fileDependsOnPrism(fullPath)) {
        hits.push(fullPath);
      }
    }
  }
}

/**
 * 检查指定工程根目录是否仍依赖 @prism/ohos 主包。
 * @param {string} root 工程根目录绝对路径
 * @returns {string[]} 命中的文件路径列表，空数组表示通过
 */
function checkPrism(root) {
  return checkPrismDetailed(root).hits;
}

/**
 * 带统计信息的检测，供调用方区分「通过」与「一个清单都没扫到」。
 * @param {string} root 工程根目录绝对路径
 * @returns {{hits: string[], scanned: number, truncated: boolean}}
 */
function checkPrismDetailed(root) {
  const hits = [];
  const budget = { scanned: 0 };
  if (typeof root !== 'string' || root.length === 0) {
    return { hits: hits, scanned: 0, truncated: false };
  }
  let stat = null;
  try {
    stat = fs.statSync(root);
  } catch (e) {
    return { hits: hits, scanned: 0, truncated: false };
  }
  if (!stat.isDirectory()) {
    return { hits: hits, scanned: 0, truncated: false };
  }
  walk(path.resolve(root), hits, budget, 0);
  return {
    hits: hits,
    scanned: budget.scanned,
    truncated: budget.scanned >= MAX_FILES
  };
}

module.exports = { checkPrism, checkPrismDetailed };