#!/usr/bin/env node
/**
 * 第二道闸的回归测试。
 *
 * 用临时目录构造各种依赖布局，断言 prism-guard-core 的判定结果。
 * 纯 Node 实现，不依赖鸿蒙 SDK，因此可以直接在 CI 里跑。
 *
 * 用法：node scripts/test-guard.js
 */
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { checkPrismDetailed } = require('./prism-guard-core.js');

let passed = 0;
let failed = 0;

/** 按 {相对路径: 内容} 铺出一棵目录树 */
function makeTree(rootDir, files) {
  for (const rel of Object.keys(files)) {
    const full = path.join(rootDir, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, files[rel], 'utf8');
  }
}

/**
 * 跑一个场景。
 * @param {string} name 场景名
 * @param {object} files 目录树
 * @param {number} expectHits 期望命中的清单文件数
 * @param {function} [extra] 额外断言
 */
function scenario(name, files, expectHits, extra) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'prism-guard-'));
  try {
    makeTree(dir, files);
    const result = checkPrismDetailed(dir);
    assert.strictEqual(result.hits.length, expectHits,
      `期望命中 ${expectHits} 个清单，实际 ${result.hits.length} 个`);
    if (extra) {
      extra(result, dir);
    }
    passed++;
    console.log(`  ok   ${name}`);
  } catch (e) {
    failed++;
    console.error(`  FAIL ${name}：${e.message}`);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

console.log('第二道闸回归测试');

// 空工程：扫不到任何清单，调用方据此判定闸门失效
scenario('空目录不误报', {}, 0, (r) => {
  assert.strictEqual(r.scanned, 0, '空目录 scanned 应为 0');
});

// 最常见形态：依赖写在模块级
scenario('模块级依赖命中', {
  'oh-package.json5': '{ "name": "host" }',
  'entry/oh-package.json5': '{ "dependencies": { "@prism/ohos": "file:../prism_har" } }'
}, 1);

// no-op 包必须放行
scenario('no-op 包不拦截', {
  'entry/oh-package.json5': '{ "dependencies": { "@prism/ohos-no-op": "file:../prism-no-op" } }'
}, 0);

// 主 HAR 自己的 name 就是 @prism/ohos，不能被当成依赖
scenario('自身 name 不误判', {
  'oh-package.json5': '{ "name": "@prism/ohos", "version": "1.0.0" }',
  'prism-no-op/oh-package.json5': '{ "name": "@prism/ohos-no-op" }'
}, 0);

// 注释里提到包名不算依赖
scenario('注释内容不误报', {
  'entry/oh-package.json5': [
    '{',
    '  // 曾经依赖过 "@prism/ohos": 已移除',
    '  /* "@prism/ohos": "file:../prism_har" */',
    '  "dependencies": {}',
    '}'
  ].join('\n')
}, 0);

// 锁文件里的 oh_modules 路径也算依赖
scenario('lock 文件命中', {
  'oh-package-lock.json5': '{ "packages": { "oh_modules/@prism/ohos": { "version": "1.0.0" } } }'
}, 1);

// 深层嵌套也要扫到
scenario('深层模块命中', {
  'features/account/entry/oh-package.json5': '{ "dependencies": { "@prism/ohos": "1.0.0" } }'
}, 1);

// 构建产物目录必须跳过，否则历史缓存会制造误报
scenario('跳过构建产物目录', {
  'oh_modules/@prism/ohos/oh-package.json5': '{ "name": "@prism/ohos" }',
  'build/default/oh-package.json5': '{ "dependencies": { "@prism/ohos": "1.0.0" } }'
}, 0);

// 同一工程里既装了主包又装了 no-op：只拦主包
scenario('主包与 no-op 并存', {
  'entry/oh-package.json5': '{\n  "dependencies": {\n    "@prism/ohos": "file:../prism_har",\n    "@prism/ohos-no-op": "file:../prism-no-op"\n  }\n}'
}, 1);

console.log('');
console.log(`通过 ${passed}，失败 ${failed}`);
process.exit(failed === 0 ? 0 : 1);