#!/usr/bin/env node
/**
 * 第二道闸：release 构建前置依赖检查。
 *
 * 用法（本仓库）：
 *   node scripts/check-prism.js release && hvigorw assembleHap --mode module -p buildMode=release
 * 用法（宿主项目，把本脚本拷到宿主工程的 scripts/ 下）：
 *   node scripts/check-prism.js release --root <宿主工程根目录>
 *   不传 --root 时默认检查当前工作目录，便于直接挂到宿主的 release 构建前置命令。
 *
 * 检测到主包 @prism/ohos 时中止构建；@prism/ohos-no-op 允许保留。
 */
const path = require('path');
const { checkPrismDetailed } = require('./prism-guard-core.js');

const args = process.argv.slice(2);
const rootIdx = args.indexOf('--root');
const root = rootIdx >= 0 && args[rootIdx + 1]
  ? path.resolve(args[rootIdx + 1])
  : process.cwd();
const buildMode = args.find((a) => a === 'debug' || a === 'release') || 'debug';
if (buildMode !== 'release') {
  process.exit(0);
}

const result = checkPrismDetailed(root);

// 一个清单都没扫到，说明 --root 指错了，放行等于闸门失效
if (result.scanned === 0) {
  console.error(`\x1b[31m[Prism] 未在 ${root} 下扫描到任何 oh-package.json5，检测路径疑似失效。\x1b[0m`);
  console.error('请确认 --root 指向工程根目录（该目录下应有 oh-package.json5）。');
  process.exit(1);
}

if (result.hits.length > 0) {
  for (const pkgPath of result.hits) {
    console.error(`\x1b[31m[Prism] release 构建检测到主包依赖：${pkgPath}\x1b[0m`);
  }
  console.error('');
  console.error('Prism 仅允许用于 debug 构建。请任选其一：');
  console.error('  1) ohpm uninstall @prism/ohos');
  console.error('  2) 将依赖替换为 @prism/ohos-no-op（空实现，安全）');
  console.error('');
  process.exit(1);
}

console.error(`[Prism] release 依赖检查通过（已扫描 ${result.scanned} 个清单文件）`);
process.exit(0);
