#!/usr/bin/env node
/**
 * 版本与包元数据一致性检查。
 *
 * 开源项目最容易烂掉的地方是「版本号各说各话」：包版本、CHANGELOG、tag、
 * 示例应用版本，四处各写一遍，改一处漏三处。这里把它们钉在一起。
 *
 * 用法：node scripts/check-meta.js
 * 在 GitHub Actions 上打 tag 触发时，会额外校验 tag 与包版本一致。
 */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const errors = [];

function read(rel) {
  return fs.readFileSync(path.join(ROOT, rel), 'utf8');
}

/** 从 JSON5 文本里取字符串字段，避免为了读一个值去引 JSON5 解析器 */
function field(text, name) {
  const re = new RegExp(`["']${name}["']\\s*:\\s*["']([^"']*)["']`);
  const m = text.match(re);
  return m ? m[1] : '';
}

const mainPkg = read('prism_har/oh-package.json5');
const noopPkg = read('prism-no-op/oh-package.json5');
const appJson = read('AppScope/app.json5');
const changelog = read('CHANGELOG.md');

const mainVersion = field(mainPkg, 'version');
const noopVersion = field(noopPkg, 'version');
const appVersion = field(appJson, 'versionName');

if (!mainVersion) {
  errors.push('prism_har/oh-package.json5 读不到 version');
}
if (mainVersion !== noopVersion) {
  errors.push(`两个包的版本不一致：@prism/ohos=${mainVersion}，@prism/ohos-no-op=${noopVersion}`);
}
if (mainVersion !== appVersion) {
  errors.push(`示例应用 versionName=${appVersion} 与包版本 ${mainVersion} 不一致`);
}

// CHANGELOG 必须有这一版的标题，否则发布说明与代码脱节
if (mainVersion && !new RegExp(`^##\\s+${mainVersion.replace(/\./g, '\\.')}`, 'm').test(changelog)) {
  errors.push(`CHANGELOG.md 缺少 "## ${mainVersion}" 版本标题`);
}

// 包元数据：开源包这几个字段不能空
const requiredFields = ['name', 'version', 'description', 'author', 'license', 'repository', 'homepage'];
for (const [label, text] of [['@prism/ohos', mainPkg], ['@prism/ohos-no-op', noopPkg]]) {
  for (const name of requiredFields) {
    if (!field(text, name)) {
      errors.push(`${label} 的 ${name} 字段为空`);
    }
  }
}

// tag 触发时要与包版本对齐：v1.0.0 对应 version 1.0.0
const refType = process.env.GITHUB_REF_TYPE;
const refName = process.env.GITHUB_REF_NAME;
if (refType === 'tag' && refName) {
  if (refName !== `v${mainVersion}`) {
    errors.push(`tag ${refName} 与包版本 v${mainVersion} 不一致`);
  }
}

if (errors.length > 0) {
  for (const e of errors) {
    console.error(`  ✗ ${e}`);
  }
  process.exit(1);
}

console.log(`版本 ${mainVersion} 在两个包、示例应用与 CHANGELOG 中一致${refType === 'tag' ? '，tag 也一致' : ''}`);