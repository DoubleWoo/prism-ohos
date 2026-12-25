/**
 * 第二道闸：hvigor 构建期自动拦截。
 *
 * 接入方式（宿主工程）：
 * 1) 将本文件放到宿主工程 hvigor/ 下，将 scripts/prism-guard-core.js 放到宿主 scripts/ 下；
 * 2) 在宿主工程根 hvigorfile.ts 的 plugins 中加入 prismReleaseGuard()；
 * 3) 正常执行 release 构建，任务 prism@CheckRelease 会在 HAP 的 assembleHap 之前运行。
 *
 * API 依据：HarmonyOS hvigor 自定义插件/任务官方接口
 * (HvigorPlugin / hvigor.nodesEvaluated / node.registerTask / OhosAppContext.getBuildMode)。
 *
 * 注意：registerTask 必须挂在拥有 assembleHap 的入口模块节点上。
 * 挂在根项目节点时，postDependencies: ['assembleHap'] 会因为作用域不匹配而无法解析，
 * 导致守卫任务静默不执行（release 仍可打包成功）。
 */
import path from 'node:path';
import { hvigor, HvigorNode, HvigorPlugin } from '@ohos/hvigor';
import { OhosPluginId, OhosAppContext } from '@ohos/hvigor-ohos-plugin';

interface GuardResult {
  hits: string[];
  scanned: number;
  truncated: boolean;
}

const { checkPrismDetailed } = require('../scripts/prism-guard-core.js') as {
  checkPrismDetailed: (root: string) => GuardResult;
};

export function prismReleaseGuard(): HvigorPlugin {
  return {
    pluginId: 'prismReleaseGuard',
    async apply(currentNode: HvigorNode): Promise<void> {
      hvigor.nodesEvaluated(() => {
        const appContext = currentNode.getContext(OhosPluginId.OHOS_APP_PLUGIN) as
          OhosAppContext | undefined;
        const buildMode: string = appContext?.getBuildMode() ?? 'debug';
        if (buildMode !== 'release') {
          return;
        }
        const nodePath: string = currentNode.getNodePath();
        const projectRoot: string = nodePath && nodePath.length > 0
          ? path.resolve(nodePath)
          : path.resolve(__dirname, '..');

        // 只给真正产出 HAP 的入口模块挂前置任务，避免 HAR 模块上出现
        // postDependency "assembleHap" not found 的告警。
        const hapNodes: HvigorNode[] = [];
        currentNode.subNodes((node: HvigorNode): void => {
          if (node.getTaskByName('assembleHap') !== undefined) {
            hapNodes.push(node);
          }
        });

        for (const node of hapNodes) {
          node.registerTask({
            name: 'prism@CheckRelease',
            run(): void {
              const result: GuardResult = checkPrismDetailed(projectRoot);
              // 一个清单都没扫到 = 扫描根目录不对，此时放行等于闸门失效。
              // 宁可让 release 构建失败并给出可排查的信息，也不静默放过。
              if (result.scanned === 0) {
                throw new Error(
                  '[Prism] release 守卫未扫描到任何 oh-package.json5，检测路径疑似失效：\n' +
                  `  扫描根目录：${projectRoot}\n` +
                  '请确认 hvigor 插件所在工程结构与 scripts/prism-guard-core.js 的扫描根目录一致。'
                );
              }
              if (result.hits.length > 0) {
                throw new Error(
                  '[Prism] release 构建禁止集成 @prism/ohos：\n' +
                  result.hits.join('\n') +
                  '\n请卸载 @prism/ohos，或替换为 @prism/ohos-no-op。'
                );
              }
              if (result.truncated) {
                console.warn(
                  `[Prism] release 守卫已扫描 ${result.scanned} 个依赖清单后达到上限，` +
                  '更深层的依赖可能未被覆盖。'
                );
              }
            },
            postDependencies: ['assembleHap']
          });
        }
      });
    }
  };
}