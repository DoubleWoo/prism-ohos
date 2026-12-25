#!/usr/bin/env node
/**
 * 提交前自检。
 *
 * 把不需要鸿蒙 SDK 的检查串起来跑一遍，然后提示必须在本机执行、
 * CI 覆盖不到的两步（构建与设备上的单元测试）。
 *
 * 用法：node scripts/preflight.js
 */
const { execFileSync } = require('child_process');
const path = require('path');

const STEPS = [
  { label: 'release 闸门判定', script: 'test-guard.js' },
  { label: '版本与元数据', script: 'check-meta.js' },
  { label: '文档链接', script: 'check-links.js' }
];

let failed = 0;

for (const step of STEPS) {
  try {
    const output = execFileSync(process.execPath, [path.join(__dirname, step.script)], {
      encoding: 'utf8'
    }).trim();
    console.log(`ok    ${step.label}：${output.split('\n').pop()}`);
  } catch (e) {
    failed++;
    const detail = (e.stdout || '').trim() || e.message;
    console.error(`FAIL  ${step.label}`);
    console.error(detail.split('\n').map((l) => `      ${l}`).join('\n'));
  }
}

console.log('');
console.log('以下两步需要本机的 DevEco Studio 与一台设备，CI 不覆盖：');
console.log('');
console.log('  构建：');
console.log('    hvigorw assembleHap --mode module -p product=default -p buildMode=debug');
console.log('');
console.log('  单元测试（先连上设备或启动模拟器）：');
console.log('    hvigorw --mode module -p module=sample@ohosTest -p product=default -p buildMode=test assembleHap');
console.log('    hdc install -r sample/build/default/outputs/ohosTest/sample-ohosTest-unsigned.hap');
console.log('    hdc shell aa test -b com.prism.sample -m sample_test -s unittest OpenHarmonyTestRunner');
console.log('');

process.exit(failed === 0 ? 0 : 1);